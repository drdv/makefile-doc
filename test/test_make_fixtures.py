"""Each Makefile fixture, read line by line by the parser and by GNU Make.

The views of each logical line (tools/trace-view.awk and test/bin/make-trace) are compared as
tools/compare.py does (file_differences). The lines that differ should be exactly the ones
listed in test/make_fixtures.differences, with their reason. `make -C test/containers
make-trace` builds test/bin/make-trace; without it, the comparisons are skipped.
"""

from functools import cache
from pathlib import Path

import pytest

from tools.compare import file_differences, file_report
from tools.platforms import ROOT
from tools.views import MAKE_TRACE, parse_blocks

DIFFERENCES = ROOT / "test/make_fixtures.differences"
FIXTURES = sorted((ROOT / "test/fixtures").glob("Makefile.*"))


def parse_lines(value: str) -> set[int]:
    """The numbers of a `lines:` value: numbers and ranges a-b, separated by blanks."""
    numbers: set[int] = set()
    for item in value.split():
        first, _, last = item.partition("-")
        numbers.update(range(int(first), int(last or first) + 1))
    return numbers


@cache
def registered() -> dict[str, set[int]]:
    """The lines of test/make_fixtures.differences, by fixture."""
    lines: dict[str, set[int]] = {}
    for block in parse_blocks(DIFFERENCES.read_text()):
        lines.setdefault(block["fixture"], set()).update(parse_lines(block["lines"]))
    return lines


def test_make_fixtures_differences_format() -> None:
    for block in parse_blocks(DIFFERENCES.read_text()):
        assert block.keys() == {"fixture", "lines", "reason"}, f"keys of {block}"
        assert (ROOT / "test/fixtures" / block["fixture"]).is_file(), f"no {block['fixture']}"
        assert block["reason"], f"no reason in {block}"
        assert parse_lines(block["lines"]), f"no lines in {block}"


@pytest.mark.skipif(
    not MAKE_TRACE.exists(),
    reason=f"no {MAKE_TRACE.relative_to(ROOT)}: run make -C test/containers make-trace",
)
@pytest.mark.parametrize("makefile", FIXTURES, ids=[path.name for path in FIXTURES])
def test_make_fixtures(makefile: Path) -> None:
    differences, error = file_differences(makefile)
    listed = registered().get(makefile.name, set())
    new = [difference for difference in differences if difference[0] not in listed]
    assert not new, (
        f"{makefile.name}: {len(new)} lines differ from GNU Make, and are not in "
        f"{DIFFERENCES.relative_to(ROOT)}\n\n" + file_report(new, error)
    )
    gone = sorted(listed - {difference[0] for difference in differences})
    assert not gone, (
        f"{makefile.name}: lines {gone} are in {DIFFERENCES.relative_to(ROOT)}, but GNU Make "
        "reads them as the parser does now"
    )
