# Tools

## Releasing

`tools/release.py` manages the version and the releases; the Makefile calls it in `release-notes`
and `bump`.

The version is defined in `makefile-doc.awk` (e.g., `VERSION = "v1.9"`). The release pipeline:

1. `make release-notes` writes a draft of the notes to `release-message.md` (then edit it).
2. `make bump V=v1.10` sets the version in the script and the README, commits them, and creates an
   annotated tag with `release-message.md` as its message (the file is then deleted). Without
   `release-message.md`, it only sets the version, without committing or tagging.
3. Manually push the commit and the tag: `git push -u origin BRANCH TAG`.
4. CI (`.github/workflows/release.yml`) runs the tests, checks that the tag matches the version in
   both `makefile-doc.awk` and the README, and creates a draft release including `makefile-doc.awk`
   and its checksum as assets.
5. Review the draft release on GitHub and publish it.

## Tracing the parser

`tools/trace-state.awk` shows how the parser reads a Makefile: after each line, the state of the
parser (see `misc/docs/parser-model.tex`), and the anchor that the line documents, if any. It helps
to understand why a doc is attached to an anchor, or not, and to check a change of the parser. It
should be loaded before the script:

```sh
awk -f tools/trace-state.awk -f makefile-doc.awk Makefile
```

## Comparing the parser with GNU Make

`tools/views.py` gives how the parser (`tools/trace-view.awk`) and GNU Make (`test/bin/make-trace`)
read lines. `tools/compare.py` prints, for each line of stdin, the line, the masked line that the
parser searches, and both views side by side, with `*` on the rows where they differ:

```sh
echo 'x $(a lib(a.o) : b' | uv run python tools/compare.py
```

`tools/fuzz-spec.py` generates random lines, and prints those on which the views differ in the same
way:

```sh
uv run python tools/fuzz-spec.py -n 10000
```
