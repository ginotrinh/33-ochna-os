// OCHNA-D6: write-combining experiment for the boot menu frame buffer (stage 6 round 1, direction 1).
//! Times full-frame copies into the GOP frame buffer as the firmware maps it (uncached on OVMF), then switches the
//! frame buffer pages to write-combining and times again. How: PAT entry 5 becomes WC, the page entries that map the
//! frame buffer select PAT index 5 (CR0.WP is cleared only while editing them), the TLB is flushed. Before returning,
//! the original PAT and page entries are put back. Report: `\wc-bench.txt` on the ESP.
//! This writes CPU state (an MSR, CR0, page tables); run it on real hardware only with the owner's approval.
#![no_main]
#![no_std]

extern crate alloc;

use alloc::format;
use alloc::string::String;
use alloc::vec;
use alloc::vec::Vec;
use core::arch::asm;
use core::arch::x86_64::_rdtsc;
use core::time::Duration;
use uefi::fs::FileSystem;
use uefi::prelude::*;
use uefi::proto::console::gop::{BltOp, BltPixel, BltRegion, GraphicsOutput};
use uefi::{boot, cstr16, println};

const IA32_PAT: u32 = 0x277;
const FRAMES: u64 = 30;
const PAT_WC: u64 = 1;
const PAT_SLOT: u64 = 5; // PAT bit + PWT: index 5, a duplicate WT slot in the firmware's PAT

fn rdmsr(msr: u32) -> u64 {
    let (lo, hi): (u32, u32);
    unsafe { asm!("rdmsr", in("ecx") msr, out("eax") lo, out("edx") hi, options(nomem, nostack, preserves_flags)) };
    ((hi as u64) << 32) | lo as u64
}

fn wrmsr(msr: u32, v: u64) {
    unsafe { asm!("wrmsr", in("ecx") msr, in("eax") v as u32, in("edx") (v >> 32) as u32, options(nostack, preserves_flags)) };
}

fn read_cr0() -> u64 {
    let v: u64;
    unsafe { asm!("mov {}, cr0", out(reg) v, options(nomem, nostack, preserves_flags)) };
    v
}

fn write_cr0(v: u64) {
    unsafe { asm!("mov cr0, {}", in(reg) v, options(nostack, preserves_flags)) };
}

fn flush_tlb() {
    unsafe { asm!("mov {0}, cr3", "mov cr3, {0}", out(reg) _, options(nostack, preserves_flags)) };
}

fn wbinvd() {
    unsafe { asm!("wbinvd", options(nostack, preserves_flags)) };
}

/// Pointer to the leaf page entry mapping `addr` and its page size in bytes (4-level paging, identity mapped).
fn leaf(addr: u64) -> Option<(*mut u64, u64)> {
    let cr3: u64;
    unsafe { asm!("mov {}, cr3", out(reg) cr3, options(nomem, nostack, preserves_flags)) };
    let mut table = cr3 & 0x000f_ffff_ffff_f000;
    for (level, shift) in [(0u8, 39u32), (1, 30), (2, 21), (3, 12)] {
        let p = (table + ((addr >> shift) & 0x1ff) * 8) as *mut u64;
        let e = unsafe { p.read_volatile() };
        if e & 1 == 0 {
            return None;
        }
        if level == 3 || (level > 0 && e & (1 << 7) != 0) {
            return Some((p, 1u64 << shift));
        }
        table = e & 0x000f_ffff_ffff_f000;
    }
    None
}

/// New page entry value selecting PAT index 5 (PAT=1, PCD=0, PWT=1). The PAT bit is bit 7 for 4 KiB pages, bit 12
/// for large pages.
fn with_slot5(e: u64, page: u64) -> u64 {
    let pat_bit = if page == 4096 { 1 << 7 } else { 1 << 12 };
    (e | pat_bit | (1 << 3)) & !(1 << 4)
}

fn time_copy(dst: *mut u32, src: &[u32], w: usize, h: usize, stride: usize, tpm: u64) -> u64 {
    let t0 = unsafe { _rdtsc() };
    for _ in 0..FRAMES {
        for y in 0..h {
            unsafe { core::ptr::copy_nonoverlapping(src.as_ptr().add(y * w), dst.add(y * stride), w) };
        }
    }
    (unsafe { _rdtsc() } - t0) * 1000 / tpm / FRAMES
}

