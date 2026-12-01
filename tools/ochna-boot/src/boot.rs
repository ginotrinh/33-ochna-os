// OCHNA-D6: the actions behind the menu items.
//! Linux: load `vmlinuz` (EFI stub) from the ESP, pass the command line through LoadedImage, and serve the initrd
//! with the LoadFile2 protocol on the LINUX_EFI_INITRD_MEDIA device path, because the OchnaOS kernel is built without
//! EFI_GENERIC_STUB_INITRD_CMDLINE_LOADER (`initrd=` on the command line does nothing). Ubuntu: chainload its shim
//! (or GRUB) from another disk's ESP by device path, so shim can find GRUB next to it. Firmware settings, reboot and
//! power off go through runtime services.
use alloc::boxed::Box;
use alloc::string::String;
use alloc::vec::Vec;
use core::ffi::c_void;
use uefi::boot::{self, LoadImageSource};
use uefi::fs::FileSystem;
use uefi::proto::device_path::build::{self, DevicePathBuilder};
use uefi::proto::device_path::DevicePath;
use uefi::proto::loaded_image::LoadedImage;
use uefi::proto::media::fs::SimpleFileSystem;
use uefi::runtime::{self, ResetType, VariableAttributes, VariableVendor};
use uefi::{CString16, Handle, Status, cstr16};
use uefi_raw::Boolean;
use uefi_raw::protocol::device_path::DevicePathProtocol;
use uefi_raw::protocol::media::LoadFile2Protocol;

use crate::entries::{Entry, esp_path};

/// VenMedia(LINUX_EFI_INITRD_MEDIA_GUID 5568e427-68fc-4f3d-ac74-ca555231cc68) + End, as the kernel EFI stub expects.
static INITRD_PATH: [u8; 24] = [
    0x04, 0x03, 20, 0, 0x27, 0xe4, 0x68, 0x55, 0xfc, 0x68, 0x3d, 0x4f, 0xac, 0x74, 0xca, 0x55, 0x52, 0x31, 0xcc, 0x68,
    0x7f, 0xff, 0x04, 0x00,
];

#[repr(C)]
struct InitrdLoader {
    proto: LoadFile2Protocol,
    data: *const u8,
    len: usize,
}

unsafe extern "efiapi" fn initrd_load(
    this: *mut LoadFile2Protocol,
    _file_path: *const DevicePathProtocol,
    boot_policy: Boolean,
    size: *mut usize,
    buf: *mut c_void,
) -> Status {
    // SAFETY: `this` is the first field of a leaked InitrdLoader (repr C).
    let me = unsafe { &*(this as *const InitrdLoader) };
    if bool::from(boot_policy) {
        return Status::UNSUPPORTED;
    }
    if size.is_null() {
        return Status::INVALID_PARAMETER;
    }
    if buf.is_null() || unsafe { *size } < me.len {
        unsafe { *size = me.len };
        return Status::BUFFER_TOO_SMALL;
    }
    unsafe {
        core::ptr::copy_nonoverlapping(me.data, buf as *mut u8, me.len);
        *size = me.len;
    }
    Status::SUCCESS
}

/// Start the kernel of `e` with `cmdline`. Returns only on failure, with a short reason for the menu.
pub fn linux(fs: &mut FileSystem, e: &Entry, cmdline: &str) -> String {
    let kernel = match fs.read(esp_path(&e.linux)) {
        Ok(k) => k,
        Err(_) => return alloc::format!("cannot read {}", e.linux),
    };
    if !e.initrd.is_empty() {
        let initrd = match fs.read(esp_path(&e.initrd)) {
            Ok(i) => i,
            Err(_) => return alloc::format!("cannot read {}", e.initrd),
        };
        let initrd: &'static [u8] = Box::leak(initrd.into_boxed_slice());
        let loader = Box::leak(Box::new(InitrdLoader {
            proto: LoadFile2Protocol { load_file: initrd_load },
            data: initrd.as_ptr(),
            len: initrd.len(),
        }));
        // SAFETY: both interfaces live for the rest of boot (leaked); the handle is new.
        let installed = unsafe {
            boot::install_protocol_interface(None, &DevicePathProtocol::GUID, INITRD_PATH.as_ptr().cast()).and_then(|h| {
                boot::install_protocol_interface(Some(h), &LoadFile2Protocol::GUID, (loader as *const InitrdLoader).cast())
            })
        };
        if installed.is_err() {
            return String::from("cannot register the initrd");
        }
    }
    let child = match boot::load_image(boot::image_handle(), LoadImageSource::FromBuffer { buffer: &kernel, file_path: None }) {
        Ok(h) => h,
        Err(err) => return alloc::format!("kernel load failed: {:?}", err.status()),
    };
    let opts = CString16::try_from(cmdline).unwrap_or_default();
    let opts: &'static CString16 = Box::leak(Box::new(opts));
    if let Ok(mut li) = boot::open_protocol_exclusive::<LoadedImage>(child) {
        let bytes = (opts.num_chars() + 1) * 2;
        // SAFETY: the UCS-2 string is leaked, so it outlives the kernel's read of its load options.
        unsafe { li.set_load_options(opts.as_ptr().cast(), bytes as u32) };
    }
    match boot::start_image(child) {
        Ok(()) => String::from("kernel returned"),
        Err(err) => alloc::format!("kernel start failed: {:?}", err.status()),
    }
}

