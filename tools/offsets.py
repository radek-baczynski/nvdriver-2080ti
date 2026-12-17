"""Translate confirmed memscan3 hits through a matching unfiltered, linear VRAM map."""
import argparse
from pathlib import Path
import sys

def translate(log, segments, capacity):
    spans = []
    for line in segments.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        va, fb, size = (int(x, 16) for x in line.split()[-3:])
        if min(va, fb) < 0 or size <= 0 or fb + size > capacity:
            raise ValueError("Invalid segment or wrong physical size")
        spans.append((va, fb, size))
    if not spans or sum(l.startswith("SCAN ") for l in log.splitlines()) != 1:
        raise ValueError("Supply one scan and its matching segment map")
    offsets = set()
    hits = 0
    for line in log.splitlines():
        if not line.startswith("HIT "):
            continue
        fields = dict(pair.split("=", 1) for pair in line.split()[1:])
        va = int(fields["va"], 16)
        got = int(fields["got"], 16)
        if got == int(fields["want"], 16) or [int(x, 16) for x in fields["again"].split(",")] != [got, got]:
            raise ValueError("Inconsistent hit. Investigate before fitting")
        matches = {fb + va - start for start, fb, size in spans if start <= va and va + 4 <= start + size}
        if len(matches) != 1:
            raise ValueError("Unmapped or ambiguous hit. Check the allocation lifetime")
        offsets.update(matches)
        hits += 1
    end = [l for l in log.splitlines() if l.startswith("END ")]
    if not hits or len(end) != 1 or int(dict(t.split("=") for t in end[0].split()[1:])["bad_words"]) != hits:
        raise ValueError("Missing or truncated hit list, or no errors to map")
    return hits, sorted(offsets)

if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("scan", type=Path)
    cli.add_argument("segments", type=Path)
    cli.add_argument("--physical-mib", type=int, required=True)
    args = cli.parse_args()
    count, offsets = translate(args.scan.read_text(), args.segments.read_text(), args.physical_mib << 20)
    print(f"{count} hits, {len(offsets)} unique device offsets", file=sys.stderr)
    for offset in offsets:
        print(f"{offset:x}")
