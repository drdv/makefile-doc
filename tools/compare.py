#!/usr/bin/env python3
"""Compare how the parser and GNU Make read lines.

For each line of stdin (a logical line), print the line, the masked line that the parser
searches, and the views of the parser and of GNU Make side by side (* marks a row where they
differ):

    echo 'x $(a lib(a.o) : b' | uv run python tools/compare.py
"""

import sys

from tools.views import KEYS, make_views, parser_views


def normalized(
    parser: dict[str, str], make: dict[str, str]
) -> tuple[dict[str, str], dict[str, str]]:
    r"""The views reduced to what is compared, as in test/test_spec.py.

    The key comment is compared only if one of the views has an anchor. make-trace prints a name
    after GNU Make removes the backslash of \# (with the comments), while the parser keeps the
    name as written: \# in the name of the parser is compared as #.
    """
    parser = {key: parser[key] for key in KEYS if key in parser}
    make = {key: make[key] for key in KEYS if key in make}
    if "anchor_name" in parser:
        parser["anchor_name"] = parser["anchor_name"].replace("\\#", "#")
    if parser.get("line_kind") == "special rule":
        parser["line_kind"] = "rule"
        make.pop("anchor_kind", None)
        make.pop("anchor_name", None)
    if "anchor_kind" not in parser and "anchor_kind" not in make:
        parser.pop("comment", None)
        make.pop("comment", None)
    return parser, make


def agree(parser: dict[str, str], make: dict[str, str]) -> bool:
    """Whether the views agree on what is compared (see normalized)."""
    parser, make = normalized(parser, make)
    return parser == make


def report(line: str, parser: dict[str, str], make: dict[str, str]) -> str:
    """The line, its masked line, and the views of the parser and GNU Make side by side.

    The values are in brackets, so that blanks are visible, - marks an absent key, * a key on
    which the views differ, and a tab is shown as \\t.
    """
    rejected = make.get("make") == "rejects"
    parser_cmp, make_cmp = normalized(parser, make)
    text = f"line         [{line}]\nmasked       [{parser.get('masked', '')}]\n\n"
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
