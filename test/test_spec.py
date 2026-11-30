"""The predictions of test/parser.spec, checked against how GNU Make reads each line.

test/bin/make-trace is GNU Make, patched to print how it reads a line in the format of the
spec. `make -C test/containers make-trace` builds it; without it, the tests are skipped.
"""

import pytest

from tools.make_trace import MAKE_TRACE, make_view, parse_blocks
from tools.platforms import ROOT

SPEC = ROOT / "test/parser.spec"

# the keys that make-trace prints
MAKE_TRACE_KEYS = ("line_kind", "anchor_kind", "anchor_name", "comment")

BLOCKS = parse_blocks(SPEC.read_text())


def expected_view(block: dict[str, str]) -> tuple[dict[str, str] | None, tuple[str, ...]]:
    """What GNU Make should print for block, and the keys to compare (None: it rejects the line).

    GNU Make has no special rules: for a special rule, it reads a rule whose targets are the
    special targets, so only line_kind (as rule) and comment are compared (see test/parser.spec).
    """
    if block.get("make") == "rejects":
        return None, ()

    if block["line_kind"] == "special rule":
        expected = {"line_kind": "rule"}
        if "comment" in block:
            expected["comment"] = block["comment"]

        return expected, ("line_kind", "comment")

    expected = {key: block[key] for key in MAKE_TRACE_KEYS if key in block}
    return expected, MAKE_TRACE_KEYS


@pytest.mark.skipif(
    not MAKE_TRACE.exists(),
    reason=f"no {MAKE_TRACE.relative_to(ROOT)}: run make -C test/containers make-trace",
)
@pytest.mark.parametrize("block", BLOCKS, ids=[block["id"] for block in BLOCKS])
def test_spec(block: dict[str, str]) -> None:
    expected, keys = expected_view(block)
    view = make_view(block["line"])
    if expected is None:
        assert view is None, "GNU Make reads the line"
    else:
        assert view is not None, "GNU Make rejects the line"
        actual = {key: view[key] for key in keys if key in view}
        if block.get("make") == "differs":
            assert actual != expected, "GNU Make reads the line as predicted"
        else:
            assert actual == expected
