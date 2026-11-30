#!/usr/bin/env python3
"""Compare how the parser and GNU Make read lines.

For each line of stdin (a logical line), print the line, the masked line that the parser
searches, and the views of the parser and of GNU Make side by side (* marks a row where they
differ):

    echo 'x $(a lib(a.o) : b' | uv run python tools/compare.py
"""

import re
import sys

from tools.views import KEYS, make_views, parser_views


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
    line: str, parser: dict[str, str], make: dict[str, str]
) -> tuple[dict[str, str], dict[str, str]]:
    """The views of line reduced to what is compared, as in test/test_spec.py.

    The key comment is compared only if one of the views has an anchor, and the names are
    compared with same_name.
    """
    parser = {key: parser[key] for key in KEYS if key in parser}
    make = {key: make[key] for key in KEYS if key in make}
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


def agree(line: str, parser: dict[str, str], make: dict[str, str]) -> bool:
    """Whether the views of line agree on what is compared (see normalized)."""
    parser, make = normalized(line, parser, make)
    return parser == make


def report(line: str, parser: dict[str, str], make: dict[str, str]) -> str:
    """The line, its masked line, and the views of the parser and GNU Make side by side.

    The values are in brackets, so that blanks are visible, - marks an absent key, * a key on
    which the views differ, and a tab is shown as \\t.
    """
    rejected = make.get("make") == "rejects"
    parser_cmp, make_cmp = normalized(line, parser, make)
    rows = [f"line         [{line}]", f"masked       [{parser.get('masked', '')}]"]
    ruler = "-" * max(len(row.replace("\t", "\\t")) for row in rows)
    text = "\n".join([ruler, *rows, ruler]) + "\n\n"
    text += f"{'':12} {'parser':24} make\n"
    for key in KEYS:
        values = [f"[{view[key]}]" if key in view else "-" for view in (parser, make)]
        mark = "*" if not rejected and parser_cmp.get(key) != make_cmp.get(key) else ""
        text += f"{key:12} {values[0]:24} {values[1]:24} {mark}".rstrip() + "\n"
    if rejected:
        text += f"make rejects the line: {make['error']}\n"
    elif "error" in make:
        text += f"make: {make['error']}\n"
    return text.replace("\t", "\\t")


def main() -> None:
    lines = sys.stdin.read().splitlines()
    views = zip(lines, parser_views(lines), make_views(lines), strict=True)
    print("\n".join(report(line, parser, make) for line, parser, make in views), end="")


if __name__ == "__main__":
    main()
