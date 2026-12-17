# Reproduce the experiment

Use the repository root as the working directory. The offline checks and compilers do not load a kernel module. Hardware steps assume an idle, disposable test host, a verified recovery path and explicit permission from its owner.

## Build the driver

Our host used Ubuntu x86-64, kernel `7.0.0-43-generic`, Rust 1.100.0 and R580 userspace `580.196.07`. Install Git, Bash, Make, the kernel build toolchain and matching headers, Python 3.10+, Rust including the `x86_64-unknown-none` target, and the dependencies in the [pinned upstream build guide](https://github.com/nvdriver/nvdriver/blob/510da5a72723ad5b8438ec52d6dd7f96aa8d2eee/README.md). Keep Python assertions enabled. Use a disposable build directory with room for a full upstream checkout.

```sh
# For rustup users with the lab toolchain installed
export RUSTUP_TOOLCHAIN=1.100.0
bash tools/check.sh
bash tools/prepare.sh
git -C build/nvdriver diff --stat
make -C build/nvdriver -j8 modules
ls -l build/nvdriver/kernel-open/nvidia_rs.ko
```

`prepare.sh` refuses to overwrite an existing destination. For a local clone, set `NVDRIVER_SOURCE=/absolute/path/to/nvdriver` before preparing. That mode extracts a Git archive at the pinned revision without local changes or history. Use the normal fetch for `git diff`. Keep modifications in versioned patches outside the ignored build tree.

## Compile the tests

Install the CUDA toolkit with `nvcc`, compatible host C++, CUDA headers and the linkable driver library. We rebuilt the binaries with CUDA 13.4.92. The script targets sm_75 and sm_86. Adjust those targets and the device assumptions if your hardware differs.

```sh
bash tools/build-tests.sh
export CUDA_DEVICE_ORDER=PCI_BUS_ID
nvidia-smi --query-gpu=index,pci.bus_id,name,memory.total,driver_version --format=csv
build/timed
```

With no arguments `timed` prints CUDA bus IDs and directed peer capability. It returns nonzero if the count differs from three. The CUDA probes are lab tools with fixed assumptions. Inspect arguments and available memory before running them.

## Before loading anything

1. Confirm a working stock-driver boot and recovery through a separate GPU, serial console or BMC. Save the original module selection, services, firmware, device bindings and library paths. Verify that nobody is using the GPUs, including containers, display services and VMs.
2. Follow the [field guide](field-guide.md) on the unfiltered driver. Validate physical size, PCI ID, BAR1 and every target's identity privately. Our GPU 0 was a 22 GiB TU102 at `0000:01:00.0`. The filter uses driver ID `0x100`, PCI device `0x1e04` and 256 MiB BAR1 in its selection paths. It has **no independent capacity or UUID check**. Changing CUDA order alone cannot retarget it. Audit all occurrences including `c15_object`. A wrongly matched 11 GiB board can be reported as 22,016 MiB.
3. Recalibrate on the actual hardware. Add a fail-closed identity and capacity check in your local loader. Review the [upstream installation and recovery guide](https://github.com/nvdriver/nvdriver/blob/510da5a72723ad5b8438ec52d6dd7f96aa8d2eee/docs/INSTALL.md) for signing, matching GSP firmware, device nodes and stock module conflicts. Verify that any installer uses the **patched** build and preserves your recovery path.
4. Our one-boot switch checked identities with the stock driver, waited for idle devices, stopped persistence, detached the stock modules, loaded the local `nvidia_rs.ko` with an explicit `pci_target` list, bound device nodes and selected matching R580 userspace. It restored the original stack on startup failure. These were the relevant lab parameters.

```text
runtime_engines=1 ga10x_gsp=1 gsp_abi=580 driver_version=auto
enable_resizable_bar=0 uvm_sysfs_compat=1 unpriv_profiling=0 gsp_route_trace=0
```

5. Keep the first trial temporary. Verify the loaded module and bus IDs again. Our expected [memory totals](../results/smi.log) were 22,016, 22,528 and 12,288 MiB. Stop on any unexpected device, capacity, kernel error, timeout or mismatch. Never copy a foreign host's boot configuration. No firmware flash or permanent channel disable is required for this method.

## Hardware test order

Run commands individually and inspect each result before proceeding. The examples below assume the original device order. `single15` targets GPU 0. `guard256` uses devices 0 and 1. `vmm18` requires exactly three visible devices. Large allocations may exhaust a busy GPU.

```sh
export CUDA_DEVICE_ORDER=PCI_BUS_ID
# GPU, MiB per buffer, buffer count, rounds, padding in MiB
build/memscan3 0 4 2 60 0
build/memscan3 0 64 1 1500 0
build/memscan3 1 64 1 300 0
build/memscan3 2 64 1 300 0
build/memscan3 0 256 82 48 0
build/single15 21320
```

Require zero bad words and a full CPU readback. `single15` steps down in 8 MiB increments on out-of-memory and prints the actual size. A capacity figure alone is insufficient.

```sh
# Executor, remote GPU, MiB
build/timed 0 1 80
build/timed 1 0 80
build/guard256 0 16
build/guard256 1 16
```

Repeat `timed` at 1, 2 and 16 MiB. Verify the output on both legs. A capability flag alone does not establish correct reads or writes.

```sh
# Owner, pressure (0/1), block count, requested MiB per block
for pressure in 0 1; do
  for owner in 0 1 2; do
    build/vmm18 "$owner" "$pressure" 4 2 || break 2
  done
done
build/vmm18 0 1 8 2
build/vmm18 1 1 8 2
build/vmm18 0 1 1 32
build/vmm18 1 1 1 32
```

The pressure case preallocates 612 MiB per GPU. Check `descriptors=2` for each 2080 Ti and `descriptors=1` for the 3060 on our topology. The test writes from every permitted device and compares the result on CPU. As a separate limit test, `build/vmm18 0 1 1 96` and `build/vmm18 1 1 1 96` returned exit 3 with `cuMemSetAccess=401 local_only=0`. The zero means the local retry succeeded. A different outcome calls for inspecting placement and topology.

## Run llama.cpp

Use an idle three-GPU host with NVIDIA Container Toolkit, Docker, `sudo -n docker` access, Python 3, a trusted local server image with curl, and your own model file. The wrapper runs with all GPUs visible, no container networking, a read-only model and no preload adapter. It stops and removes its own container on exit. It leaves local logs and generated text under `build/bench`.

```sh
bash tools/bench.sh /absolute/path/LFM2.5-24B-A2B-Q5_K_M.gguf
```

The default is the locally cached `ghcr.io/ggml-org/llama.cpp:server-cuda` with `--pull=never`. Set `LLAMA_IMAGE` to pin a specific local image. Our build was 11681 (`5e03a1ff4`), local image ID `sha256:53bec65a6120e8ab8cb76af725c3b05a7f098b5308c96e5d9f8dad98f1f1f639`. Tags can move. This ID identifies our local image and is not a registry manifest digest.

Confirm 41/41 layers, three model buffers, no preload, zero cache hits and the expected token counts. The wrapper reproduces the fixed English benchmark. Separate historical chat runs are summarized as timings only. See [measurements](../results/README.md).

## Roll back

Stop workloads first. Use the separate console to disable your experimental startup hook, undo any local library overrides, module blacklists and device bindings, and boot the saved stock configuration. Follow the matching upstream uninstall procedure if you installed through its installer. Check module identity, stock memory totals, device order and the healthy control. Quarantine the faulty device when unfiltered. Keep the known-good boot entry even after successful cold boots.
