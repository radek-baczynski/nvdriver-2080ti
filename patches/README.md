# What each patch does

Apply in this order to commit `510da5a72723ad5b8438ec52d6dd7f96aa8d2eee`. The [preparation script](../tools/prepare.sh) checks each diff before applying it. Revision names are local experiment labels.

| Patch | Purpose |
| --- | --- |
| [1367-local](1367-local.patch) | Local adaptation of [RayJoeMan's PCIe peer work](https://github.com/nvdriver/nvdriver/pull/1367) including peer IDs, mailbox handling and BAR1 range checks |
| [tu102-v6](tu102-v6.patch) | TU102 small-BAR routing and allocation preferences. Avoids a cached non-identity PCIe route that gave incorrect reads on this pair |
| [nvdriver-c16](nvdriver-c16.patch) | Bank-aware 4 KiB mapping, allocation accounting, local and peer translation, queue handling and placement changes for small peer buffers |
| [nvdriver-c18](nvdriver-c18.patch) | Adjusts physical placement for peer-visible VMM allocations under pressure |

The full stack changes seven Rust files. Start with `src/nvidia/src/rmapi/memory.rs` for the mapper, `src/nvidia/src/rmapi/gpu.rs` for allocation and `src/nvidia/kernel/gsp_route.rs` for mapping and reporting. Look for `c15_` symbols. The name survived from the first bank-specific version. The v6 patch alone leaves the bad memory accessible. Revisions c13 and c14 are historical comparisons.

## Why cuMemSetAccess returned 401

[llama.cpp build 11681](https://github.com/ggml-org/llama.cpp/blob/5e03a1ff4/ggml/src/ggml-cuda/ggml-cuda.cu#L640-L679) requests access for peer-capable devices when growing its CUDA VMM pool. A mapped virtual range can be contiguous while its physical backing is outside the peer's reach. In one c16 trace, a 2 MiB grant on the second 2080 Ti occupied [254, 256) MiB. The last 512 KiB belonged to the peer mailbox. Another allocation landed above the aperture entirely. Repeating the access request for the local GPU alone succeeded.

c18 changes placement on small-BAR TU102s. Once usage reaches 256 MiB, ordinary eligible requests preferentially leave the top 48 MiB of the aperture available. Of that, 47.5 MiB remains below the mailbox. The observed R580 `coherency() == 1` value is a hint for shared requests. It grants no permissions. When a low placement fails, the allocator tries high VRAM before falling back to the full heap. UVM still rejects unreachable mappings.

This is a soft preference, sensitive to allocation order, fragmentation and driver version. The [96 MiB counterexample](../results/vmm-0-limit.log) is intentional evidence of the limit. A regular 80 MiB peer test uses different allocation conditions. It cannot establish a universal VMM limit. For the before/after comparison see [results](../results/README.md).
