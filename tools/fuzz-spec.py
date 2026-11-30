#!/usr/bin/env python3
"""Compare how the parser and GNU Make read random lines.

The lines on which they differ are printed as tools/compare.py does, followed by a summary.
"""

import argparse
import random

from tools.compare import agree, report
from tools.views import make_views, parser_views


class LineGenerator:
    r"""Random lines: a line form with its slots filled, then 0 to 3 small edits.

    The forms (assignment, rule, target-specific assignment, static pattern rule, define and
    directive) cover each way that GNU Make reads a line. The edits move a line onto the
    boundaries between the forms, where the parser decides. A line is built as a list of pieces
    (words, operators and blanks), so that an edit acts on whole pieces. The tokens leave out
    the limits of test/parser.spec: references that expand to a : or an = (e.g., $(if a,b:c)),
    references that are not closed, and $ before an escape (e.g., $\#).
    """

    NAMES = ["a", "b", "t", "V", "a-b", "a.b", "a/b", "1"]
    KEYWORDS = ["define", "endef", "export", "override", "private", "include", "ifeq", "vpath"]
    VARIABLES = [*NAMES, *KEYWORDS, ".RECIPEPREFIX", "SHELL"]
    SPECIAL_TARGETS = [".PHONY", ".SUFFIXES", ".DEFAULT", ".PRECIOUS", ".INTERMEDIATE",
                       ".SECONDARY", ".SECONDEXPANSION", ".DELETE_ON_ERROR", ".IGNORE",
                       ".LOW_RESOLUTION_TIME", ".SILENT", ".EXPORT_ALL_VARIABLES",
                       ".NOTPARALLEL", ".ONESHELL", ".POSIX", ".NOTINTERMEDIATE",
                       ".WAIT"]  # fmt: skip
    TARGETS = [*NAMES, *KEYWORDS, *SPECIAL_TARGETS, "%.o", ".c.o", "lib(a.o)", "*.c", "a?",
               "[ab]"]  # fmt: skip
    OPERATORS = ["=", ":=", "::=", ":::=", "+=", "?=", "!="]
    SEPARATORS = [":", "::", "&:", "&::"]
    QUALIFIERS = ["export", "unexport", "override", "private"]
    DIRECTIVES = ["ifeq (a,b)", "ifneq (a,b)", "ifdef a", "ifndef a", "else", "else ifeq (a,b)",
                  "endif", "include f", "-include f", "sinclude f", "load f", "vpath",
                  "vpath %.c", "vpath %.c d", "export", "export a b", "unexport a",
                  "undefine a", "override undefine a", "endef"]  # fmt: skip
    REFERENCES = ["$(a)", "${a}", "$(a $(b:c))", "$(a #)", "$(a :)", "$(a =)", "$(subst :,_,a)",
                  "$$", "$a", "$#", "$:", "$;"]  # fmt: skip
    VALUES = ["x", "a:b", "a=b", "a;b", "a|b", "(", ")", ","]
    COMMENTS = ["#", "# c", "## d", "##! d", "##% d", "##@ s", "###"]
    SPECIALS = "#:;= "

    def __init__(self, max_parts: int) -> None:
        self.max_parts = max_parts

    def line(self) -> str:
        """A line that is not a comment and does not end with a continuation."""
        forms = [self.assignment, self.rule, self.target_specific, self.static_pattern,
                 self.define, self.directive]  # fmt: skip
        while True:
            pieces = random.choices(forms, weights=[3, 3, 2, 1, 2, 1])[0]()
            for _ in range(random.choice([0, 0, 1, 1, 2, 3])):
                self.edit(pieces)
            line = "".join(pieces).lstrip(" \t")
            if line and not line.startswith("#") and (len(line) - len(line.rstrip("\\"))) % 2 == 0:
                return line

    # the forms

    def assignment(self) -> list[str]:
        return [*self.qualifiers(), self.word(self.VARIABLES), self.blank(),
                random.choice(self.OPERATORS), self.blank(), *self.words(self.VALUES),
                *self.comment()]  # fmt: skip

    def rule(self) -> list[str]:
        pieces = [*self.words(self.TARGETS), self.blank(), random.choice(self.SEPARATORS),
                  self.blank(), *self.words(self.TARGETS, 0)]  # fmt: skip
        if random.random() < 0.2:
            pieces += [self.blank(), "|", self.blank(), *self.words(self.TARGETS)]
        if random.random() < 0.2:
            pieces += [self.blank(), ";", self.blank(), *self.words(self.VALUES, 0)]
        return pieces + self.comment()

    def target_specific(self) -> list[str]:
        return [*self.words(self.TARGETS), self.blank(), random.choice(self.SEPARATORS),
                self.blank(), *self.assignment()]  # fmt: skip

    def static_pattern(self) -> list[str]:
        return [*self.words(self.TARGETS), self.blank(), ":", self.blank(),
                self.word(["%.o", "%"]), self.blank(), ":", self.blank(),
                *self.words(["%.c", "a", "%"], 0), *self.comment()]  # fmt: skip

    def define(self) -> list[str]:
        pieces = [*self.qualifiers(), "define", self.blank(1), self.word(self.VARIABLES)]
        if random.random() < 0.6:
            pieces += [self.blank(), random.choice(self.OPERATORS)]
        return pieces + self.comment()

    def directive(self) -> list[str]:
        return [random.choice(self.DIRECTIVES), *self.comment()]

    # the slots

    def blank(self, least: int = 0) -> str:
        """Blanks: none (unless least is 1), or one or two spaces and tabs."""
        return random.choice(["", " ", " ", "\t", "  ", " \t"][least:])

    def escape(self) -> str:
        """A run of 1 to 5 backslashes, before a special character or alone."""
        return "\\" * random.randint(1, 5) + random.choice([*self.SPECIALS, ""])

    def word(self, tokens: list[str]) -> str:
        """A token, sometimes a reference instead, or with an escape run before or after it."""
        r = random.random()
        if r < 0.15:
            return random.choice(self.REFERENCES)
        if r < 0.25:
            return random.choice(tokens) + self.escape()
        if r < 0.3:
            return self.escape() + random.choice(tokens)
        return random.choice(tokens)

    def words(self, tokens: list[str], least: int = 1) -> list[str]:
        """least to max_parts words, separated by blanks."""
        pieces: list[str] = []
        for k in range(random.randint(least, self.max_parts)):
            pieces += [self.blank(1), self.word(tokens)] if k else [self.word(tokens)]
        return pieces

    def qualifiers(self) -> list[str]:
        """Usually none, or one to three qualifiers, each followed by blanks."""
        if random.random() < 0.6:
            return []
        qualifiers = random.choices(self.QUALIFIERS, k=random.randint(1, 3))
        return [piece for q in qualifiers for piece in (q, self.blank(1))]

    def comment(self) -> list[str]:
        return [] if random.random() < 0.7 else [self.blank(), random.choice(self.COMMENTS)]

    # the edits

    def edit(self, pieces: list[str]) -> None:
        """Delete, duplicate, replace or insert a piece, or add a backslash before a special."""
        k = random.randrange(len(pieces))
        anything = [*self.TARGETS, *self.OPERATORS, *self.SEPARATORS, *self.QUALIFIERS,
                    *self.REFERENCES, *self.VALUES, ";", "|", self.escape(),
                    self.blank(1)]  # fmt: skip
        match random.randrange(5):
            case 0 if len(pieces) > 1:
                del pieces[k]
            case 1:
                pieces.insert(k, pieces[k])
            case 2:
                pieces[k] = random.choice(anything)
            case 3:
                pieces.insert(k, random.choice(anything))
            case _:
                # not after a $: $\# is a limit
                piece = pieces[k]
                positions = [i for i, c in enumerate(piece)
                             if c in self.SPECIALS and piece[i - 1 : i] != "$"]  # fmt: skip
                if positions:
                    i = random.choice(positions)
                    pieces[k] = piece[:i] + "\\" + piece[i:]


