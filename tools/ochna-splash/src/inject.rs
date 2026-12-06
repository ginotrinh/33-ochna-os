// OCHNA-D6: a virtual keyboard that presses Esc, for the automatic test of the splash's log view.
//! `ochna-splash --press-esc <seconds>...` creates a uinput keyboard, waits long enough for the splash to open the new
//! `/dev/input/event*` node (it looks for new nodes every second), then presses and releases Esc once at each given
//! time (seconds after the command started). The splash reads the node like any other keyboard, so this exercises the
//! evdev path, the toggle and the drawing; it does not test the physical keyboard, whose driver (i8042, atkbd) is built
//! into the kernel and registers before the splash starts.
use std::os::fd::AsRawFd;
use std::time::{Duration, Instant};

const UI_SET_EVBIT: libc::c_ulong = 0x4004_5564;
const UI_SET_KEYBIT: libc::c_ulong = 0x4004_5565;
const UI_DEV_SETUP: libc::c_ulong = 0x405c_5503;
const UI_DEV_CREATE: libc::c_ulong = 0x5501;
const UI_DEV_DESTROY: libc::c_ulong = 0x5502;
const EV_SYN: u16 = 0;
const EV_KEY: u16 = 1;
const KEY_ESC: u16 = 1;
/// The splash opens new input nodes once a second; the first press waits this long after the device exists.
const SETTLE: Duration = Duration::from_millis(1300);

/// struct uinput_setup of linux/uinput.h: struct input_id (bus, vendor, product, version), name[80], ff_effects_max.
#[repr(C)]
struct UinputSetup {
    bustype: u16,
    vendor: u16,
    product: u16,
    version: u16,
    name: [u8; 80],
    ff_effects_max: u32,
}

/// One struct input_event of 64-bit Linux: timeval (zero, the kernel stamps it), type, code, value.
pub fn event_bytes(kind: u16, code: u16, value: i32) -> [u8; 24] {
    let mut e = [0u8; 24];
    e[16..18].copy_from_slice(&kind.to_le_bytes());
    e[18..20].copy_from_slice(&code.to_le_bytes());
    e[20..24].copy_from_slice(&value.to_le_bytes());
    e
}

fn write_event(fd: i32, kind: u16, code: u16, value: i32) -> std::io::Result<()> {
    let e = event_bytes(kind, code, value);
    // SAFETY: writes the 24 bytes of a local array to an fd opened here.
    let n = unsafe { libc::write(fd, e.as_ptr().cast(), e.len()) };
    if n == e.len() as isize { Ok(()) } else { Err(std::io::Error::last_os_error()) }
}

fn ioctl(fd: i32, request: libc::c_ulong, arg: libc::c_ulong) -> std::io::Result<()> {
    // SAFETY: the requests are the uinput ones above with an int argument.
    if unsafe { libc::ioctl(fd, request, arg) } < 0 { Err(std::io::Error::last_os_error()) } else { Ok(()) }
}

/// Press and release Esc at each of `at` (seconds after this call), in order.
pub fn press_esc_at(at: &[f64]) -> std::io::Result<()> {
    let file = std::fs::OpenOptions::new().write(true).open("/dev/uinput")?;
    let fd = file.as_raw_fd();
    ioctl(fd, UI_SET_EVBIT, EV_KEY as libc::c_ulong)?;
    ioctl(fd, UI_SET_KEYBIT, KEY_ESC as libc::c_ulong)?;
    let mut setup = UinputSetup { bustype: 0x06, vendor: 0x1, product: 0x1, version: 1, name: [0; 80], ff_effects_max: 0 };
    let name = b"ochna-splash test keyboard";
    setup.name[..name.len()].copy_from_slice(name);
    // SAFETY: UI_DEV_SETUP takes a pointer to a struct uinput_setup, which `setup` is.
    if unsafe { libc::ioctl(fd, UI_DEV_SETUP, &setup as *const UinputSetup) } < 0 {
        return Err(std::io::Error::last_os_error());
    }
    ioctl(fd, UI_DEV_CREATE, 0)?;
    let start = Instant::now();
    std::thread::sleep(SETTLE);
    for &t in at {
        let wait = Duration::from_secs_f64(t.max(0.0)).saturating_sub(start.elapsed());
        std::thread::sleep(wait);
        write_event(fd, EV_KEY, KEY_ESC, 1)?;
        write_event(fd, EV_SYN, 0, 0)?;
        std::thread::sleep(Duration::from_millis(60));
        write_event(fd, EV_KEY, KEY_ESC, 0)?;
        write_event(fd, EV_SYN, 0, 0)?;
    }
    std::thread::sleep(Duration::from_millis(500));
    ioctl(fd, UI_DEV_DESTROY, 0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_event_has_the_input_event_layout_the_splash_reads() {
        let e = event_bytes(EV_KEY, KEY_ESC, 1);
        assert_eq!(e.len(), 24);
        assert!(crate::logview::esc_pressed_in(&e), "the splash must read what the injector writes");
        assert!(!crate::logview::esc_pressed_in(&event_bytes(EV_KEY, KEY_ESC, 0)), "a release is not a press");
        assert_eq!(&e[..16], &[0u8; 16], "the timeval stays zero");
    }

    #[test]
    fn the_setup_struct_is_92_bytes_as_the_ioctl_number_says() {
        assert_eq!(std::mem::size_of::<UinputSetup>(), 92);
        assert_eq!((UI_DEV_SETUP >> 16) & 0x3fff, 92, "the size field of UI_DEV_SETUP");
    }
}
