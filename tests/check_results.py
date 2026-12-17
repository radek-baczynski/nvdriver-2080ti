"""Check published measurements and the scan-to-offset helper without touching a GPU."""
import csv
from pathlib import Path
import statistics
import sys

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "tools"))
from offsets import translate

if not __debug__:
    raise SystemExit("Enable Python assertions")

def log(name):
    return (root / "results" / (name + ".log")).read_text()

sample = """SCAN gpu=0
HIT va=1024 got=00000002 want=00000000 again=00000002,00000002
END bad_words=1"""
span = "1000 2000 40"
assert translate(sample, span, 0x3000) == (1, [0x2024])
for bad in ("", "1000 2000 27", span + "\n1000 2010 40", "1000 3000 40"):
    try:
        translate(sample, bad, 0x3000)
    except ValueError:
        continue
    raise AssertionError("Invalid map accepted")

for name in ("small", "big", "control", "control2"):
    assert "END bad_words=0 bad_chunks=0 mask=00000000" in log(name)
assert "PASS 21184 MiB, 48 GPU comparisons and 5553258496 words checked on CPU" in log("single")
assert log("baseline").count("PASS 8 MiB") == 4
assert log("baseline").count("cuMemSetAccess=401 local_only=0") == 2
assert log("after").count("PASS 8 MiB") == 6
assert log("after").count("descriptors=2") == 4
assert log("restart").count("PASS 8 MiB") == 3
for owner in (0, 1):
    for size in (1, 2, 16, 80):
        result = log(f"peer-{owner}-{size}")
        assert f"executor={owner} remote={1-owner} {size} MiB cap=1 enabled" in result
        assert result.count("PASS") == 2 and result.rstrip().endswith("OK")
    assert "PASS 256 patterns" in log(f"guard-{owner}")
    for size in (16, 32):
        assert f"PASS {size} MiB" in log(f"vmm-{owner}-{size}")
    assert "cuMemSetAccess=401 local_only=0" in log(f"vmm-{owner}-limit")

with (root / "results" / "inference.csv").open() as f:
    rows = list(csv.DictReader(f))
fixed = [r for r in rows if r["test"] == "pp512-tg256"]
assert len(fixed) == 3
assert all((r["prompt_n"], r["predicted_n"], r["cache_n"]) == ("512", "256", "0") for r in fixed)
assert statistics.median(float(r["predicted_per_second"]) for r in fixed) == 115.656
assert statistics.median(float(r["prompt_per_second"]) for r in fixed) == 1421.188
assert "offloaded 41/41" in log("offload") and "no LD_PRELOAD" in log("offload")
print("PASS offset translation, historical memory, peer, VMM and inference records")
