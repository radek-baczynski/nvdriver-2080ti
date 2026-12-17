# Instructions for coding agents

This repository records one hardware experiment. Start with [README.md](README.md), [field guide](docs/field-guide.md), [mapping](docs/mapping.md) and [reproduction steps](docs/reproduce.md). Preserve original measurements. Put new local runs under `build/`.

## Starter prompt

> Investigate my GPU using the nvdriver-2080ti method. Start read-only. Report the exact device, physical capacity, BAR1, driver, topology, healthy control and recovery path. Run the offline verifier. Determine whether corruption reproduces locally or only through peer access. Show me which data is missing before fitting a rule. Do not copy the recorded bank, slot, mask or geometry onto my card. Keep deployment temporary and separate from diagnosis. Report failed tests and the largest verified allocation.

## Decision procedure

1. **Inventory.** Match CUDA ordinals to PCI addresses and stable identity. Keep UUIDs, hostnames, raw virtual addresses and full kernel logs private. Check the user-authorized scope before any disruptive step. Stop if the target is ambiguous, occupied or the only recovery display.
2. **Offline first.** Run `bash tools/check.sh` with assertions enabled. Inspect the patch order. Keep the pinned base. Confirm the mapper used by tests matches the driver. This proves consistency for the recorded data only.
3. **Establish a control.** Compare unfiltered local tests, a healthy card and both peer directions. Separate mismatched data from failed access requests. If local data is clean and only peer access fails, investigate placement and routing before proposing a VRAM filter.
4. **Map the evidence.** Obtain same-lifetime physical mappings for owned test allocations. Use `tools/offsets.py` only on matched logs. Record natural errors independently of induced calibration labels. If no reliable translation exists, report that gap. Never fit the classifier to virtual addresses.
5. **Challenge the hypothesis.** Use disjoint offsets, preferably whole sessions and pages, independent positive and negative labels and coverage across the board. Reject a rule on any escaped failure. Compare a neighboring partition control and quantify false exclusions.
6. **Patch narrowly.** Audit every selector, allocation class, reservation, capacity report, local and remote PTE, queue path and release. Require a board-specific identity check outside the current hardcoded selectors. Never substitute unfiltered backing on failure. Keep the slow reference classifier separate from the optimized mapper. Require complete address-space checks before hardware deployment.
7. **Build and stage.** Run the kernel checker and compile the CUDA probes. Preserve a stock boot path and verify recovery. Module loading, reboots, firmware changes, disabling isolation, stopping workloads and persistent installation are separate operations. Do only what the owner authorized. The project requires no VBIOS modification.
8. **Verify and report.** Follow [the test sequence](docs/reproduce.md#hardware-test-order). On any silent corruption, stop, isolate the card and restore the known-good configuration. Report baseline, code revision, exact sizes, direction, descriptor counts, false negatives, timing method, negative cases and rollback status. Distinguish newly run checks from historical logs. Do not claim every CUDA path is protected or that a successful model load proves numerical correctness.

Keep public changes in English. Exclude firmware, proprietary tools, memory dumps, private prompts, credentials, device identifiers, model weights, compiled modules and host service files. Review each staged path and inspect generated screenshots before publication.
