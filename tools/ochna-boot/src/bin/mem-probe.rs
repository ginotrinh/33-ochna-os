// OCHNA-D6: read-only probe of the frame buffer memory type (stage 6 round 1, plan step 1, direction 1).
//! Reports the GOP frame buffer address, the MTRR setup (capabilities, default type, every variable range), the PAT
//! MSR and the page-table entry that maps the frame buffer, then the effective memory type (UC, WC, WT, WP, WB).
//! Only reads CPUID, MSRs, CR3, CR4 and page tables; writes nothing to the CPU. Report: `\mem-probe.txt` on the ESP.
#![no_main]
#![no_std]

extern crate alloc;

use alloc::format;
use alloc::string::String;
use core::arch::asm;
use core::arch::x86_64::__cpuid;
use core::time::Duration;
use uefi::fs::FileSystem;
use uefi::prelude::*;
use uefi::proto::console::gop::GraphicsOutput;
use uefi::{boot, cstr16, println};

const IA32_MTRRCAP: u32 = 0xfe;
const IA32_MTRR_DEF_TYPE: u32 = 0x2ff;
const IA32_MTRR_PHYSBASE0: u32 = 0x200;
const IA32_PAT: u32 = 0x277;

fn rdmsr(msr: u32) -> u64 {
    let (lo, hi): (u32, u32);
    unsafe { asm!("rdmsr", in("ecx") msr, out("eax") lo, out("edx") hi, options(nomem, nostack, preserves_flags)) };
    ((hi as u64) << 32) | lo as u64
}

fn cr(n: u8) -> u64 {
    let v: u64;
    unsafe {
        match n {
            0 => asm!("mov {}, cr0", out(reg) v, options(nomem, nostack, preserves_flags)),
            3 => asm!("mov {}, cr3", out(reg) v, options(nomem, nostack, preserves_flags)),
            _ => asm!("mov {}, cr4", out(reg) v, options(nomem, nostack, preserves_flags)),
        }
    }
    v
}

fn mem_type(t: u64) -> &'static str {
    match t & 7 {
        0 => "UC",
        1 => "WC",
        4 => "WT",
        5 => "WP",
        6 => "WB",
        7 => "UC-",
        _ => "reserved",
    }
}

/// Walk the 4-level page tables (identity mapped in UEFI) for `addr`; return (entry, level, pat_index).
/// Level 1 = 1 GiB page, 2 = 2 MiB page, 3 = 4 KiB page. The PAT bit is bit 7 for 4 KiB and bit 12 for large pages.
fn walk(addr: u64) -> Option<(u64, u8, u64)> {
    let mut table = cr(3) & 0x000f_ffff_ffff_f000;
    for (level, shift) in [(0u8, 39u32), (1, 30), (2, 21), (3, 12)] {
        let idx = (addr >> shift) & 0x1ff;
        let entry = unsafe { core::ptr::read_volatile((table + idx * 8) as *const u64) };
        if entry & 1 == 0 {
            return None;
        }
        let large = level > 0 && level < 3 && entry & (1 << 7) != 0;
        if level == 3 || large {
            let pat_bit = if level == 3 { (entry >> 7) & 1 } else { (entry >> 12) & 1 };
            let pat_index = (pat_bit << 2) | (((entry >> 4) & 1) << 1) | ((entry >> 3) & 1);
            return Some((entry, level, pat_index));
        }
        table = entry & 0x000f_ffff_ffff_f000;
    }
    None
}

