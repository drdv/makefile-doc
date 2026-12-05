#!/usr/bin/env python3
"""Compare how the parser and GNU Make read lines.

Without MAKEFILE, each line of stdin is read alone, as a Makefile of one line (as in
test/test_make_spec.py), and printed with its masked line and the views of the parser and of
GNU Make side by side (* marks a row where they differ).

With MAKEFILE, each Makefile is read whole (as in test/test_make_fixtures.py), and only its lines
that differ are printed, with the state before them (rule_open, prefix); the lines that GNU Make
does not read as Makefile lines (define body, ignored) are not compared.

The exit status is 1 if a line differs, 0 otherwise. test/bin/make-trace is needed (`make -C
test/containers make-trace` builds it).
"""

import argparse
import re
import sys
from pathlib import Path

from tools.views import (
    KEYS,
    SKIPPED_KINDS,
    STATE_KEYS,
    make_file_views,
    make_views,
    parser_file_views,
    parser_views,
)


def same_name(line: str, name: str, make_name: str, kind: str) -> bool:
    r"""Whether name, as the parser writes it, is make_name, as GNU Make reads it.

    The parser keeps a name as written in the line. GNU Make reads its escapes: a run of
    backslashes just before a # (or a ;, in the name of a target) is halved, and an odd run
    makes the # or ; part of the name (an even run leaves it to start the comment or the
    recipe). For example:
        issue\#123:          the target issue#123
        \\\# &:              the target \#
        \; ::                the target ;
        define V\;           the variable V\; (a variable keeps \;)
        define \\## doc      the variable \ (the # after the run starts the comment)
    So name is read in the same way before the comparison. Other backslashes stay as they are.
    """
    special = "#;" if kind == "target" else "#"
    read = re.sub(rf"(\\+)([{special}])", lambda m: "\\" * (len(m[1]) // 2) + m[2], name)
    end = line.find(name) + len(name)
    if line[end : end + 1] == "#":  # a run at the end of the name, before the comment
        read = re.sub(r"(\\+)$", lambda m: "\\" * (len(m[1]) // 2), read)
    return read == make_name


def normalized(
    line: str, parser: dict[str, str], make: dict[str, str], keys: tuple[str, ...] = KEYS
) -> tuple[dict[str, str], dict[str, str]]:
    """The views of line reduced to what is compared (keys), as in test/test_make_spec.py.

    The key comment is compared only if one of the views has an anchor, and the names are
    compared with same_name.
    """
    parser = {key: parser[key] for key in keys if key in parser}
    make = {key: make[key] for key in keys if key in make}
    if "anchor_name" in parser and "anchor_name" in make:
        if same_name(line, parser["anchor_name"], make["anchor_name"], parser["anchor_kind"]):
            parser["anchor_name"] = make["anchor_name"]
    if parser.get("line_kind") == "special rule":
        parser["line_kind"] = "rule"
        make.pop("anchor_kind", None)
        make.pop("anchor_name", None)
    if "anchor_kind" not in parser and "anchor_kind" not in make:
        parser.pop("comment", None)
        make.pop("comment", None)
    return parser, make


def agree(
    line: str,
    parser: dict[str, str],
    make: dict[str, str],
    keys: tuple[str, ...] = KEYS,
) -> bool:
    """Whether the views of line agree on what is compared (see normalized)."""
    parser, make = normalized(line, parser, make, keys)
    return parser == make


def report(
    line: str,
    parser: dict[str, str],
    make: dict[str, str],
    keys: tuple[str, ...] = KEYS,
    title: str = "line",
) -> str:
    """The line, its masked line, and the views of the parser and GNU Make side by side.

    The values are in brackets, so that blanks are visible, - marks an absent key, * a key on
    which the views differ, and a tab is shown as \\t. title names the line (e.g., line 12).
    """
    rejected = make.get("make") == "rejects"
    parser_cmp, make_cmp = normalized(line, parser, make, keys)
    rows = [f"{title:12} [{line}]", f"{'masked':12} [{parser.get('masked', '')}]"]
    ruler = "-" * max(len(row.replace("\t", "\\t")) for row in rows)
    text = "\n".join([ruler, *rows, ruler]) + "\n\n"
    text += f"{'':12} {'parser':24} make\n"
    for key in keys:
        values = [f"[{view[key]}]" if key in view else "-" for view in (parser, make)]
        mark = "*" if not rejected and parser_cmp.get(key) != make_cmp.get(key) else ""
        text += f"{key:12} {values[0]:24} {values[1]:24} {mark}".rstrip() + "\n"
    if rejected:
        text += f"make rejects the line: {make['error']}\n"
    elif "error" in make:
        text += f"make: {make['error']}\n"
    return text.replace("\t", "\\t")


Difference = tuple[int, str, dict[str, str], dict[str, str]]


def file_differences(makefile: Path) -> tuple[list[Difference], str | None]:
    """The lines of makefile that the parser and GNU Make read differently, and the first error
    of GNU Make (or None).

    The views are paired by line, the number of the first physical line of a logical line, and
    compared on KEYS and STATE_KEYS. A line that GNU Make labels with a kind of SKIPPED_KINDS is
    not compared, and a line with no view of GNU Make (e.g., after an error that stops it)
    differs. Each difference is (number, text of the line, view of the parser, view of GNU Make);
    the text is the first physical line, used to compare the names (see same_name).
    """
    physical = makefile.read_text(errors="surrogateescape").splitlines()
    parser = {int(view["line"]): view for view in parser_file_views(str(makefile))}
    make_views_, error = make_file_views(makefile)
    make = {int(view["line"]): view for view in make_views_}
    differences = []
    for number in sorted(parser.keys() | make.keys()):
        parser_view, make_view = parser.get(number, {}), make.get(number, {})
        if make_view.get("line_kind") in SKIPPED_KINDS:
            continue
        text = physical[number - 1].removesuffix("\r") if number <= len(physical) else ""
        if not agree(text, parser_view, make_view, KEYS + STATE_KEYS):
            differences.append((number, text, parser_view, make_view))
    return differences, error


def file_report(differences: list[Difference], error: str | None = None) -> str:
    """The report of each difference of file_differences, with its line number, and the error of
    GNU Make, if any."""
    text = "\n".join(
        report(line, parser, make, KEYS + STATE_KEYS, f"line {number}")
        for number, line, parser, make in differences
    )
    return text + (f"\nmake: {error}\n" if error else "")


EXAMPLES = """examples:
  echo 'x $(a lib(a.o) : b' | uv run python tools/compare.py
  uv run python tools/compare.py test/fixtures/Makefile.vars
  uv run python tools/compare.py test/fixtures/Makefile.*
"""


def main() -> int:
    cli = argparse.ArgumentParser(
        description=__doc__,
        epilog=EXAMPLES,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    cli.add_argument(
        "makefiles",
        nargs="*",
        metavar="MAKEFILE",
        type=Path,
        help="a Makefile to read whole (without it, the lines of stdin are read one by one)",
    )
    args = cli.parse_args()

    if not args.makefiles:
        lines = sys.stdin.read().splitlines()
        views = list(zip(lines, parser_views(lines), make_views(lines), strict=True))
        print("\n".join(report(line, parser, make) for line, parser, make in views), end="")
        return int(not all(agree(line, parser, make) for line, parser, make in views))

    status = 0
    for makefile in args.makefiles:
        differences, error = file_differences(makefile)
        if differences:
            status = 1
            print(f"== {makefile}\n{file_report(differences, error)}")
        else:
            print(f"{makefile}: no difference")
    return status


if __name__ == "__main__":
    sys.exit(main())
