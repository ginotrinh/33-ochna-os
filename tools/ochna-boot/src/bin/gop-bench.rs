// OCHNA-D6: GOP benchmark for the boot menu (stage 6 round 1, plan step 1).
//! Lists the GOP modes and times full-screen frames two ways: firmware Blt from a RAM buffer, and direct copy into
//! the linear frame buffer. Writes the report to `\gop-bench.txt` on the ESP and prints it, then waits
//! 10 seconds so the owner can read it. Timing uses the TSC, calibrated against a 200 ms firmware stall.
#![no_main]
#![no_std]

extern crate alloc;

use alloc::format;
use alloc::string::String;
use alloc::vec;
use core::arch::x86_64::_rdtsc;
use core::time::Duration;
use uefi::fs::FileSystem;
use uefi::prelude::*;
use uefi::proto::console::gop::{BltOp, BltPixel, BltRegion, GraphicsOutput, PixelFormat};
use uefi::{boot, cstr16, println};

const FRAMES: u64 = 30;

/// TSC ticks per millisecond, measured against a firmware stall.
fn ticks_per_ms() -> u64 {
    let t0 = unsafe { _rdtsc() };
    boot::stall(Duration::from_millis(200));
    (unsafe { _rdtsc() } - t0) / 200
}

#[entry]
fn main() -> Status {
    uefi::helpers::init().unwrap();
    let mut report = String::new();
    let tpm = ticks_per_ms();
    report += &format!("tsc ticks/ms {tpm}\n");

    let handle = boot::get_handle_for_protocol::<GraphicsOutput>().unwrap();
    let mut gop = boot::open_protocol_exclusive::<GraphicsOutput>(handle).unwrap();
    for (i, m) in gop.modes().enumerate() {
        let (w, h) = m.info().resolution();
        report += &format!("mode {} {}x{} {:?} stride {}\n", i, w, h, m.info().pixel_format(), m.info().stride());
    }
    let info = gop.current_mode_info();
    let (w, h) = info.resolution();
    let stride = info.stride();
    report += &format!("current {w}x{h} {:?} stride {stride}\n", info.pixel_format());

    // Firmware Blt: one full frame per iteration, colour changes so nothing can be skipped.
    let mut buf = vec![BltPixel::new(0, 0, 0); w * h];
    let t0 = unsafe { _rdtsc() };
    for f in 0..FRAMES {
        let c = (f * 8) as u8;
        for p in buf.iter_mut() {
            *p = BltPixel::new(c, 0x59, 0xa8);
        }
        gop.blt(BltOp::BufferToVideo { buffer: &buf, src: BltRegion::Full, dest: (0, 0), dims: (w, h) }).unwrap();
    }
    let blt_us = (unsafe { _rdtsc() } - t0) * 1000 / tpm;
    report += &format!("blt fill+copy {FRAMES} frames {} us/frame\n", blt_us / FRAMES);

    // Fill cost alone, to separate CPU work from the copy to video memory.
    let t0 = unsafe { _rdtsc() };
    for f in 0..FRAMES {
        let c = (f * 8) as u8;
        for p in buf.iter_mut() {
            *p = BltPixel::new(c, 0x90, 0xd6);
        }
    }
    let fill_us = (unsafe { _rdtsc() } - t0) * 1000 / tpm;
    report += &format!("fill only {FRAMES} frames {} us/frame\n", fill_us / FRAMES);

    // Direct copy into the linear frame buffer (only for BGR/RGB formats with a CPU-visible buffer).
    if matches!(info.pixel_format(), PixelFormat::Bgr | PixelFormat::Rgb) {
        let mut fb = gop.frame_buffer();
        let base = fb.as_mut_ptr() as *mut u32;
        let src = buf.as_ptr() as *const u32;
        let t0 = unsafe { _rdtsc() };
        for _ in 0..FRAMES {
            for y in 0..h {
                unsafe { core::ptr::copy_nonoverlapping(src.add(y * w), base.add(y * stride), w) };
            }
        }
        let fb_us = (unsafe { _rdtsc() } - t0) * 1000 / tpm;
        report += &format!("framebuffer copy {FRAMES} frames {} us/frame\n", fb_us / FRAMES);
    } else {
        report += "framebuffer copy skipped: pixel format has no linear buffer\n";
    }

    println!("{report}");
    if let Ok(sfs) = boot::get_image_file_system(boot::image_handle()) {
        let mut fs = FileSystem::new(sfs);
        // OCHNA-D6: the ESP root always exists; a missing \ochna folder made the first write fail with NOT_FOUND.
        match fs.write(cstr16!("\\gop-bench.txt"), report.as_bytes()) {
            Ok(()) => println!("saved \\gop-bench.txt on the ESP"),
            Err(e) => println!("save failed: {e:?}"),
        }
    }
    boot::stall(Duration::from_secs(10));
    Status::SUCCESS
}
