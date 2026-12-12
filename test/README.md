# Tests

`makefile-doc.awk` is checked in three ways:

- **integration tests** run the script on small Makefiles and compare its output with the expected
  one;
- **unit tests** call selected functions of the script in isolation;
- **lint** runs the integration and unit tests under `gawk --lint` and fails on unexpected warnings.

We want the script to support the main awk implementations. The integration and unit tests therefore
run on a chosen _platform_: an awk variant and the environment where it runs. It can be the `awk`
installed on the host machine, a version built from source, or the awk a Linux distribution ships,
run in a container (see [Platforms](#platforms)).

Everything is run by [pytest](https://docs.pytest.org) through [uv](https://docs.astral.sh/uv). The
root `Makefile` has the following shortcuts:

```sh
make test                      # run integration and unit tests with the system's awk
make test PLATFORM=host-mawk   # ... with another awk (`make platforms` lists them)
make lint                      # gawk --lint (and ruff on the Python code)
make check                     # lint, then test
```

## Integration tests

An integration test (a _case_) runs `makefile-doc.awk` on a Makefile and compares its output with
the expected one. We refer to such input Makefiles as _fixtures_ (`test/fixtures/Makefile.*`), and
each case is a file `test/integration/<name>.test` with the following format:

```
#: desc: what this case checks (the expected behavior)
#: issue: 123
-v COLOR=0 -v SUBST='...' test/fixtures/Makefile.subst
#: stderr
<expected stderr>
#: stdout
<expected stdout>
#: exit: 1
```

The `#:` lines at the top are metadata, the next line holds the awk arguments, in shell syntax, and
the rest is the expected output: stderr after `#: stderr`, stdout after `#: stdout`, and `#: exit:
N` when the exit status is not zero.

By convention, a fixture covers one small topic, its cases are named `<topic>.test` or
`<topic>-<variation>.test` after `Makefile.<topic>` (`<topic>-trace.test` for its trace), and colors
are off (`-v COLOR=0`) unless the case is about colors or output formats.

Integration tests are run with `uv run pytest test/test_integration.py --platform <name>` (the
default platform is `host-awk`). The expected output can be updated by passing `--update` to pytest
(instead of writing it by hand)[^update].

<details>
<summary>Details</summary>

- The metadata keys:
  - `desc` (required): what the case checks;
  - `issue: N`: links the case to an issue;
  - `bug: N`: marks a known bug (see [Known bugs](#known-bugs));
  - `env: NAME=value`: sets an environment variable for the run;
  - `stdin: PATH`: a file whose content is the stdin of awk (otherwise, stdin is empty);
  - `trace: state`: loads `tools/trace-state.awk` before the script, and the expected stdout is the
    state of the parser after each line of the fixture instead of the rendered documentation;
  - `trace: view`: loads `tools/trace-view.awk` instead, and the expected stdout is how the
    parser reads each line, in the format of `test/bin/make-trace` (see
    [The parser against GNU Make](#the-parser-against-gnu-make));
  - `layout: NAME`: loads the layout `misc/layouts/NAME_layout.awk` after the script;
  - `timeout: N`: the time limit of the run in seconds (30 by default): a case that checks that
    the script stays fast fails when awk takes longer;
  - `skip-windows: REASON`: skips the case on Windows, and pytest shows REASON as the reason.
- In `help.test`, the version of the script is written `@VERSION@`, so that a release does not
  change the expected output.
- `test_case` (in `test/test_integration.py`) is parametrized with the cases (one per `.test` file)
  and the platforms.
- The cases of `INPUT_FORMAT=RECORDS` read the files `test/fixtures/records.*` instead of Makefiles.
  `test_records_round_trip` checks, for each fixture and platform, that writing its records
  (`OUTPUT_FORMAT=RECORDS`) and reading them back (`INPUT_FORMAT=RECORDS`) displays the same
  documentation as reading the fixture itself.

</details>

## Unit tests

awk has no unit-test framework, and `makefile-doc.awk` is meant to be run, not imported: it
processes options, parses the Makefiles and prints their documentation. To test its functions one by
one, we load the script as a library, call its functions from a test file, and report the results
with a small harness that acts as the test framework. A unit test file runs as follows
(`test/test_unit.py`):

```sh
awk -v LIBRARY=1 -v STDERR=<file> \
    -f test/unit/harness.awk \
    -f makefile-doc.awk \
    -f test/unit/test_helpers.awk \
    /dev/null
```

`-v LIBRARY=1` is what turns `makefile-doc.awk` into a library: its `BEGIN` block only initializes
the global state (needed for the unit tests), without processing options, and the content of its
`END` block is skipped. Setting another option with it is undefined behavior: what happens depends
on the code that reads that option.

### Writing a unit test

A test file looks like this:

```awk
function test_string_replace() {
  check("string_replace: plain", string_replace("a", "X", "banana"), "bXnXnX")
  check_true("max: larger first", max(2, 1) == 2)
}

BEGIN {
  test_string_replace()
  done()
}
```

A test that changes the global state can call `init_globals()` to reset it.

`STDERR` sends the messages of the script to a file instead of `/dev/stderr`. A test reads them with
`stderr_text()`, typically to check them, e.g., `check("bad option", stderr_text(), "makefile-doc:
error: ...\n")`. A message left unread fails the test file, so that no error or warning goes
unnoticed.

<details>
<summary>Details</summary>

This relies on two properties of awk:

- All the files given with `-f` are combined into **one program**. They share their functions and
  global variables, and their `BEGIN` blocks run in the order of the files. After that the rules
  process the input, and finally the `END` blocks run.
- An `exit` in a `BEGIN` block **jumps to the `END` blocks**, skipping the remaining `BEGIN` code
  and all the rules.

The command above results in the following program:

```
# --- -v assignments: done before anything else runs ---
LIBRARY = 1
STDERR    = "/path/to/file"

# ===== 1. test/unit/harness.awk =====
...                                    # check(), check_true(), check_bug(), stderr_text()
function done() {
  ...
  exit (HARNESS_FAILED > 0 ? 1 : 0)
}
BEGIN {                                # BEGIN #1 (initialize harness state)
  HARNESS_N = 0
  ...
}

# ===== 2. makefile-doc.awk =====
...                                    # library functions, incl. init_globals()
BEGIN {                                # BEGIN #2
  init_globals()                       # initialize global state
  if (!LIBRARY) {
    if (opt_process() > 0) {           # skipped
      ABORT = 1
      exit 1
    }
    ...
    parser_init(RECIPEPREFIX, PARSER_STATE, PARSER_MEMORY)   # skipped
    ...
  }
}
...                                    # rules that parse a Makefile (never run)
END {
  ...
  if (!LIBRARY) {
    ...
    render_print()                     # skipped
  }
}

# ===== 3. test/unit/test_helpers.awk =====
...                                    # test functions, which call check()
BEGIN {                                # BEGIN #3
  test_max()
  test_text_length()
  ...
  done()                               # prints the number of checks, then exit
}

# --- input: /dev/null ---
```

The three `BEGIN` blocks run in order: the harness resets its counters, the script initializes its
global state, and the test file calls the library functions and checks their results. A test file
has no `END` block: it ends its `BEGIN` block with `done()`, which prints the number of checks and
calls `exit`. awk then jumps to the `END` block of the script, which does nothing, so the rules that
parse a Makefile never run and awk exits with the status of `done()` (1 if a check failed).

Each test file runs in its own awk process, because an `exit` ends the whole program, not just one
test file. If all the test files were to run in one process, an `exit` from any of them would
silently skip the following tests.

The output of the harness is in [TAP](https://testanything.org) format, a plain-text format with one
line per check, ending with the number of checks:

```
ok 1 - string_replace: plain
not ok 2 - max: larger first
#   got:  "1"
#   want: "2"
1..2
```

As with integration tests, unit tests are parametrized with the test files and the platforms.
`test_unit` (in `test/test_unit.py`) runs a test file, reads its TAP output, and reports each check
as a pytest subtest.

</details>

## Known bugs

Registering a bug goes through three steps:

1. **Issue.** Every bug has a GitHub issue.
2. **Reproducer.** A test written by hand with the _correct_ expected result: a case with a `#: bug:
   N` line, or a `check_bug(name, got, want, N)` call next to the other checks of the same function.
   Reproducers run with the other tests and are expected to fail (pytest reports them as `xfailed`),
   so a reproducer can be merged before a fix exists.
3. **Fix.** Once the bug is fixed, its reproducer passes, and that makes the tests fail
   (`XPASS(strict)` for a case, `FIXED` for a check) until it is turned into a regular test: `#:
   bug: N` becomes `#: issue: N`, and `check_bug` becomes `check`.

Bugs of awk implementations that the script works around are not part of this process: each one has
a reproducer in `misc/`, referenced by the comment at the workaround (e.g.,
`misc/busybox_awk_bug_20251107.awk`).

## Lint

`gawk --lint` only warns about code that actually runs, and without input almost none of
`makefile-doc.awk` runs. `test/test_lint.py` therefore runs every integration case and unit test
file with `gawk --lint`, and checks warnings located in `makefile-doc.awk`.

Some warnings are harmless, e.g., an option that is not passed with `-v` is read without being set,
which gawk reports as `reference to uninitialized variable ...`. We declare such warnings as
expected in one of two ways:

- `ignore` in the `[tool.makefile-doc.lint]` section of `pyproject.toml`: regular expressions that
  match warnings on any line;
- a `# lint: ignore[TEXT]` comment: matches a warning containing `TEXT` at a specific line:

  ```awk
  last = substr(text, length(text), 1) # lint: ignore[substr: start index]
  ```

Any other warning fails the tests. If an exception no longer matches any warning (e.g., the code it
was written for has changed), the tests fail too, so that the exception is removed.

<details>
<summary>Details: global variables</summary>

In awk, a variable that is not a function parameter is global. A local variable is therefore
declared as an extra parameter (`function f(a, local)`), and a forgotten declaration silently
creates a global. Two tests in `test/test_lint.py` catch this, using the list of global variables
that `gawk -d` dumps:

- `test_global_names`: verifies that the global variables of `makefile-doc.awk` are named in
  `UPPER_CASE`;
- `test_unit_file_defines_no_globals`: verifies that a unit test file defines no global variables of
  its own.

</details>

## The parser against GNU Make

`test/bin/make-trace` is GNU Make 4.4.1, patched to print how it reads each line of a Makefile.
`tools/trace-view.awk` prints how the parser reads each line in the same format, and two tests
compare them: `test/test_make_spec.py` on the example lines of `test/parser.spec`, and
`test/test_make_fixtures.py` on the fixtures.

Building `make-trace` is a manual step; without it, the tests are skipped (they do not run in CI):

```sh
make -C test/containers make-trace
uv run pytest test/test_make_spec.py test/test_make_fixtures.py
```

<details>
<summary>Details</summary>

- The patch is `test/containers/make-4.4.1-trace.patch`. For each logical line, the trace has its
  number, its kind, its anchor and comment, and the state before it (whether a rule is open, and
  the recipe prefix), in the format of `test/parser.spec`.
- `test/test_make_spec.py`: `test/parser.spec` lists example lines with what the parser predicts for
  each (see the unit tests of `test/unit/test_parser.awk`), and the test checks these predictions
  against GNU Make, each line read as a Makefile of one line. A block with `make: differs` or `make:
  rejects` records a known difference.
- `test/test_make_fixtures.py`: each fixture is read by both, and the lines on which they differ
  should be exactly the ones listed, with their reason, in `test/make_fixtures.differences` (a new
  difference fails, with a report of its lines, and so does a listed one that no longer differs).
  The lines that GNU Make does not read as Makefile lines (`define body`, `ignored`) are not
  compared.
- The trace goes to file descriptor 3 when it is open, so that what the Makefile prints to stdout
  (e.g., with `$(info)`) is not mixed with it:

  ```sh
  echo 'V := a b # c' | test/bin/make-trace -qrR -f -  # how GNU Make reads one line
  diff <(test/bin/make-trace -s -qrR -f Makefile SHELL=false 3>&1 >/dev/null 2>/dev/null) \
       <(awk -f tools/trace-view.awk -f makefile-doc.awk Makefile)  # all the lines of a Makefile
  ```

</details>

## Platforms

A _platform_ is an environment (the host machine or a container) together with an awk variant and
its flags (e.g., `gawk --posix`). The platforms are defined as tables of `test/containers.toml`. For
example:

```toml
[host-gawk-posix]
host = true
awk = "gawk --posix"

[host-mawk2020]
host = true
build = "test/containers/mawk.Containerfile"
args = { VERSION = "t20200120", SHA256 = "..." }
awk = "test/bin/mawk2020"

[debian12]
image = "debian:12"
awk = "mawk"
```

- `host-gawk-posix` runs the tests with `gawk --posix` on the host machine (`gawk` is assumed to be
  installed).
- `host-mawk2020` runs the tests with `mawk 1.3.4-20200120` on the host machine, from
  `test/bin/mawk2020`, a binary built in a container from the Containerfile (`build`) with the build
  arguments (`args`).
- `debian12` runs the tests with the `mawk` of the `debian:12` image, as Debian packages it.

The tests select platforms with `--platform` (a name or a pattern, e.g., `host-*`). Building
binaries and running containers need a container engine: `podman` by default, or another one set
with `--engine` (`ENGINE=` with make), e.g., `--engine docker`. Building needs `build --output`:
podman 4 or later, or Docker with BuildKit (the default since Docker 23).

<details>
<summary>Details</summary>

- **Built binaries.** The last stage of the image holds only the binary, which the engine writes out
  (`build --output`) to `test/bin/`: no image is kept. It is statically linked, so it runs on any
  Linux. Before the tests run, a stamp file next to the binary (e.g., `test/bin/.mawk2020.build`)
  ensures that the binary exists and is up to date. The stamp holds the id of the build, which
  includes a hash of the Containerfile and `args`. If the binary is missing, or if the Containerfile
  or `args` have changed, the binary is built again.
- **Containers.** The tests themselves run on the host machine, and only awk runs in the container:
  the container is started once, and each awk call is an `exec` in it. If an image does not include
  the awk, the `install` key can provide a shell command that installs it. The command runs once, in
  an image built from `image`, which later runs reuse: it runs again only when `image` or `install`
  changes.
- **Other keys.** A table can inherit the keys of another table with `extends`, and any key it sets
  itself overrides the inherited one. `ci = true` also runs the platform in CI, and `explicit =
  true` runs it only when named explicitly (a pattern such as `'*'` does not select it). `crlf =
  true` is for an awk that writes `\r\n`, as native Windows awks do: the tests compare its output
  with `\n`. `ansi_args = true` is for an awk that gets its arguments in the ANSI code page rather
  than in UTF-8, as a native Windows gawk does: the cases with non-ASCII arguments are skipped.
- **Environment.** On every platform, awk runs with only `LC_ALL=C`, the `#: env:` variables of a
  case, and `PATH` (fixed in containers, inherited on the host machine).
- **Code.** `tools/platforms.py`: `Platform.run` prepares a platform and yields an `Awk`, which the
  `awk` pytest fixture gives to the tests.

</details>

## Architecture

`makefile-doc.awk` runs in three steps, which follow how awk runs a script: `BEGIN` initializes the
global variables and processes the options, the parsing reads the Makefiles one line at a time, and
`END` renders the documentation.

```mermaid
---
config:
  layout: dagre
  flowchart:
    curve: basis
    subGraphTitleMargin:
      top: 20
      bottom: 20
---
flowchart TD
    options["Options (-v)"] --> begin["BEGIN"]
    begin --> settings[("Options and settings")]

    subgraph input ["Input (INPUT_FORMAT)"]
        makefiles["Makefiles (stdin)"]
        records_in["Records (stdin)"]
    end

    makefiles --> parsing["Parsing"]
    parsing --> interface[("Interface variables")]
    records_in --> interface
    begin -- "constants" --> parsing
    settings -.-> parsing

    subgraph end_ ["END"]
        content["Content"] --> display[("DISPLAY")]
        display --> layout["Layout (default, or LAYOUT)"]
        layout --> formats["Output formats"]
    end

    interface --> content
    interface -- "RECORDS" --> records_out["Records"]
    display -- "DISPLAY" --> display_stream["Display stream"]
    settings -- "HIDE_VARS, HIDE_DEPRECATED, SUBST" --> content
    settings -- "PADDING, OFFSET, DOC_COLUMN" --> layout
    layout_files["Layout files (-f, misc/layouts)"] -.-> layout
    settings -- "colors, OUTPUT_FORMAT" --> formats
    formats -- "ANSI" --> ansi["Terminal text"]
    formats -- "HTML" --> html["HTML fragment"]
    formats -- "LATEX" --> latex["LaTeX document"]
```

Parsing reads no option except `RECIPEPREFIX` (the recipe prefix at the start) and `BLANK_ENDS_DOC`.
A Makefile is therefore always parsed the same way, whatever the display options, and gives the same
interface variables. Rendering then runs in two stages: `render_prepare` decides what is displayed
(which anchors, under which names, with which docs and sections) and writes the `DISPLAY` records,
and a layout prints them in the output format: the default layout of the script, or a layout file
loaded after it that sets `LAYOUT` (see the section Layout of the script). The output always goes to
stdout.

[^update]: `--update` takes one platform only and never rewrites a known-bug case.
