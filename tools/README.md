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

[The parser against GNU Make](../test/README.md#the-parser-against-gnu-make) in `test/README.md`
describes `test/bin/make-trace`, `tools/trace-view.awk` and the tests that compare them. Two tools
help to study a difference (both use `tools/views.py`):

- `tools/compare.py` prints how the parser and GNU Make read lines, side by side, with `*` on the
  rows where they differ. Without an argument, each line of stdin is read alone, with its masked
  line (what the parser searches); with Makefiles, each is read whole and only the lines that differ
  are printed:

  ```sh
  echo 'x $(a lib(a.o) : b' | uv run python tools/compare.py
  uv run python tools/compare.py Makefile
  ```

- `tools/fuzz-spec.py` generates random lines and prints those on which the two differ, followed
  by a summary (`--seed` makes a run reproducible):

  ```sh
  uv run python tools/fuzz-spec.py -n 10000 --seed 1
  ```
