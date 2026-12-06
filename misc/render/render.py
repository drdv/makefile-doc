#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["jinja2>=3.1", "wcwidth>=0.2"]
# ///
"""Render the DISPLAY output of makefile-doc with a Jinja2 template.

    awk -v OUTPUT_FORMAT=display -f makefile-doc.awk Makefile |
      uv run misc/render/render.py [-t TEMPLATE]

The default template is ansi.j2, next to this script.

The template receives:
  files      the files processed (the header key `files`)
  anchors    the blocks, in order, each a dict with kind, name, tag, section_id (an int), doc
             (a list of lines) and section (a list of lines, or None)
  width      the width of the widest name, in terminal columns
and the helpers:
  columns(text)                     the width of text, in terminal columns
  pad(text, width)                  text followed by blanks up to width columns
  ansi(param)                       the ANSI escape sequence of a color parameter, e.g., 34
  backticks(text, start, end)       text with each region in backticks between start and end,
                                    without the backticks
"""

import argparse
import re
import sys
from pathlib import Path
from typing import Any

import jinja2
from wcwidth import wcswidth

FORMAT = "makefile-doc-display 1"
BACKTICKS = re.compile(r"`([^`]+)`")


def parse(text: str) -> tuple[str, list[dict[str, Any]]]:
    """Return the files of the header and the blocks of a DISPLAY stream."""
    blocks = [block for block in text.split("\n\n") if block.strip()]
    if not blocks:
        sys.exit("render: empty input")

    header = dict(line.split(":", 1) for line in blocks[0].splitlines())
    if header.get("format") != FORMAT:
        sys.exit(f"render: the header should have format:{FORMAT}")

    anchors = []
    for block in blocks[1:]:
        anchor: dict[str, Any] = {"doc": [], "section": None}
        for line in block.splitlines():
            key, value = line.split(":", 1)
            if key in ("doc", "section"):
                if anchor[key] is None:
                    anchor[key] = []
                anchor[key].append(value)
            elif key == "section_id":
                anchor[key] = int(value)
            else:
                anchor[key] = value
        anchors.append(anchor)
    return header.get("files", ""), anchors


def width_of(text: str) -> int:
    """Return the number of terminal columns of text (its length if it is not printable)."""
    columns = wcswidth(text)
    return columns if columns >= 0 else len(text)


def pad(text: str, width: int) -> str:
    return text + " " * max(0, width - width_of(text))


def ansi(param: int) -> str:
    return f"\033[{param}m"


def backticks(text: str, start: str, end: str) -> str:
    return BACKTICKS.sub(lambda m: start + m[1] + end, text)


def main() -> None:
    parser = argparse.ArgumentParser(description="Render the DISPLAY output of makefile-doc.")
    parser.add_argument(
        "-t",
        "--template",
        type=Path,
        default=Path(__file__).parent / "tree.j2",
        help="the Jinja2 template (default: %(default)s)",
    )
    parser.add_argument("input", nargs="?", type=Path, help="the DISPLAY stream (default: stdin)")
    args = parser.parse_args()

    text = args.input.read_text() if args.input else sys.stdin.read()
    files, anchors = parse(text)

    env = jinja2.Environment(
        loader=jinja2.FileSystemLoader(args.template.parent),
        trim_blocks=True,
        lstrip_blocks=True,
        keep_trailing_newline=True,
        undefined=jinja2.StrictUndefined,
    )
    env.globals.update(columns=width_of, pad=pad, ansi=ansi, backticks=backticks)
    template = env.get_template(args.template.name)
    width = max((width_of(anchor["name"]) for anchor in anchors), default=0)
    sys.stdout.write(template.render(files=files, anchors=anchors, width=width))


if __name__ == "__main__":
    main()
