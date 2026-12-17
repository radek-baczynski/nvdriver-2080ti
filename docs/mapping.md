# From a recurring bit flip to a 4 KiB page filter

All inputs are device-relative byte offsets for this 22 GiB TU102. The address transform is empirical. The included fitter assumes the previously calibrated subpartition transform and learns the remaining bank constraints. It cannot discover an arbitrary GPU layout from raw errors alone.

## Reproduce the fit

From the repository root run `bash tools/check.sh`. The [Python fitter](../calibration/fit15.py) reads hexadecimal offsets, one per line, and a tab-separated decoder table with columns `hex_offset subpartition decimal_bank`.

| Evidence | Count | Observed classification |
| --- | ---: | --- |
| [Training errors](../calibration/training.txt) | 7,869 | All excluded |
| [Held-out errors](../calibration/holdout.txt) | 14,063 | All excluded |
| [Additional offsets](../calibration/additional.txt) | 20 | All excluded |
| [MATS decoder samples](../calibration/mats.tsv) | 21,049 | 1,189 C1/bank 9 and 19,860 other labels matched |

The first two sets are disjoint by address and together span 17,484 distinct 4 KiB pages. Some pages can occur in both sets. Some decoder locations were deliberately selected near known failures. Decoder coverage is partial. These are sample counts, not a population-wide reliability estimate.

## Address transform

For a byte offset `p`, let `a = p >> 10` be the 1 KiB fragment number, `h = a >> 6` the 64 KiB block, `q = h // 11` the group and `x = a >> 9`. In the following pseudocode `parity(v)` is the number of set bits modulo two and `bit(y,i)` numbers bits from zero.

```text
y = (a & 15) XOR ((a >> 1) & 16) XOR 26
for i, m in enumerate([0x9f34, 0xf4ac, 0xd41f, 0x77a5, 0xcc44]):
    y = y XOR (parity(x & m) << i)
v = 4 + sum(bit(y,i) * w for i,w in enumerate([4,9,1,3,6]))
subpartition = (v - h) mod 11
```

C1 corresponds to 5 in this encoding. On the observed C1 failures we formed 47-bit vectors by concatenating a 32-bit one-hot encoding of `y` with 15 bits of `q`. Binary elimination produced four independent constraints. For bank 9, all four equalities `bit(y_mask,y) == parity(q & q_mask)` must hold.

| y mask | q mask |
| --- | --- |
| `0x8e718e71` | `0x169d` |
| `0x455dbaa2` | `0x09d3` |
| `0x2bd42bd4` | `0x1274` |
| `0xeff71008` | `0x7fff` |

## Mapping and accounting

Reject a 4 KiB page if **any** of its four 1 KiB fragments matches. Each 704 KiB group has 11 blocks and 176 pages. The four group parity bits select one of 16 table rows. Two blocks each lose two pages. This leaves 172 pages per group.

- 32,768 groups × 4 rejected pages × 4 KiB = **512 MiB** excluded.
- 32,768 groups × 172 retained pages = **5,636,096 pages**, or **22,016 MiB**.
- A 1 KiB match costs a whole page. The 512 MiB figure describes the exclusion, not the measured size of defective silicon.

[map15.rs](../tests/map15.rs) is extracted from [c16](../patches/nvdriver-c16.patch). `c15_at` converts a logical byte offset into an ordered physical location while preserving the offset within each page. `c15_reserve` pads a contiguous reservation by four pages per potentially touched group plus one extra group of slack, then rounds to 64 KiB. The driver owns and releases the whole reservation. `c15_capacity` scales complete pages by 43/44. Padding, device allocations and fragmentation reduce the largest real buffer.

The [Rust verifier](../tests/verify15.rs) compares the table mapper against a fragment-by-fragment decoder over the entire 22 GiB space, checks end-of-range behavior and samples reservation sizes at every 64 KiB start. Correct arithmetic does not validate the underlying physical hypothesis.

The patch targets ordinary video allocations on the tested path. Some fixed, explicitly ranged, nonzero-kind or contiguous requests are rejected. There is no guarantee for firmware-private use, graphics, unrelated allocation classes or arbitrary UVM paths. No VBIOS, fuses or memory channels were modified.