#[entry]
fn main() -> Status {
    uefi::helpers::init().unwrap();
    let mut r = String::new();
    let t0 = unsafe { _rdtsc() };
    boot::stall(Duration::from_millis(200));
    let tpm = (unsafe { _rdtsc() } - t0) / 200;

    let handle = boot::get_handle_for_protocol::<GraphicsOutput>().unwrap();
    let mut gop = boot::open_protocol_exclusive::<GraphicsOutput>(handle).unwrap();
    let info = gop.current_mode_info();
    let (w, h) = info.resolution();
    let stride = info.stride();
    let (fb_base, fb_size) = {
        let mut fb = gop.frame_buffer();
        (fb.as_mut_ptr() as u64, fb.size() as u64)
    };
    r += &format!("gop {w}x{h} stride {stride} framebuffer {fb_base:#x} size {fb_size:#x}\n");

    let frame: Vec<u32> = (0..w * h).map(|i| 0x0040_90d6 ^ (i as u32 & 0xff)).collect();
    let blt_buf = vec![BltPixel::new(0x15, 0x59, 0xa8); w * h];
    let dst = fb_base as *mut u32;

    let uc_copy = time_copy(dst, &frame, w, h, stride, tpm);
    let tb = unsafe { _rdtsc() };
    for _ in 0..FRAMES {
        gop.blt(BltOp::BufferToVideo { buffer: &blt_buf, src: BltRegion::Full, dest: (0, 0), dims: (w, h) }).unwrap();
    }
    let uc_blt = (unsafe { _rdtsc() } - tb) * 1000 / tpm / FRAMES;
    r += &format!("before: framebuffer copy {uc_copy} us/frame, blt {uc_blt} us/frame\n");

    // Switch to WC: save state, change PAT slot 5, retarget the frame buffer pages, flush.
    let old_pat = rdmsr(IA32_PAT);
    let mut saved: Vec<(*mut u64, u64)> = Vec::new();
    let mut addr = fb_base;
    let end = fb_base + fb_size;
    let cr0 = read_cr0();
    unsafe { asm!("cli", options(nomem, nostack)) };
    wbinvd();
    wrmsr(IA32_PAT, (old_pat & !(0xff << (PAT_SLOT * 8))) | (PAT_WC << (PAT_SLOT * 8)));
    write_cr0(cr0 & !(1 << 16));
    while addr < end {
        match leaf(addr) {
            Some((p, page)) => {
                let e = unsafe { p.read_volatile() };
                if !saved.iter().any(|(q, _)| *q == p) {
                    saved.push((p, e));
                    unsafe { p.write_volatile(with_slot5(e, page)) };
                }
                addr = (addr & !(page - 1)) + page;
            }
            None => break,
        }
    }
    write_cr0(cr0);
    flush_tlb();
    wbinvd();
    unsafe { asm!("sti", options(nomem, nostack)) };
    r += &format!("switched {} page entries to PAT slot 5 = WC\n", saved.len());

    let wc_copy = time_copy(dst, &frame, w, h, stride, tpm);
    let tb = unsafe { _rdtsc() };
    for _ in 0..FRAMES {
        gop.blt(BltOp::BufferToVideo { buffer: &blt_buf, src: BltRegion::Full, dest: (0, 0), dims: (w, h) }).unwrap();
    }
    let wc_blt = (unsafe { _rdtsc() } - tb) * 1000 / tpm / FRAMES;
    r += &format!("after:  framebuffer copy {wc_copy} us/frame, blt {wc_blt} us/frame\n");

    // Restore the firmware's PAT and page entries before handing control back.
    unsafe { asm!("cli", options(nomem, nostack)) };
    wbinvd();
    write_cr0(cr0 & !(1 << 16));
    for (p, e) in &saved {
        unsafe { p.write_volatile(*e) };
    }
    write_cr0(cr0);
    wrmsr(IA32_PAT, old_pat);
    flush_tlb();
    wbinvd();
    unsafe { asm!("sti", options(nomem, nostack)) };
    r += &format!("restored PAT {:#x} and {} page entries\n", rdmsr(IA32_PAT), saved.len());

    println!("{r}");
    if let Ok(sfs) = boot::get_image_file_system(boot::image_handle()) {
        let mut fs = FileSystem::new(sfs);
        // OCHNA-D6: write to the ESP root, which always exists.
        match fs.write(cstr16!("\\wc-bench.txt"), r.as_bytes()) {
            Ok(()) => println!("saved \\wc-bench.txt on the ESP"),
            Err(e) => println!("save failed: {e:?}"),
        }
    }
    boot::stall(Duration::from_secs(10));
    Status::SUCCESS
}
