"""Check every reported cutoff start with exact Python integer arithmetic."""

import argparse
from pathlib import Path

from benchmark import verify_cutoffs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bits", type=int, required=True)
    parser.add_argument("cutoffs", type=Path)
    args = parser.parse_args()
    if not 12 <= args.bits <= 72:
        parser.error("Use an exponent between 12 and 72")
    with args.cutoffs.open(encoding="ascii") as source:
        starts = [int(line, 16) for line in source if line.strip()]
    verify_cutoffs(starts, args.bits)
    print(f"Verified {len(set(starts)):,} distinct cutoff starts.")


if __name__ == "__main__":
    main()