#[entry]
fn main() -> Status {
    uefi::helpers::init().unwrap();
    let mut r = String::new();

    let handle = boot::get_handle_for_protocol::<GraphicsOutput>().unwrap();
    let mut gop = boot::open_protocol_exclusive::<GraphicsOutput>(handle).unwrap();
    let (w, h) = gop.current_mode_info().resolution();
    let mut fb = gop.frame_buffer();
    let fb_base = fb.as_mut_ptr() as u64;
    let fb_size = fb.size() as u64;
    r += &format!("gop {w}x{h} framebuffer base {fb_base:#x} size {fb_size:#x}\n");

    // Physical address width decides which mask bits are real (MTRR range size).
    let maxphy = if __cpuid(0x8000_0000).eax >= 0x8000_0008 { __cpuid(0x8000_0008).eax & 0xff } else { 36 };
    let phys_mask = (1u64 << maxphy) - 1;
    r += &format!("maxphyaddr {maxphy}\n");
    let cap = rdmsr(IA32_MTRRCAP);
    let vcnt = cap & 0xff;
    let def = rdmsr(IA32_MTRR_DEF_TYPE);
    r += &format!("mtrrcap {cap:#x}: {vcnt} variable, fixed {}, wc supported {}\n", (cap >> 8) & 1, (cap >> 10) & 1);
    r += &format!("mtrr default {def:#x}: enabled {}, fixed enabled {}, default type {}\n", (def >> 11) & 1, (def >> 10) & 1, mem_type(def));

    let mut fb_mtrr = String::from("no variable MTRR covers the frame buffer (default type applies)");
    let mut free = 0;
    for i in 0..vcnt as u32 {
        let base = rdmsr(IA32_MTRR_PHYSBASE0 + 2 * i);
        let mask = rdmsr(IA32_MTRR_PHYSBASE0 + 2 * i + 1);
        let valid = (mask >> 11) & 1 == 1;
        if !valid {
            free += 1;
        }
        let pm = mask & phys_mask & !0xfff;
        let pb = base & phys_mask & !0xfff;
        let size = if pm == 0 { 0 } else { (!pm & phys_mask) + 1 };
        r += &format!("mtrr{i} valid {} base {pb:#x} size {size:#x} type {}\n", valid as u8, mem_type(base));
        if valid && (fb_base & pm) == (pb & pm) {
            fb_mtrr = format!("variable MTRR {i} covers the frame buffer with type {}", mem_type(base));
        }
    }
    r += &format!("free variable MTRRs: {free}\n{fb_mtrr}\n");

    let pat = rdmsr(IA32_PAT);
    r += &format!("pat {pat:#018x}:");
    for i in 0..8 {
        r += &format!(" {i}={}", mem_type(pat >> (i * 8)));
    }
    r += "\n";

    let cr0 = cr(0);
    r += &format!("cr0 {cr0:#x} write-protect {}\n", (cr0 >> 16) & 1);
    let cr4 = cr(4);
    r += &format!("cr3 {:#x} cr4 {cr4:#x} la57 {}\n", cr(3), (cr4 >> 12) & 1);
    if (cr4 >> 12) & 1 == 1 {
        r += "5-level paging: walk skipped\n";
    } else {
        match walk(fb_base) {
            Some((entry, level, idx)) => {
                let page = ["512G", "1G", "2M", "4K"][level as usize];
                r += &format!("page entry {entry:#018x} ({page} page) pat index {idx} -> {}\n", mem_type(pat >> (idx * 8)));
            }
            None => r += "frame buffer not mapped in the page tables\n",
        }
        // Can the page tables be edited? The top table page must itself be mapped writable (R/W bit 1).
        match walk(cr(3) & 0x000f_ffff_ffff_f000) {
            Some((entry, _, _)) => r += &format!("page-table page writable {}, entry {entry:#018x}\n", (entry >> 1) & 1),
            None => r += "page-table page not mapped\n",
        }
    }

    println!("{r}");
    if let Ok(sfs) = boot::get_image_file_system(boot::image_handle()) {
        let mut fs = FileSystem::new(sfs);
        // OCHNA-D6: write to the ESP root, which always exists.
        match fs.write(cstr16!("\\mem-probe.txt"), r.as_bytes()) {
            Ok(()) => println!("saved \\mem-probe.txt on the ESP"),
            Err(e) => println!("save failed: {e:?}"),
        }
    }
    boot::stall(Duration::from_secs(10));
    Status::SUCCESS
}
