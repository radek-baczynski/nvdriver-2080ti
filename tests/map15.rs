// TU102 22 GiB at 01:00.0 only. Exclude C1/bank 9 at 4 KiB granularity.
// Each 11 * 64 KiB group has two affected blocks. Each loses two pages.
// Pairs (block index, transformed partition key) sorted by block index.
const C15_BAD: [[(u8,u8);2];16] = [
    [(1,14),(9,28)],[(0,10),(10,0)],[(3,1),(7,19)],[(4,5),(5,15)],
    [(2,8),(8,2)],[(0,4),(9,6)],[(2,7),(7,13)],[(4,11),(6,9)],
    [(1,3),(9,17)],[(0,31),(10,21)],[(3,12),(7,30)],[(5,16),(6,26)],
    [(2,29),(8,23)],[(1,25),(10,27)],[(3,18),(8,24)],[(4,22),(6,20)],
];

#[inline(always)]
fn c15_key(q: u32) -> usize {
    let mut key = 0;
    for (i,m) in [0x169d,0x09d3,0x1274,0x7fff].iter().enumerate() {
        key |= ((q & *m).count_ones() as usize & 1) << i;
    }
    key
}

#[inline(never)]
fn c15_at(base: u64, off: u64) -> Option<u64> {
    if base & (PAGE_64K-1) != 0 || base >= (22u64<<30) || off >= (22016u64<<20) { return None; }
    let h = base / PAGE_64K;
    let (b0, b1) = (h / 11, h % 11);
    let mut idx = b0*172 + b1*16 + off/PAGE_4K;
    for (block,_) in C15_BAD[c15_key(b0 as u32)] {
        if (block as u64) < b1 { idx -= 2; }
    }
    let q = idx/172;
    if q >= 32768 { return None; }
    let mut page = idx % 172;
    for (block,y) in C15_BAD[c15_key(q as u32)] {
        let start = (block as u64)*16;
        if page < start { break; }
        if page >= start+14 { page += 2; continue; }
        let x = (q as u32 * 11 + block as u32) >> 3;
        let mut u = (y as u32) ^ 26;
        for (i,m) in [0xd41f,0x77a5,0xcc44].iter().enumerate() {
            u ^= ((x & *m).count_ones() & 1) << (i+2);
        }
        let first = start + (((u & 12)>>2) | ((u & 16)>>1)) as u64;
        if page >= first { page += 1; }
        if page >= first+4 { page += 1; }
        break;
    }
    Some((q*176 + page)*PAGE_4K + (off & (PAGE_4K-1)))
}

// At most ceil(N/172)+1 groups touched by N consecutive logical pages.
// Physical reservations always include padding and are released in full.
pub fn c15_reserve(size: u64) -> u64 {
    let n = size.div_ceil(PAGE_4K);
    (n + 4*(n.div_ceil(172)+1)).div_ceil(16).saturating_mul(PAGE_64K)
}

pub fn c15_capacity(physical: u64) -> u64 {
    (physical/PAGE_4K)*43/44*PAGE_4K
}
