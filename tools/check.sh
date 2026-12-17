#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
python3 tests/check_results.py
(cd calibration && python3 fit15.py)
python3 - <<'PY'
from pathlib import Path
lines = Path("patches/nvdriver-c16.patch").read_text().splitlines()
added = "\n".join(line[1:] for line in lines if line.startswith("+"))
if Path("tests/map15.rs").read_text().strip() not in added:
    raise SystemExit("The test mapper differs from the patch")
PY
rustc -O tests/verify15.rs -o build/verify15
build/verify15
