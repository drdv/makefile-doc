#!/usr/bin/env python3
"""Compare the observations of the parser with how GNU Make reads random lines.

The lines on which they differ are printed as blocks of test/parser.spec, with the view of GNU
Make in comments, followed by a summary.
"""

import argparse
import random
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "test"))

from make_trace import MAKE_TRACE, make_view, parse_blocks  # noqa: E402

# the parts of a line. There is no != (it would run its value as a shell command).
PARTS = [
    *["a", "b", "t", "V", "%.o", ".PHONY", ".SUFFIXES"] * 3,
    *["=", ":=", "::=", ":::=", "+=", "?=", ":", "::", "&:", "&::", ";", "|"] * 2,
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


def parser_views(lines: list[str]) -> list[dict[str, str]]:
    """How the parser reads each line (one awk run)."""
    proc = subprocess.run(
        ["awk", "-v", "UNIT_TEST=1", "-f", "makefile-doc.awk", "-f", "tools/observe.awk"],
        cwd=ROOT,
        input="".join(line + "\n" for line in lines),
        capture_output=True,
        text=True,
        check=True,
    )
    return parse_blocks(proc.stdout)


def agree(view: dict[str, str], make: dict[str, str]) -> bool:
    r"""Whether the views agree, as in test/test_spec.py, on the comment only for an anchor.

    make-trace prints a name after GNU Make removes the backslash of \# (with the comments),
    while the parser keeps the name as written: \# in the name of the parser is compared as #.
    """
    view, make = dict(view), dict(make)
    if "anchor_name" in view:
        view["anchor_name"] = view["anchor_name"].replace("\\#", "#")
    if view["line_kind"] == "special rule":
        view["line_kind"] = "rule"
        make.pop("anchor_kind", None)
        make.pop("anchor_name", None)
    if "anchor_kind" not in view and "anchor_kind" not in make:
        view.pop("comment", None)
        make.pop("comment", None)
    return view == make


def main() -> None:
    if not MAKE_TRACE.exists():
        sys.exit("no test/bin/make-trace: run make -C test/containers make-trace")

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-n", type=int, default=1000, help="number of lines (default: 1000)")
    parser.add_argument("--parts", type=int, default=6, help="max parts per line (default: 6)")
    parser.add_argument("--seed", type=int, default=0, help="seed of the generator (default: 0)")
    args = parser.parse_args()

    random.seed(args.seed)
    lines = sorted({generate_line(args.parts) for _ in range(args.n)})
    views = parser_views(lines)
    with ThreadPoolExecutor() as pool:
        makes = list(pool.map(make_view, lines))

    counts = {"agree": 0, "differ": 0, "reference in the name": 0, "rejected by make": 0}
    for line, view, make in zip(lines, views, makes, strict=True):
        if make is None:
            counts["rejected by make"] += 1
        elif agree(view, make):
            counts["agree"] += 1
        elif "$" in view.get("anchor_name", ""):  # make expands it, the parser does not
            counts["reference in the name"] += 1
        else:
            counts["differ"] += 1
            print(f"line: [{line}]")
            print("".join(f"{key}: [{value}]\n" for key, value in view.items()), end="")
            print("".join(f"# make {key}: [{value}]\n" for key, value in make.items()))
    print(
        f"# {len(lines)} lines: " + ", ".join(f"{count} {what}" for what, count in counts.items())
    )


if __name__ == "__main__":
    main()