/// ESP handle of this image, to skip it when looking for Ubuntu.
fn own_device() -> Option<Handle> {
    boot::open_protocol_exclusive::<LoadedImage>(boot::image_handle()).ok().and_then(|li| li.device())
}

/// Find Ubuntu's loader on another file system: (handle, path) of `\EFI\ubuntu\shimx64.efi`, else `grubx64.efi`.
pub fn find_ubuntu() -> Option<(Handle, &'static str)> {
    let own = own_device();
    for h in boot::find_handles::<SimpleFileSystem>().ok()? {
        if Some(h) == own {
            continue;
        }
        let Ok(sfs) = boot::open_protocol_exclusive::<SimpleFileSystem>(h) else { continue };
        let mut fs = FileSystem::new(sfs);
        for p in ["\\EFI\\ubuntu\\shimx64.efi", "\\EFI\\ubuntu\\grubx64.efi"] {
            let path = CString16::try_from(p).unwrap();
            if fs.try_exists(path.as_ref()).unwrap_or(false) {
                return Some((h, p));
            }
        }
    }
    None
}

/// Chainload Ubuntu. Returns only on failure.
pub fn ubuntu() -> String {
    let Some((h, p)) = find_ubuntu() else { return String::from("Ubuntu loader not found") };
    let bytes = {
        let Ok(sfs) = boot::open_protocol_exclusive::<SimpleFileSystem>(h) else { return String::from("cannot open the Ubuntu ESP") };
        let mut fs = FileSystem::new(sfs);
        match fs.read(CString16::try_from(p).unwrap().as_ref()) {
            Ok(b) => b,
            Err(_) => return String::from("cannot read the Ubuntu loader"),
        }
    };
    let Ok(dev) = boot::open_protocol_exclusive::<DevicePath>(h) else { return String::from("no device path for the Ubuntu ESP") };
    let mut storage = Vec::new();
    let mut b = DevicePathBuilder::with_vec(&mut storage);
    for node in dev.node_iter() {
        b = match b.push(&node) {
            Ok(b) => b,
            Err(_) => return String::from("device path too long"),
        };
    }
    let name = CString16::try_from(p).unwrap();
    let full = match b.push(&build::media::FilePath { path_name: &name }).and_then(|b| b.finalize()) {
        Ok(full) => full,
        Err(_) => return String::from("cannot build the Ubuntu path"),
    };
    let child = match boot::load_image(boot::image_handle(), LoadImageSource::FromBuffer { buffer: &bytes, file_path: Some(full) }) {
        Ok(c) => c,
        Err(err) => return alloc::format!("Ubuntu load failed: {:?}", err.status()),
    };
    match boot::start_image(child) {
        Ok(()) => String::from("Ubuntu loader returned"),
        Err(err) => alloc::format!("Ubuntu start failed: {:?}", err.status()),
    }
}

/// Reboot into the firmware setup screen, when the firmware supports it.
pub fn firmware_settings() -> String {
    let mut buf = [0u8; 8];
    let supported = runtime::get_variable(cstr16!("OsIndicationsSupported"), &VariableVendor::GLOBAL_VARIABLE, &mut buf)
        .map(|(d, _)| d.first().copied().unwrap_or(0) & 1 == 1)
        .unwrap_or(false);
    if !supported {
        return String::from("firmware settings not supported");
    }
    let attrs = VariableAttributes::NON_VOLATILE | VariableAttributes::BOOTSERVICE_ACCESS | VariableAttributes::RUNTIME_ACCESS;
    if runtime::set_variable(cstr16!("OsIndications"), &VariableVendor::GLOBAL_VARIABLE, attrs, &1u64.to_le_bytes()).is_err() {
        return String::from("cannot set OsIndications");
    }
    runtime::reset(ResetType::COLD, Status::SUCCESS, None)
}

pub fn reboot() -> ! {
    runtime::reset(ResetType::COLD, Status::SUCCESS, None)
}

pub fn power_off() -> ! {
    runtime::reset(ResetType::SHUTDOWN, Status::SUCCESS, None)
}
