"""How GNU Make reads a line, from the patched GNU Make test/bin/make-trace.

make-trace prints how it reads each line in the format of test/parser.spec.
`make -C test/containers make-trace` builds it.
"""

import re
import subprocess
from pathlib import Path

MAKE_TRACE = Path(__file__).resolve().parent.parent / "test/bin/make-trace"

# errors about lines that should follow the line, which itself is valid, so make_view does not
# count them as a rejection:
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


def make_view(line: str) -> dict[str, str] | None:
    """How GNU Make reads line, or None if it rejects it (it stops with an error on the line)."""
    proc = subprocess.run(
        [str(MAKE_TRACE), "-qrR", "-f", "-"],
        input=line + "\n",
        capture_output=True,
        text=True,
        check=False,
    )
    error = re.search(r":1: \*\*\* (.*)", proc.stderr)
    if error and not any(context in error[1] for context in CONTEXT_ERRORS):
        return None
    blocks = parse_blocks(proc.stdout)
    assert len(blocks) <= 1, f"one line gave {len(blocks)} blocks"

    return blocks[0] if blocks else None
