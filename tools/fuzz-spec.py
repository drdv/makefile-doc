#!/usr/bin/env python3
"""Compare how the parser and GNU Make read random lines.

The lines on which they differ are printed as tools/compare.py does, followed by a summary.
"""

import argparse
import random

from tools.compare import agree, report
from tools.views import make_views, parser_views

# the parts of a line
PARTS = [
    *["a", "b", "t", "V", "%.o", ".PHONY", ".SUFFIXES"] * 3,
    *["=", ":=", "::=", ":::=", "+=", "?=", "!=", ":", "::", "&:", "&::", ";", "|"] * 2,
    *["$(a)", "${a}", "$(a #)", "$(a :)", "$(subst :,_,a)", "$$", "$a", "$#", "$:", "$;"],
    *["\\#", "\\:", "\\;", "\\\\", "\\=", "\\"],
    *["#", "# c", "##", "## d", "##@", "###"],
    *["(", ")", "{", "}", ","],
]
KEYWORDS = ["export", "override", "private", "unexport", "undefine", "define", "ifeq (a,b)",
            "ifdef a", "else", "endif", "include", "-include", "vpath", "endef"]  # fmt: skip


def generate_line(max_parts: int) -> str:
    """A line that is not a comment and does not end with a continuation."""
    while True:
        line = random.choice(KEYWORDS) + " " if random.random() < 0.3 else ""
        for _ in range(random.randint(1, max_parts)):
            line += random.choice(PARTS) + random.choice(["", " ", "\t"])
        line = line.lstrip(" \t")
        if line and not line.startswith("#") and (len(line) - len(line.rstrip("\\"))) % 2 == 0:
            return line


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-n", type=int, default=1000, help="number of lines (default: 1000)")
    parser.add_argument("--parts", type=int, default=6, help="max parts per line (default: 6)")
    parser.add_argument("--seed", type=int, default=0, help="seed of the generator (default: 0)")
    args = parser.parse_args()

    random.seed(args.seed)
    lines = sorted({generate_line(args.parts) for _ in range(args.n)})
    counts = {"agree": 0, "differ": 0, "reference in the name": 0, "rejected by make": 0}
    for line, parser_view, make_view in zip(
        lines, parser_views(lines), make_views(lines), strict=True
    ):
        if make_view.get("make") == "rejects":
            counts["rejected by make"] += 1
        elif agree(parser_view, make_view):
            counts["agree"] += 1
        elif "$" in parser_view.get("anchor_name", ""):  # make expands it, the parser does not
            counts["reference in the name"] += 1
        else:
            counts["differ"] += 1
            print(report(line, parser_view, make_view))
    print(
        f"# {len(lines)} lines: " + ", ".join(f"{count} {what}" for what, count in counts.items())
    )


if __name__ == "__main__":
    main()
