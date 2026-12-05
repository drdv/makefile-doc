"""The predictions of test/parser.spec, checked against how GNU Make reads each line.

test/bin/make-trace is GNU Make, patched to print how it reads a line in the format of the
spec. `make -C test/containers make-trace` builds it; without it, the tests are skipped.
"""

import pytest

from tools.compare import agree, report
from tools.platforms import ROOT
from tools.views import MAKE_TRACE, make_view, parse_blocks

SPEC = ROOT / "test/parser.spec"

BLOCKS = parse_blocks(SPEC.read_text())


@pytest.mark.skipif(
    not MAKE_TRACE.exists(),
    reason=f"no {MAKE_TRACE.relative_to(ROOT)}: run make -C test/containers make-trace",
)
@pytest.mark.parametrize("block", BLOCKS, ids=[block["id"] for block in BLOCKS])
def test_make_spec(block: dict[str, str]) -> None:
    make = make_view(block["line"])
    if block.get("make") == "rejects":
        assert make.get("make") == "rejects", "GNU Make reads the line"
    else:
        assert make.get("make") != "rejects", f"GNU Make rejects the line: {make['error']}"
        differs = block.get("make") == "differs"
        line = block["line"]
        assert agree(line, block, make) != differs, report(line, block, make)
