# Using a faulty 22 GiB RTX 2080 Ti for CUDA inference

One memory bit kept flipping on a modified TU102. We traced the errors to **C1, bank 9**, then changed the [nvdriver](https://github.com/nvdriver/nvdriver) allocator and page mappings to skip every 4 KiB page predicted to touch that bank. The card now reports **21.5 GiB**. A single **21,184 MiB** allocation passed 48 GPU comparisons and a CPU check of all 5,553,258,496 words.

We also got bidirectional CUDA peer access working between two 2080 Ti cards and ran unmodified llama.cpp with native CUDA virtual memory management (VMM) across both cards and an RTX 3060.

> [!WARNING]
> This is an experimental kernel driver patch series for **one specific board**. The fault is still present. The code can silently corrupt results, crash the host or target the wrong GPU. A stock 11 GiB board can match the hardcoded selectors. Do not load it based on the model name or PCI slot alone. Keep a working stock boot path and a separate console.

![Reported VRAM rose from 5.5 to 13.75 to 21.5 GiB as the exclusion narrowed](docs/memory.png)

## Start here

- **Diagnosing another card?** Follow the [field guide](docs/field-guide.md). Start with an unfiltered local memory test and a healthy control.
- **Working with a coding agent?** Give it [AGENTS.md](AGENTS.md) and the [handoff prompt](AGENTS.md#starter-prompt).
- **Reviewing the code?** Read the [address model](docs/mapping.md) and [patch guide](patches/README.md).
- **Reproducing the experiment?** See [build, test and rollback](docs/reproduce.md) and [captured results](results/README.md).

### Verify the mapping without a GPU

With Bash, Python 3.10+ and Rust (tested on 1.100.0), run from this repository's root with Python assertions enabled.

```sh
git clone https://github.com/radek-baczynski/nvdriver-2080ti.git
cd nvdriver-2080ti
bash tools/check.sh
```

The check refits the bank rule, checks the held-out offsets and MATS labels, compares the standalone Rust mapper with the patch and walks the entire modeled address space. Expect `PASS 5636096 distinct ordered pages, rejected 131072 pages. 22016 MiB.` This verifies the model against the included evidence. Only fresh measurements can establish whether it fits your card.

## What worked

| Test on c18 | Observation |
| --- | --- |
| Local CUDA memory | 82 × 256 MiB over 48 rounds and 64 MiB over 1,500 rounds each returned zero bad words |
| Peer access, 2080 Ti pair | 80 MiB reads at 4.01–4.02 GB/s and writes at 13.17–13.52 GB/s. Both directions passed 256 patterns at 16 MiB |
| VMM with prior allocations | 4 × 2 MiB, 8 × 2 MiB and 1 × 32 MiB passed on both 2080 Ti cards. **1 × 96 MiB still failed with 401** |
| Three-GPU inference | LFM2.5-24B-A2B Q5_K_M, 41/41 layers on GPU, median **115.66 generated tokens/s** across three fixed-length runs |

![Prompt processing and generation on two 2080 Ti cards and one RTX 3060](docs/inference.png)

Both screenshots show [report pages](tools/report.py) generated from the [measurements](results/). The 3060 contributed to inference and had local VMM access only. This experiment establishes neither full peer connectivity nor general CUDA compatibility. The narrower mapping also has a bandwidth cost. See [measurements and limitations](results/README.md).

## Source and credits

`bash tools/prepare.sh` fetches [nvdriver at 510da5a](https://github.com/nvdriver/nvdriver/tree/510da5a72723ad5b8438ec52d6dd7f96aa8d2eee) and applies the four patches into `build/nvdriver`. It never installs a driver. The patch format keeps the changes reviewable and avoids redistributing upstream captures, firmware, diagnostic binaries and host configuration.

Thanks to QuixiAI / Eric Hartford and the nvdriver contributors, and to [RayJoeMan for the PCIe P2P work in PR #1367](https://github.com/nvdriver/nvdriver/pull/1367). This is an independent lab experiment. See [MIT license](LICENSE) and [upstream notices](https://github.com/nvdriver/nvdriver/blob/510da5a72723ad5b8438ec52d6dd7f96aa8d2eee/NOTICE.txt).
