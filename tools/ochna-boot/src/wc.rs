// OCHNA-D6: write-combining for the GOP frame buffer (SPEC stage 6 round 1, criterion 5; owner approved 2026-12-01).
//! The P50 firmware maps the frame buffer uncached (an MTRR UC range, no WC entry in the PAT), so a full 4K frame
//! takes about 164 ms through Blt. Pointing the frame buffer pages at a write-combining PAT entry cuts that to about
//! 5 ms (`out/gop-bench/wc-bench.txt`, measured on the P50). `on` switches PAT index 5 to WC and retargets the page
//! entries that map the frame buffer; `off` puts the firmware's PAT and page entries back. The menu calls `off`
//! before it starts another image (kernel stub, shim) and before it returns to systemd-boot, so nothing after the
//! menu sees the changed state. Anything unexpected (PAT slot 5 in use, a frame buffer page that is not mapped)
//! leaves everything as the firmware set it.
use alloc::vec::Vec;
use core::arch::asm;

const IA32_PAT: u32 = 0x277;
const PAT_WC: u64 = 1;
const PAT_WT: u64 = 4;
/// Index 5 = PAT bit + PWT. The firmware PAT on the P50 and OVMF is 0x0007040600070406, where 5 duplicates slot 1
/// (WT), so retyping it only affects the pages pointed at it here.
const SLOT: u64 = 5;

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

/// Pointer to the leaf page entry mapping `addr` and its page size (4-level paging, identity mapped by UEFI).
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

/// Page entry `e` selecting PAT index 5 (PAT=1, PCD=0, PWT=1); the PAT bit is bit 7 for 4 KiB pages, 12 for large.
fn with_slot(e: u64, page: u64) -> u64 {
    let pat_bit = if page == 4096 { 1 << 7 } else { 1 << 12 };
    (e | pat_bit | (1 << 3)) & !(1 << 4)
}

/// Run `f` with interrupts off, caches written back, and CR0.WP clear (page tables may be read-only); flush the TLB
/// and caches after.
fn edit(f: impl FnOnce()) {
    let cr0 = read_cr0();
    unsafe { asm!("cli", "wbinvd", options(nostack)) };
    write_cr0(cr0 & !(1 << 16));
    f();
    write_cr0(cr0);
    unsafe { asm!("mov {0}, cr3", "mov cr3, {0}", "wbinvd", "sti", out(reg) _, options(nostack)) };
}

pub struct Wc {
    base: u64,
    size: u64,
    old_pat: u64,
    /// Page entries changed by `on`, with their firmware values.
    saved: Vec<(*mut u64, u64)>,
}

impl Wc {
    pub fn new(base: u64, size: u64) -> Self {
        Wc { base, size, old_pat: 0, saved: Vec::new() }
    }

    /// Switch the frame buffer to write-combining. Returns false (and changes nothing) when PAT slot 5 is not the
    /// spare WT duplicate or a frame buffer page is not mapped.
    pub fn on(&mut self) -> bool {
        if !self.saved.is_empty() {
            return true;
        }
        let pat = rdmsr(IA32_PAT);
        if (pat >> (SLOT * 8)) & 0xff != PAT_WT || (pat >> 8) & 0xff != PAT_WT {
            return false;
        }
        let mut pages = Vec::new();
        let mut addr = self.base;
        while addr < self.base + self.size {
            let Some((p, page)) = leaf(addr) else { return false };
            if !pages.iter().any(|&(q, _, _)| q == p) {
                pages.push((p, unsafe { p.read_volatile() }, page));
            }
            addr = (addr & !(page - 1)) + page;
        }
        self.old_pat = pat;
        edit(|| {
            wrmsr(IA32_PAT, (pat & !(0xff << (SLOT * 8))) | (PAT_WC << (SLOT * 8)));
            for &(p, e, page) in &pages {
                unsafe { p.write_volatile(with_slot(e, page)) };
            }
        });
        self.saved = pages.into_iter().map(|(p, e, _)| (p, e)).collect();
        true
    }

    /// Put the firmware's PAT and page entries back; safe to call when `on` did nothing.
    pub fn off(&mut self) {
        if self.saved.is_empty() {
            return;
        }
        let (saved, old_pat) = (core::mem::take(&mut self.saved), self.old_pat);
        edit(|| {
            for &(p, e) in &saved {
                unsafe { p.write_volatile(e) };
            }
            wrmsr(IA32_PAT, old_pat);
        });
    }
}
