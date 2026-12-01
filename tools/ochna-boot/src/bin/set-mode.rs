// OCHNA-D6: QEMU test helper for the boot menu's 2x layout (stage 6 round 1).
//! OVMF always starts at 1280x800, and the menu then picks 1920x1080 (1x layout). This app sets the GOP to
//! 3840x2160, the P50 panel size, and starts `\EFI\BOOT\menu.efi` from the same ESP; the menu keeps any mode taller
//! than 1000 px, so it draws the 2x layout. Run it with `QEMU_RES=3840x2160 tools/ochna-boot/qemu-drive.py`, which
//! gives the VGA device enough memory for that mode. Not packaged; the P50 firmware already starts at 3840x2160.
#![no_main]
#![no_std]

extern crate alloc;

use alloc::vec::Vec;
use uefi::boot::{self, LoadImageSource};
use uefi::fs::FileSystem;
use uefi::prelude::*;
use uefi::proto::console::gop::GraphicsOutput;
use uefi::proto::device_path::DevicePath;
use uefi::proto::device_path::build::{self, DevicePathBuilder};
use uefi::proto::loaded_image::LoadedImage;
use uefi::{cstr16, println};

const WANT: (usize, usize) = (3840, 2160);

#[entry]
fn main() -> Status {
    uefi::helpers::init().unwrap();
    {
        let Ok(gh) = boot::get_handle_for_protocol::<GraphicsOutput>() else { return Status::UNSUPPORTED };
        let Ok(mut gop) = boot::open_protocol_exclusive::<GraphicsOutput>(gh) else { return Status::UNSUPPORTED };
        let Some(mode) = gop.modes().find(|m| m.info().resolution() == WANT) else {
            println!("set-mode: no {}x{} mode", WANT.0, WANT.1);
            return Status::NOT_FOUND;
        };
        if let Err(e) = gop.set_mode(&mode) {
            println!("set-mode: set_mode failed: {:?}", e.status());
            return e.status();
        }
        // GOP closes here, so the menu can open it exclusively.
    }
    let path = cstr16!("\\EFI\\BOOT\\menu.efi");
    let bytes = {
        let Ok(sfs) = boot::get_image_file_system(boot::image_handle()) else { return Status::NOT_FOUND };
        match FileSystem::new(sfs).read(path) {
            Ok(b) => b,
            Err(_) => return Status::NOT_FOUND,
        }
    };
    // The menu finds its entries through its own LoadedImage device, so it is loaded with this ESP's device path.
    let device = {
        let Ok(li) = boot::open_protocol_exclusive::<LoadedImage>(boot::image_handle()) else { return Status::ABORTED };
        let Some(d) = li.device() else { return Status::ABORTED };
        d
    };
    let Ok(dev) = boot::open_protocol_exclusive::<DevicePath>(device) else { return Status::ABORTED };
    let mut storage = Vec::new();
    let mut b = DevicePathBuilder::with_vec(&mut storage);
    for node in dev.node_iter() {
        b = b.push(&node).unwrap();
    }
    let full = b.push(&build::media::FilePath { path_name: path }).and_then(|b| b.finalize()).unwrap();
    let child = match boot::load_image(boot::image_handle(), LoadImageSource::FromBuffer { buffer: &bytes, file_path: Some(full) }) {
        Ok(c) => c,
        Err(e) => return e.status(),
    };
    drop(dev);
    match boot::start_image(child) {
        Ok(()) => Status::SUCCESS,
        Err(e) => e.status(),
    }
}
