"""How the parser and GNU Make read lines.

The view of a line is a dict of `key: value` lines, as in test/parser.spec:
  - the view of the parser, from tools/trace-view.awk, also has masked, the masked line;
  - the view of GNU Make, from test/bin/make-trace (GNU Make patched to print how it reads a line;
    `make -C test/containers make-trace` builds it), is {"make": "rejects", "error": ...} if GNU
    Make stops with an error on the line or prints no view, and has error for an error about the
    lines after it.

Both tools read a whole Makefile and print a view per logical line, with its number (line) and
the state before it (rule_open, prefix): a single line is read as a Makefile of one line.
"""

import re
import subprocess
from pathlib import Path

from tools.platforms import ROOT

MAKE_TRACE = ROOT / "test/bin/make-trace"
# the patch of make-trace, and the copy of it that make-trace was built with
TRACE_PATCH = ROOT / "test/containers/make-4.4.1-trace.patch"
BUILT_PATCH = ROOT / "test/bin/.make-trace.patch"

# the keys that both views have
KEYS = ("line_kind", "anchor_kind", "anchor_name", "comment")

# the keys of the state before a line, compared only in the views of a whole file: for a single
# line, they are always 0 and a tab, and test/parser.spec does not have them
STATE_KEYS = ("rule_open", "prefix")

# the kinds of the lines that GNU Make does not read as Makefile lines, which the parser reads
# as ordinary lines (the lines of a define, and of a false branch of a conditional)
SKIPPED_KINDS = ("define body", "ignored")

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


def parser_file_views(makefile: str, text: str = "") -> list[dict[str, str]]:
    """The view of the parser of each logical line of makefile (- for text, read on stdin)."""
    proc = subprocess.run(
        [
            "awk",
            "-v",
            "TRACE_MASKED=1",
            "-f",
            "tools/trace-view.awk",
            "-f",
            "makefile-doc.awk",
            makefile,
        ],
        cwd=ROOT,
        input=text,
        capture_output=True,
        text=True,
        check=True,
    )
    return parse_blocks(proc.stdout)


def make_file_run(makefile: str, text: str = "") -> subprocess.CompletedProcess[str]:
    """Run make-trace on makefile (- for text, read on stdin): its stdout is the trace."""
    if not BUILT_PATCH.exists() or BUILT_PATCH.read_bytes() != TRACE_PATCH.read_bytes():
        raise RuntimeError("make-trace is stale: run make -C test/containers make-trace")
    # The trace goes to descriptor 3, and what the Makefile prints on stdout (e.g., with $(info))
    # to /dev/null. -s and SHELL=false keep make from echoing and running any command: a recipe
    # line that starts with + runs even with -q, and != runs its value (a command-line variable
    # wins over the Makefile, so SHELL stays false).
    return subprocess.run(
        [
            "sh",
            "-c",
            'exec "$0" -s -qrR -f "$1" SHELL=false 3>&1 >/dev/null',
            str(MAKE_TRACE),
            makefile,
        ],
        cwd=ROOT,
        input=text,
        capture_output=True,
        text=True,
        check=False,
    )


def make_file_views(makefile: Path) -> tuple[list[dict[str, str]], str | None]:
    """The view of GNU Make of each logical line of makefile, and its first error (or None)."""
    proc = make_file_run(str(makefile))
    error = re.search(r"\*\*\* (.*)", proc.stderr)
    return parse_blocks(proc.stdout), error[1] if error else None


def parser_views(lines: list[str]) -> list[dict[str, str]]:
    """The view of the parser of each line (one awk run per line, as each line is a Makefile)."""
    return [parser_file_views("-", line + "\n")[0] for line in lines]


def make_views(lines: list[str]) -> list[dict[str, str]]:
    """The view of GNU Make of each line (one make run per line, as each line is a Makefile)."""
    return [make_view(line) for line in lines]


def make_view(line: str) -> dict[str, str]:
    """The view of GNU Make of line."""
    proc = make_file_run("-", line + "\n")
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
