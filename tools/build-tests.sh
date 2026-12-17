#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
for source in tests/cuda/*.cu; do
    nvcc -O3 -std=c++17 -gencode arch=compute_75,code=sm_75 \
        -gencode arch=compute_86,code=sm_86 "$source" -lcuda -o "build/$(basename "$source" .cu)"
done
