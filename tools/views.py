"""How the parser and GNU Make read lines.

The view of a line is a dict of `key: value` lines, as in test/parser.spec:
  - the view of the parser, from tools/observe.awk, also has masked, the masked line;
  - the view of GNU Make, from test/bin/make-trace (GNU Make patched to print how it reads a line;
    `make -C test/containers make-trace` builds it), is {"make": "rejects", "error": ...} if GNU
    Make stops with an error on the line or prints no view, and has error for an error about the
    lines after it.
"""

import re
import subprocess

from tools.platforms import ROOT

MAKE_TRACE = ROOT / "test/bin/make-trace"

# the keys that both views have
KEYS = ("line_kind", "anchor_kind", "anchor_name", "comment")

# errors about lines that should follow the line, which itself is valid, so they are not a
# rejection:
#   a b &: c       grouped targets must provide a recipe
#   define V       missing 'endef', unterminated 'define'
# These are the only such errors found so far (with tools/fuzz-spec.py).
CONTEXT_ERRORS = ("grouped targets must provide a recipe", "unterminated 'define'")


def parse_value(value: str) -> str:
    """The value of a `key: value` line: a value in brackets keeps its spaces."""
    value = value.lstrip(" \t")
    if value.startswith("[") and value.endswith("]"):
        return value[1:-1]
    return value


def parse_blocks(text: str) -> list[dict[str, str]]:
    """The blocks of `key: value` lines of text, separated by blank lines (# starts a comment)."""
    blocks: list[dict[str, str]] = []
    block: dict[str, str] = {}
    for line in text.splitlines():
        if not line.strip():
            if block:
                blocks.append(block)
            block = {}
        elif not line.startswith("#"):
            key, _, value = line.partition(":")
            block[key] = parse_value(value)
    if block:
        blocks.append(block)
    return blocks


def parser_views(lines: list[str]) -> list[dict[str, str]]:
    """The view of the parser of each line (one awk run for all the lines)."""
    proc = subprocess.run(
        ["awk", "-v", "LIBRARY=1", "-f", "makefile-doc.awk", "-f", "tools/observe.awk"],
        cwd=ROOT,
        input="".join(line + "\n" for line in lines),
        capture_output=True,
        text=True,
        check=True,
    )
    return parse_blocks(proc.stdout)


def make_views(lines: list[str]) -> list[dict[str, str]]:
    """The view of GNU Make of each line (one make run per line, as each line is a Makefile)."""
    return [make_view(line) for line in lines]


def make_view(line: str) -> dict[str, str]:
    """The view of GNU Make of line."""
    # -s and SHELL=false keep make from echoing and running any command: a recipe line that
    # starts with + runs even with -q, and != runs its value (a command-line variable wins over
    # the Makefile, so SHELL stays false)
    proc = subprocess.run(
        [str(MAKE_TRACE), "-s", "-qrR", "-f", "-", "SHELL=false"],
        input=line + "\n",
        capture_output=True,
        text=True,
        check=False,
    )
    error = re.search(r":1: \*\*\* (.*)", proc.stderr)
    if error and not any(context in error[1] for context in CONTEXT_ERRORS):
        return {"make": "rejects", "error": error[1]}
    blocks = parse_blocks(proc.stdout)
    assert len(blocks) <= 1, f"one line gave {len(blocks)} blocks"
    if not blocks:  # e.g., a line that expands to nothing, as $(a)
        return {"make": "rejects", "error": "no view printed"}

    view = blocks[0]
    if error:
        view["error"] = error[1]
    return view