def without_name(view: dict[str, str]) -> dict[str, str]:
    """view without its key anchor_name."""
    return {key: value for key, value in view.items() if key != "anchor_name"}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-n", type=int, default=1000, help="number of lines (default: 1000)")
    parser.add_argument("--parts", type=int, default=6, help="max words in a list (default: 6)")
    parser.add_argument("--seed", type=int, default=0, help="seed of the generator (default: 0)")
    args = parser.parse_args()

    random.seed(args.seed)
    generator = LineGenerator(args.parts)
    lines = sorted({generator.line() for _ in range(args.n)})
    counts = {"agree": 0, "differ": 0, "reference in the name": 0, "rejected by make": 0}
    for line, parser_view, make_view in zip(
        lines, parser_views(lines), make_views(lines), strict=True
    ):
        if make_view.get("make") == "rejects":
            counts["rejected by make"] += 1
        elif agree(line, parser_view, make_view):
            counts["agree"] += 1
        elif "$" in parser_view.get("anchor_name", "") and agree(
            line, without_name(parser_view), without_name(make_view)
        ):  # only the name differs: make expands its reference, the parser does not
            counts["reference in the name"] += 1
        else:
            counts["differ"] += 1
            print(report(line, parser_view, make_view))
    print(
        f"# {len(lines)} lines: " + ", ".join(f"{count} {what}" for what, count in counts.items())
    )


if __name__ == "__main__":
    main()
