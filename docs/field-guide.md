# How to investigate another modified GPU

The method transfers better than the constants. Start with a machine you can recover, a card you can identify by stable hardware identity, and a workload whose output you can check. A bad memory cell can silently change a model weight without causing a crash.

## 1. Separate local corruption from peer transport

Keep a known-good boot option, independent console and stock driver. Drain GPU jobs. Save the original driver, kernel, firmware, clocks, topology, PCI addresses, physical capacities and BAR1 sizes. Keep UUIDs private. Verify that CUDA ordinals map to the intended cards after every reboot. Use stock clocks and record temperature and power conditions.

Compile the [diagnostics](reproduce.md#compile-the-tests). On an unfiltered driver, start with small local buffers. Replace indices with your verified assignments. The example uses a suspect GPU 0 and healthy GPU 1. A mismatch returns exit code 3.

```sh
export CUDA_DEVICE_ORDER=PCI_BUS_ID
build/memscan3 0 4 2 300 0 > build/suspect.log
build/memscan3 1 4 2 300 0 > build/control.log
build/memscan3 0 4 2 300 8 > build/shifted.log
```

Read `SCAN`, `HIT` and `END`. Record the expected value, observed value, XOR, two CPU rereads and buffer offset. Vary padding and allocation size between runs. On our stock NVIDIA driver the first two tests found [688 bad words](../results/unfiltered-after0.log) and [zero](../results/unfiltered-after1.log). A repeated 0 → 1 flip produced `0x00000002`. That immediately made a purely peer-related explanation insufficient.

If only remote tests fail, investigate mapping, topology and allocation pressure before retiring any pages. If the healthy control fails, check the test and the wider system first. If errors move between unrelated bits or banks, retire the card from correctness-sensitive use and investigate hardware. Do not copy this patch to chase a moving fault.

## 2. Collect device offsets while the allocation is alive

CUDA virtual addresses can be reused. Our unfiltered instrumented nvdriver runs recorded the GPU-local physical segments backing each live allocation. Join each hit to its own mapping by GPU, process, allocation and lifetime. For a linear segment the formula is

```text
device_offset = segment_vram_base + (hit_va - segment_va_base)
```

A new board needs its own mapping capture. The stock CUDA test prints virtual addresses only. The published patch series does not export a general-purpose physical address tracer. Use an instrumented allocator or mapping trace for your own test buffers. Capture the final PTE backing if the object is scattered. Never assume a CUDA pointer or BAR address is a VRAM offset.

[tools/offsets.py](../tools/offsets.py) accepts one complete `memscan3` log and a matching map whose last three whitespace-separated fields are hexadecimal VA start, VRAM byte offset and byte length. It rejects ambiguous mappings, incomplete hit lists and inconsistent rereads. For a 22 GiB physical card run

```sh
python3 tools/offsets.py build/suspect.log build/suspect.map --physical-mib 22528 > build/offsets.txt
```

The same translation on two unfiltered v6 scans gave 1,012 and 944 hits at 446 distinct addresses in the 172–188 MiB window. Collect additional runs across the entire board. Our larger dataset had failures in every GiB, so simply reducing the advertised capacity at the top would still expose corrupt memory.

## 3. Test the suspected channel before changing the allocator

Ordinary MATS 400.184 passes over 0–20 MiB and 172–188 MiB found **zero** spontaneous errors. CUDA reproduced them. In separate isolated calibration runs we deliberately changed bit 1 in selected words of a disposable test buffer during known patterns, then used the diagnostic decoder to label those addresses. The initial 446 locations all mapped to FBIOC1, line C033, bank 9. We never counted deliberately induced errors as hardware failures.

Use a trusted decoder or independently verified address map for your board. Keep natural failures, synthetic labels and controls separate. This repository provides the resulting labels and analysis, without MATS binaries or a fault injector. No evidence here identifies a specific solder joint, package or PCB pad.

Our next test used application-level buffers that skipped selected fragments. This provided a useful control before changing the kernel.

| Wrong 32-bit words across two series | Full buffer | Skip C0 | Skip C1 |
| --- | ---: | ---: | ---: |
| GPU 0 local | 6,004 | 6,625 | 0 |
| GPU 0 → GPU 1 | 1,049 | 1,601 | 0 |
| GPU 1 → GPU 0 | 264 | 284 | 0 |

Each variant ran 2,400 local rounds or 1,800 peer rounds. Skipping the adjacent C0 subpartition left the problem intact. Only the test buffers were protected at this stage.

## 4. Narrow the exclusion and try to disprove it

Fit on one set of physical offsets. Freeze the rule before checking it against different offsets, later sessions, independent labels, and samples far away from the original failure. Prefer holding out whole pages and runs when possible. Keep both positive and negative controls. Check the [model and its limits](mapping.md). If a single natural failure escapes, reject the candidate. A broader rule or a hardware repair may be appropriate.

For a new geometry rederive the address transform, bank constraints, page table, capacity, alignment and reservation bounds. Build a slow reference classifier and compare every page with the optimized mapper. Require strictly increasing, non-aliased, in-bounds backing and agreement across local and peer mappings. Test adjacent allocations, partial ranges, free/reuse and exhaustion.

## 5. Validate from small buffers to inference

Follow the [test sequence](reproduce.md). Check memory before enabling peer workloads. Test reads and writes in both directions against CPU data. Compare local-only and peer VMM under pressure. Run the exact workload against a known-good reference, including output checks, then cold-boot and repeat before considering persistence. Keep a log of new errors over time. One clean inference run cannot certify a card.

If corruption returns, stop serving results, restore the known-good driver and isolate the suspect GPU. A rollback removes the filter. It does not repair the card.
