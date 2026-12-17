#!/usr/bin/env bash
# Assemble c18 in a fresh directory. This script never builds or loads modules.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
base=510da5a72723ad5b8438ec52d6dd7f96aa8d2eee
dest="$root/build/nvdriver"
mkdir -p "$root/build"
mkdir "$dest" || { echo "Use a fresh checkout or move the existing build/nvdriver aside." >&2; exit 1; }
git -C "$dest" init -q
if [[ -n ${NVDRIVER_SOURCE:-} ]]; then
    # A local, possibly shallow clone. Ignore all working-tree changes.
    git -C "$NVDRIVER_SOURCE" archive "$base" | tar -xf - -C "$dest"
else
    git -C "$dest" fetch --no-tags --depth=1 https://github.com/nvdriver/nvdriver.git "$base"
    test "$(git -C "$dest" rev-parse FETCH_HEAD)" = "$base"
    git -C "$dest" checkout -q --detach FETCH_HEAD
fi
for name in 1367-local tu102-v6 nvdriver-c16 nvdriver-c18; do
    echo "Applying $name"
    git -C "$dest" apply --check "$root/patches/$name.patch"
    git -C "$dest" apply "$root/patches/$name.patch"
done
echo "Prepared $dest from $base"
