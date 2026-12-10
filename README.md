# makefile-doc

[![CI][ci-badge]][ci]

Generate `make help` from comments in your Makefile.

`makefile-doc.awk` is a single awk script with no dependencies other than `awk`. It reads your
Makefiles and prints the targets and variables you documented, with sections, colors, and optional
export to HTML and LaTeX.

```Makefile
help: ## Show this help
	@awk -f makefile-doc.awk $(MAKEFILE_LIST)

## Number of parallel jobs
JOBS := 4

##@
##@ --- Build ---
##@

## Compile the project
build:

## Run the tests
## (set `JOBS` to run them in parallel)
test: build

##@
##@ --- Release ---
##@

##! Publish the release (cannot be undone)
publish: test

##% Use `publish` instead
upload:
```

Running `make` prints:

<img src="misc/demo.svg" alt="The help of the example above, as displayed in a terminal"
width="600">

See [this blog post](https://drdv.github.io/blog/202511-makefile-doc) for another example.

The script started as a more elaborate version of [this
one-liner](https://gist.github.com/prwhite/8168133).

**Contents:** [Install](#install) ·
[Writing docs](#writing-docs) ·
[Options](#options) ·
[Substitutions](#substitutions) ·
[Export to HTML and LaTeX](#export-to-html-and-latex) ·
[Records](#records) ·
[Limitations](#limitations) ·
[Development](#development)

## Install

### Download on first use

Define the first target of your `Makefile` (or set `.DEFAULT_GOAL := help`) as:

```Makefile
help: VER := v2.9
help: URL := https://github.com/drdv/makefile-doc/releases/download/$(VER)/makefile-doc.awk
help: SCR := $(HOME)/.local/share/makefile-doc/makefile-doc-$(VER).awk
help: ## Show this help
	@test -f $(SCR) || { mkdir -p $(dir $(SCR)) && \
		curl -fsSL -o $(SCR).tmp $(URL) && mv $(SCR).tmp $(SCR); }
	@awk -f $(SCR) $(MAKEFILE_LIST)
```

The first `make help` downloads version `VER` of the script into `~/.local/share/makefile-doc`, and
later runs reuse it[^checksum]. To upgrade, change `VER`: the new version is downloaded next to the
old one.

### Manual installation

Download `makefile-doc.awk` from the [releases](https://github.com/drdv/makefile-doc/releases),
place it in a directory of your choice and make this the first target of your `Makefile`:

```Makefile
help: ## Show this help
	@awk -f /path/to/makefile-doc.awk $(MAKEFILE_LIST)
```

If your awk supports `AWKPATH` (e.g., gawk), you can use it to locate the script without its full
path.

### Compatibility

makefile-doc runs with GNU Make 3.81 or later (the version that ships with macOS): the `help` recipe
needs nothing newer. Its parser follows the syntax of GNU Make 4.4 (e.g., `:::=`, grouped targets
`&:`), so Makefiles that use newer features are documented too; the examples of
[test/parser.spec](test/parser.spec) are checked against GNU Make 4.4.1. It works with all the major
awks (gawk, mawk, the one true awk, busybox awk, wak and goawk), in versions spanning 30 years: from
mawk 1.3.3 (1996) and gawk 3.1.7 to the latest releases. The tested versions are listed as platforms
in [test/containers.toml](test/containers.toml). It runs on Linux, macOS and Windows (with the awk
of Git for Windows, e.g., in Git Bash, or a native gawk); all three are tested in CI.

## Writing docs

makefile-doc reads comments that start with one of four tags. A doc is attached to a target or a
variable, which we call an _anchor_. A section is displayed above the anchors that follow it.

| Tag   | Meaning                          | Default color |
|-------|----------------------------------|---------------|
| `##`  | doc of a target or a variable    | blue          |
| `##!` | doc of an anchor that needs care | red           |
| `##%` | doc of a deprecated anchor       | yellow        |
| `##@` | section title                    | green         |

```Makefile
## doc of a variable the user might want to set on the command line
MY_VARIABLE = 42

## doc above a target, line 1
## line 2
target1:

target2: ## inline doc
```

### Docs of targets and variables

A doc goes either **above** its anchor, on one or more lines, or **inline**, after it[^inline]. If
an anchor has both, the doc above is used.

Blank lines, comments, conditionals (`ifeq` ... `endif`) and [special
targets](https://www.gnu.org/software/make/manual/html_node/Special-Targets.html) such as `.PHONY:
target` can appear between a doc and its anchor. Most other lines discard the doc, e.g., `include`,
`$(info ...)` or a comment banner (a comment that starts with three or more `#`, such as `### Build
###`). A banner after an anchor (`build: ### Build ###`) is not an inline doc. Neither is a section
line after an anchor (`build: ##@ Build`), which is not a section either: it is ignored. The full
list is in the kinds of lines of [misc/docs/parser-model.tex](misc/docs/parser-model.tex).

All the doc lines above an anchor form its doc, even across blank lines and comments, so write a
heading as a plain comment (`#`) or a banner (`###`), not as a doc. With `-v BLANK_ENDS_DOC=1`, a
blank line drops the doc lines above it (but not a section).

The remaining details:

- In a multi-line doc, only the first line needs the `##!` or `##%` tag; the other lines can start
  with `##`.
- One blank after the tag is not part of the text: `## text` and `##text` are the same doc. More
  blanks are kept, e.g., to indent a line of a multi-line doc. The same holds for sections.
- Deprecated anchors (`##%`) can be hidden with `-v HIDE_DEPRECATED=1`.
- Docs and sections can be indented with spaces or tabs. In a rule, a line that starts with the
  recipe prefix (a tab by default) is a recipe line, not a doc.
- The edge cases of the syntax (a doc continued with a backslash, a `##` after an inline recipe, an
  empty recipe line) follow GNU Make; see [misc/docs/parser-model.tex](misc/docs/parser-model.tex).
- A multi-line variable (`define NAME` ... `endef`) is documented above its `define` line, or inline
  on it. Unlike on an assignment, an inline doc there does not add blanks to the value.
- A variable set with `override` is displayed with `(fixed)` after its name: `make VAR=value` cannot
  change it. With `+=` or `?=`, the command line can still change it, so it is not marked.

### Sections

- A section is one or more lines that start with `##@`; an empty `##@` line displays a blank line,
  e.g., to separate the section from the anchors around it. Every line of a multi-line section needs
  the tag. Section lines with no documented anchor between them form one section.
- A section is displayed above the first displayed target and above the first displayed variable
  after it, before the next section, so a section with both appears in both lists. Hidden anchors
  (variables with `HIDE_VARS=1`, deprecated anchors with `HIDE_DEPRECATED=1`) are skipped, and a
  section with no displayed anchor is not displayed: `HIDE_VARS=1` hides a section that has only
  variables.
- An anchor documented more than once is displayed at its last doc, under the section above it
  there.

### Special kinds of targets

- Several targets in one rule (`t1 t2: deps`) are displayed as one anchor, `t1 t2`.
- Pattern rules (`%.o: %.c`) and suffix rules (`.c.o:`) are displayed like other rules, as `%.o`
  and `.c.o`.
- [Double-colon](https://www.gnu.org/software/make/manual/html_node/Double_002dColon.html) targets
  are displayed as `target-name~index`, and each rule can have its own doc. The index counts all the
  rules of the target, documented or not: only the documented ones are displayed, so the indices can
  have gaps.
- [Grouped](https://www.gnu.org/software/make/manual/html_node/Multiple-Targets.html) targets are
  displayed with a `&` at the end, e.g., `t1 t2 t3&` (also in double-colon form).
- A target-specific assignment (`t: V := 1`) documents its target, `t`, like a rule. If `t` has
  double-colon rules, it documents the next rule of `t`, or its last rule if none follows. The colon
  of the assignment does not matter (`t:: V := 1` is the same). As for any redefinition, the later
  doc of an anchor wins, with a warning.
- Inside a `define` block, documented targets and variables are displayed too (e.g., in a template
  of rules instantiated with `$(eval $(call ...))`; see [Limitations](#limitations)).

See `test/fixtures/Makefile.*` for many more examples.

## Options

Options are passed to `awk` with `-v OPTION=value`:

```Makefile
help: ## Show this help
	@awk -v HIDE_DEPRECATED=1 -v PADDING=. -f makefile-doc.awk $(MAKEFILE_LIST)
```

| Option            | Values (default)                                | Meaning                                  |
|-------------------|-------------------------------------------------|------------------------------------------|
| `HIDE_VARS`       | (`0`), `1`                                      | hide documented variables                |
| `HIDE_DEPRECATED` | (`0`), `1`                                      | hide deprecated anchors                  |
| `PADDING`         | one character (space)                           | fills the gap between anchors and docs   |
| `OFFSET`          | `0`, `1`, `2`, (`3`), ...                       | spaces between the longest name and docs |
| `WARN`            | `0`, (`1`)                                      | print warnings on stderr                 |
| `COLOR`           | `0`, (`1`)                                      | `0` turns off all colors                 |
| `INPUT_FORMAT`    | (`MAKEFILE`), `RECORDS`                         | format of the input                      |
| `OUTPUT_FORMAT`   | (`ANSI`), `HTML`, `LATEX`, `DISPLAY`, `RECORDS` | format of the output                     |
| `PALETTE`         | see [export](#export-to-html-and-latex)         | colors of the HTML and LaTeX output      |
| `SUB`, `DSUB`     | see [Substitutions](#substitutions)             | substitutions in names and docs          |
| `BLANK_ENDS_DOC`  | (`0`), `1`                                      | a blank line drops the doc above it      |
| `RECIPEPREFIX`    | one character (tab)                             | the recipe prefix at the start           |

Warnings, e.g., about redefined docs, are printed on stderr in the GNU format
`makefile-doc:FILE:LINE: warning: MESSAGE` (`WARN=0` turns them off).

`COLOR` defaults to `0` when the environment variable `NO_COLOR` is set to a non-empty value (see
[no-color.org](https://no-color.org)). An invalid value is an error (`makefile-doc: error: MESSAGE`
on stderr): all the invalid options are reported, nothing else is printed and the exit status is 1.
An option given as an operand, without `-v` (e.g., `awk -f makefile-doc.awk HIDE_VARS=1 Makefile`),
is an error too: awk would set it only after the options are checked and used. As in GNU Make, only
the first character of `RECIPEPREFIX` is used.

`-v LIBRARY=1` turns the script into a library of functions, e.g., for the unit tests: it only
initializes its global state, and processes neither the options nor its input, and prints nothing.
Setting another option with it is undefined behavior: what happens depends on the code that reads
that option.

The assignments to `.RECIPEPREFIX` in the Makefiles are followed, with a few exceptions (see the
Limits section of [misc/docs/parser-model.tex](misc/docs/parser-model.tex)): the prefix changes for
the lines after them. `RECIPEPREFIX` is the prefix at the start, so it is needed only when the
prefix is set where makefile-doc does not see it (on the command line of `make`, or in a file that
is not passed to the script). When it is set on the command line of `make`, GNU Make ignores the
assignments in the Makefiles that lack `override`, but makefile-doc still follows them.

Without a Makefile, the script reads one from stdin, e.g., `cat Makefile | awk -f makefile-doc.awk`
(in messages, stdin is named `-`). If stdin is empty, e.g., `awk -f makefile-doc.awk < /dev/null` or
Ctrl-D in a terminal, the script prints the options with their current values and exits with status
1.

### Colors

The colors are options too, e.g., `-v COLOR_SECTION=35` for magenta sections:

| Option             | Default       | Used for                            |
|--------------------|---------------|-------------------------------------|
| `COLOR_DEFAULT`    | `34` (blue)   | anchors whose docs start with `##`  |
| `COLOR_ATTENTION`  | `31` (red)    | anchors whose docs start with `##!` |
| `COLOR_DEPRECATED` | `33` (yellow) | anchors whose docs start with `##%` |
| `COLOR_SECTION`    | `32` (green)  | sections                            |
| `COLOR_BACKTICKS`  | `33`          | text in backticks in docs           |

A color is the parameter of an [ANSI escape
code](https://en.wikipedia.org/wiki/ANSI_escape_code#Select_Graphic_Rendition_parameters), e.g., the
`34` in `\033[34m` for blue. The supported parameters are `0`, `1`, `3`, `4`, `9`, `30`-`37`,
`40`-`47`, `90`-`97` and `100`-`107`.

Colors are written even when the output is not a terminal, e.g., in a pipe or a CI log, because awk
cannot tell[^tty]. In that case, run `NO_COLOR=1 make help`.

## Substitutions

makefile-doc does not expand Make variables: a target written `$(OPEN_NOTES):` is displayed as
`$(OPEN_NOTES)`, and a doc that mentions `$(DEPS)` shows `$(DEPS)`. Substitutions, passed on the
command line, fill this gap: `SUB` changes how an anchor is displayed (a new name and a list of
values), and `DSUB` replaces text inside docs and section titles and, optionally, in the names of
anchors.

### `SUB`: rename an anchor and list its values

The format of `SUB` is `NAME:[[LABEL]:][VALUES]`: the anchor `NAME` is displayed as `LABEL` (or
unchanged without a label), and the space-separated `VALUES` are added to its doc. Several
substitutions are separated by `;`, and a name can appear only once. For example, running `make`
with

```Makefile
NOTES := my-budget trip-info misc
OPEN_NOTES := $(addprefix open-,$(NOTES))

help: VFLAG := -v SUB='$$(OPEN_NOTES):open-:$(NOTES)'
help: ## Show this help
	@awk $(VFLAG) -f makefile-doc.awk $(MAKEFILE_LIST)

## Notes:
$(OPEN_NOTES):
```

prints

```
------------------
Available targets:
------------------
help    Show this help
open-   Notes:
        my-budget
        trip-info
        misc
------------------
```

Variables can be substituted in the same way. `NAME` is the name of the anchor as it is displayed
without substitutions, e.g., `t~1` for the first rule of a double-colon target `t`, or `t1 t2&` for
grouped targets.

Only the first two colons are separators, so values can contain colons (e.g., URLs). With two or
more colons, the text between the first two is always the label:

| `SUB`       | Displayed name | Values |
|-------------|----------------|--------|
| `t:a b`     | `t`            | `a b`  |
| `t:new:a b` | `new`          | `a b`  |
| `t::/a:b`   | `t`            | `/a:b` |
| `t:/a:b`    | `/a`           | `b`    |

An empty label does not rename the anchor: use it to give a value with a colon (third row). A colon
in `NAME` is written `\\:` in the `-v` option, e.g., `-v SUB='$$(SRCS\\:.c=.o):objects:'` for the
target `$(SRCS:.c=.o):`.

### `SUB` parameters

A substitution can start with parameters that control how the values are displayed:
`<p1:v1,...>NAME:[[LABEL]:][VALUES]`.

| Parameter | Meaning                                                    | Default |
|-----------|------------------------------------------------------------|---------|
| `L`       | `0`: values start on the line of the doc, `1`: on the next | `1`     |
| `M`       | `0`: all values on one line, `1`: one value per line       | `1`     |
| `N`       | maximum number of values to display (`-1`: no limit)       | `-1`    |
| `S`       | separator added after each value but the last              | none    |
| `P`       | prefix added to each value                                 | none    |
| `I`       | initial string, e.g., `{`                                  | none    |
| `T`       | termination string, e.g., `}`                              | none    |

For example, `-v SUB='<L:0,M:0,I:{,T:},S:\\,>t:a b c'` displays `t doc {a, b, c}`. With `M:1`, the
values after the first are aligned under it (after `I`), also when they follow the doc (`L:0`).

- In a parameter, only the first colon is a separator: `S::` sets the separator to a colon and
  `P:x:y` the prefix to `x:y`.
- To put a comma in a parameter value, write `\\,` in the `-v` option, e.g., `-v SUB='<S:\\,>t:a
  b'`, also inside single quotes. awk turns `\\` into `\` in `-v` values, so the script receives
  `\,`.
- A parameter value cannot contain `>`, which ends the parameters.
- A parameter can be given only once.
- A `NAME` that starts with `<...>` would be read as parameters: put parameters before it, empty
  ones if needed, e.g., `<><t>:label:`.
- Blanks before the parameters are ignored, e.g., `-v SUB='a:x; <L:0>b:y'`.

See `test/integration/sub-*.test` for more examples.

### `DSUB`: replace text in docs and names

`DSUB` replaces text in the docs and section titles. Its format is `NAME:VALUE`; everything after
the first colon is the value, so it can contain colons. For example, with `-v
DSUB='$$(DEPS):$(DEPS)'`, the target

```Makefile
DEPS := x y
## Prerequisites: $(DEPS)
t: $(DEPS)
```

is documented as

```
t   Prerequisites: x y
```

Several substitutions are separated by `;` and applied in the order given, and a name can appear
only once. Blanks around `NAME` are ignored. Values cannot contain newlines. A `;` in a value (of
`SUB` too) is written `\\;` in the `-v` option, as for the comma. For a value that comes from Make,
e.g., `SETUP := cd build; cmake ..`, use `-v DSUB='$$(SETUP):$(subst ;,\\;,$(SETUP))'`. A colon in
`NAME` is written `\\:`, as for `SUB`.

A substitution can start with parameters, `<p1:v1,...>NAME:VALUE`, that say where the text is
replaced:

| Parameter | Meaning                                                           | Default |
|-----------|-------------------------------------------------------------------|---------|
| `A`       | `1`: also replace in the displayed names of targets and variables | `0`     |
| `D`       | `0`: do not replace in the docs and section titles                | `1`     |

As with `SUB`, a parameter can be given only once.

For example, with `-v DSUB='<A:1>$$(OUT_DIR):$(OUT_DIR)'`,

```Makefile
OUT_DIR := out
## Write the report (after $(OUT_DIR)/data)
$(OUT_DIR)/report:
```

is documented as

```
out/report   Write the report (after out/data)
```

and with `<A:1,D:0>` only the name is changed. As with `SUB`, a `NAME` that starts with `<...>`
needs parameters before it, empty ones if needed, e.g., `-v DSUB='<><b>:B'` replaces `<b>`.

`DSUB` changes only the docs, the section titles and, optionally, the names of anchors that `SUB`
has not renamed: it never changes `SUB` labels and values.

## Export to HTML and LaTeX

`-v OUTPUT_FORMAT=html` and `-v OUTPUT_FORMAT=latex` (the value is case-insensitive) print the
documentation as HTML or LaTeX. The HTML output is a fragment to paste into a page: a `<style>`
element followed by a `<div class="makefile-doc">`, and the names of all its classes start with
`makefile-doc`. The LaTeX output is a complete document, cropped to the text, to compile with
`pdflatex`, `xelatex`, `lualatex` or `tectonic`. `pdflatex` handles Latin text only; the other
engines handle any Unicode text that the monospace font has (Latin Modern Mono by default).

The ANSI colors are mapped to the
[Solarized](https://github.com/altercation/solarized?tab=readme-ov-file#the-values) palette of the
16 ANSI colors by default, and `PALETTE` changes this mapping. Its format is `KEY:HEX_COLOR[,...]`,
where `KEY` is an ANSI color parameter, `FG` or `BG`, and the hex color is written without `#`
(blanks around them are ignored). `FG` and `BG` set the foreground and the background; without them,
the uncolored text and the background follow the page in the HTML output, and are black on white in
the LaTeX output. Colors that are not listed keep their default. For example, to use the
[Dracula](https://github.com/dracula/dracula-theme?tab=readme-ov-file#color-palette) theme:

```Makefile
DRACULA := 30:21222c,31:ff5555,32:50fa7b,33:f1fa8c,34:bd93f9,35:ff79c6,36:8be9fd,37:f8f8f2
DRACULA := $(DRACULA),90:6272a4,91:ff6e6e,92:69ff94,93:ffffa5,94:d6acff,95:ff92df,96:a4ffff
DRACULA := $(DRACULA),97:ffffff,BG:000000,FG:AAAAAA

help: ## Show this help
	@awk \
		-v PALETTE=$(DRACULA) \
		-v OUTPUT_FORMAT=html \
		-f makefile-doc.awk $(MAKEFILE_LIST)
```

`PALETTE` has no effect on the output in the terminal. `NO_COLOR` turns off the colors of the
exports too, as it makes `COLOR` default to `0` (see [Options](#options)); `-v COLOR=1` keeps them.

## Records

`-v OUTPUT_FORMAT=records` prints the docs as parsed, as text, instead of displaying them, and `-v
INPUT_FORMAT=records` displays the docs from such text instead of reading Makefiles. Other programs
can read or change the docs in between:

```sh
awk -v OUTPUT_FORMAT=records -f makefile-doc.awk Makefile | ... |
  awk -v INPUT_FORMAT=records -f makefile-doc.awk
```

The text is made of blocks separated by a blank line, with one `KEY:VALUE` per line (the value is
the rest of the line after the first colon). The first block is a header, with the keys `format`
(`makefile-doc 1`) and `files` (the Makefiles). Each documented anchor follows, in file order, as a
block with the keys:

| Key          | Value                                                             |
|--------------|-------------------------------------------------------------------|
| `kind`       | `target` or `variable`                                            |
| `name`       | the name                                                          |
| `grouped`    | `1`, only for grouped targets                                     |
| `rule`       | `N`, only for the Nth rule of a double-colon target               |
| `assignment` | `1`, only for a target documented by a target-specific assignment |
| `tag`        | `##`, `##!` or `##%`                                              |
| `override`   | `1`, only for variables displayed with `(fixed)` (`0` if missing) |
| `doc`        | a line of the doc (one key per line, at least one)                |
| `section`    | a line of the section above it (one key per line, only if any)    |

With `OUTPUT_FORMAT=records`, the options of the display (`HIDE_VARS`, `HIDE_DEPRECATED`, `SUB`,
`DSUB`, `PADDING`, `OFFSET` and the colors) are ignored, and the warnings are printed as usual. With
`INPUT_FORMAT=records`, a key that is not known is ignored, and so is a block whose kind is not
`target` or `variable`. `grouped`, `rule` or `assignment` on a variable, and `override` on a
target, are errors. `files` and `doc` are required (`doc` can be empty), and the blanks around a
`name` are ignored. An invalid block is an error: nothing is printed, and the exit status is 1.

The records have LF line endings: CRLF line endings are an error, unless awk turns them into LF when
it reads, as gawk does on Windows. Remove the CRs first, e.g., with `tr -d '\r'`:

```sh
tr -d '\r' < records.txt | awk -v INPUT_FORMAT=records -f makefile-doc.awk
awk -v INPUT_FORMAT=records -f makefile-doc.awk <(tr -d '\r' < a.txt) <(tr -d '\r' < b.txt) # bash
```

A program that changes the records between the two runs should keep in mind:

- **The order of the blocks matters.** An anchor whose docs are redefined has several blocks: it is
  displayed at the place of its last block, with the docs of that block.
- **A section is in the block of the anchor below it.** Deleting or moving that block deletes or
  moves the section, and a section is added with `section` keys in the block it goes above.

### Display stream

`-v OUTPUT_FORMAT=display` prints the docs as they are displayed, in the same syntax, for programs
that lay them out themselves, e.g., with a template. The header has the keys `format`
(`makefile-doc-display 1`) and `files`, and each displayed anchor follows, in the order of the
display (the targets, then the variables), as a block with the keys:

| Key          | Value                                                                    |
|--------------|--------------------------------------------------------------------------|
| `kind`       | `target` or `variable`                                                   |
| `name`       | the name as displayed, e.g., `t~2`, a `SUB` label or `CC (fixed)`        |
| `tag`        | `default`, `attention` or `deprecated` (for `##`, `##!` and `##%`)       |
| `section_id` | the number of the section it falls under (`0` before the first section)  |
| `doc`        | a line of the doc with its `SUB` values (one key per line, at least one) |
| `section`    | a line of the section displayed above it (one key per line, only if any) |

`HIDE_VARS`, `HIDE_DEPRECATED`, `SUB`, `DSUB` and the placement of the sections are applied, and
the lines of a doc keep the blanks that align them, counted from the start of the column of docs.
For example, `-v SUB='<L:0,I:{,T:},S:\\,>t:a b c'` on `t` documented with `## Run the tests` gives:

```
doc:Run the tests {a,
doc:               b,
doc:               c}
```

A section has the same `section_id` in the list of targets and in the list of variables, and the
numbers follow the order of the Makefiles, so a program can show the targets and the variables of a
section together. The text has no escapes and keeps its backticks, and `PADDING`, `OFFSET` and the
colors are ignored. `INPUT_FORMAT=records` does not read this stream.

The stream can be rendered by your own program, e.g., `misc/render/tree.awk` shows the anchors as a
tree in plain awk:

    awk -v OUTPUT_FORMAT=display -f makefile-doc.awk Makefile | awk -f misc/render/tree.awk

and `misc/render/render.py` does the same using Jinja2 templates (`misc/render/*.j2`).
`misc/render/json.jq` converts the stream to JSON.

## Limitations

makefile-doc reads the Makefiles line by line, following the syntax of GNU Make (see
[misc/docs/parser-model.tex](misc/docs/parser-model.tex)), but it does not evaluate them:

- **Conditionals are not evaluated.** The lines of all the branches of an `ifeq` ... `endif` are
  read in order, so an anchor documented in several branches has its docs redefined (with a
  warning).
- **Included files are not followed.** An `include` line does not read the file: pass the files to
  the script (e.g., `$(MAKEFILE_LIST)`), which reads them one after another, while GNU Make reads an
  included file at its `include` line. So the anchors of an included file are displayed after those
  of the file that includes it, and a `.RECIPEPREFIX` set in a file applies to the files passed
  after it, wherever their `include` lines are.
- **References are not expanded.** Names are displayed as written, e.g., `$(OBJS):` as `$(OBJS)` and
  `$(PREFIX)_FLAGS := -O2` as `$(PREFIX)_FLAGS`, and an assignment to `.RECIPEPREFIX` whose value is
  not written on the line is not followed (see [Options](#options)). To display a name differently,
  use [`SUB`](#sub-rename-an-anchor-and-list-its-values) for one anchor, e.g., `-v
  SUB='$$(PREFIX)_FLAGS:MY_FLAGS:'`, or [`DSUB`](#dsub-replace-text-in-docs-and-names) with `A:1`
  for every name at once, e.g., `-v DSUB='<A:1>$$(PREFIX):MY'`.
- **The rules of a double-colon target are counted per target list, as written.** A rule of `a b::`
  or `$(T)::` is not counted for `a`, while GNU Make counts it. So a displayed index can be too low,
  and a target-specific assignment can document the wrong rule. See
  `test/fixtures/Makefile.targets-double-colon-limitations`.
- **The body of a `define` is read as ordinary lines.** GNU Make keeps it as the value of the
  variable, but makefile-doc displays the documented targets and variables inside it. This is what
  you want in a template of rules expanded with `$(eval $(call ...))`, whose targets exist when
  `make` runs. It is not what you want when the body is plain text that happens to contain a doc and
  e.g., an assignment:

  ```make
  define USAGE
  ## Number of parallel jobs
  JOBS = 4
  endef
  ```

  Here `JOBS` is displayed as a documented variable, although GNU Make never defines it (it is part
  of the value of `USAGE`). The same holds for a `.RECIPEPREFIX` assignment in the body of a
  `define`: makefile-doc changes the recipe prefix at that line, while GNU Make changes it only when
  the body is expanded with `$(eval)`.

Escaped characters in target names are displayed as written: `foo\ bar:` is shown as `foo\ bar`,
which is how the target is invoked (`make foo\ bar`), and `foo\#bar:` as `foo\#bar`.

The colon after a drive letter separates the targets, as in GNU Make on Linux and macOS:
`C:/out/x.o:` is displayed as `C`, while GNU Make built for Windows reads the target `C:/out/x.o`.

The docs are aligned by padding the names, one column per character. Wide characters (e.g.,
Japanese) take two columns on most terminals, so the doc of a name that contains them starts further
to the right.

## Development

The tests are run using pytest through [uv](https://docs.astral.sh/uv). `make help` lists the
targets, e.g., `make check` lints the code and runs all the tests with the system's awk.

See [test/README.md](test/README.md) for how the tests work, how to write new ones, and how known
bugs are reported and fixed, and [tools/README.md](tools/README.md) for how a release is made.

## License

[Apache-2.0](LICENSE)

[^checksum]: Each release also has the SHA-256 checksum of the script, `makefile-doc.awk.sha256`.
    Please compare it with the checksum of the downloaded file (`sha256sum`, or `shasum -a 256` on
    macOS).

[^tty]: Awk could tell only with `system("test -t 1")`, which runs a shell, and makefile-doc
    deliberately runs no commands.

[^inline]: Inline docs on variables need care, because in GNU Make ["trailing space characters are
    not stripped from variable
    values"](https://www.gnu.org/software/make/manual/html_node/Simple-Assignment.html): the spaces
    before the `##` become part of the value.

[ci-badge]: https://github.com/drdv/makefile-doc/actions/workflows/main.yml/badge.svg
[ci]: https://github.com/drdv/makefile-doc/actions/workflows/main.yml
