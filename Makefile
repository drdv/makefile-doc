MAKEFLAGS += --no-print-directory --warn-undefined-variables

TEST_DIR := test
MAKEFILE_DOC := makefile-doc.awk
COVER_DIR := coverage-reports

UV_RUN := uv run
PYTEST := $(UV_RUN) pytest
RUFF := $(UV_RUN) ruff

RELEASE_CMD := $(UV_RUN) python tools/release.py

## The new version for `bump`, e.g., `v1.10`
V :=

## Platform(s) of test/containers.toml whose awk to test:
## a name or a pattern (e.g., `host-*`; see `make platforms`)
PLATFORM := host-awk

## Container engine of the container platforms (default: podman)
ENGINE := podman

## Flags for pytest in `test` and `lint`, e.g.:
##   `--update` (rewrite the expected output of integration tests)
##   `-x` (stop at the first failure)
##   ... as well as all standard pytest flags
PYTEST_FLAGS :=

# The awk that runs `help`
AWK := awk

## {ansi, html, latex, display_records, anchor_records}
OUTPUT_FORMAT :=

## Colors of the HTML and LaTeX output, e.g., FG:F7F7F7,BG:000000
PALETTE :=

LAYOUT := misc/layouts/tree_layout.awk

.PHONY: help
## Show this help
help: VFLAGS := \
	-v PALETTE='$(PALETTE)' \
	-v OUTPUT_FORMAT=$(OUTPUT_FORMAT)
help:
	@$(AWK) $(VFLAGS) -f $(MAKEFILE_DOC) $(if $(LAYOUT),-f $(LAYOUT)) $(MAKEFILE_LIST)

##@
##@ Tests
##@

## Run the integration and unit tests for a given `PLATFORM`
## (e.g., `make test PLATFORM='host-*' PYTEST_FLAGS='-k backslash-anchor'`)
.PHONY: test
test:
	@$(PYTEST) \
		$(TEST_DIR)/test_integration.py \
		$(TEST_DIR)/test_unit.py \
		$(TEST_DIR)/test_make_spec.py \
		$(TEST_DIR)/test_make_fixtures.py \
		--platform '$(PLATFORM)' --engine $(ENGINE) $(PYTEST_FLAGS)

## Lint the awk code (`gawk --lint`) and the Python code
.PHONY: lint
lint:
	@$(PYTEST) $(TEST_DIR)/test_lint.py $(PYTEST_FLAGS)
	@$(RUFF) check $(TEST_DIR) tools
	@$(RUFF) format --check $(TEST_DIR) tools
	@$(UV_RUN) mypy $(TEST_DIR) tools

## Run `lint` and `test`
.PHONY: check
check: lint test

## List the platforms in test/containers.toml
.PHONY: platforms
platforms:
	@$(UV_RUN) python -m tools.platforms list

## Build the binaries and images of `PLATFORM`, without running the tests
.PHONY: build-platforms
build-platforms:
	@$(UV_RUN) python -m tools.platforms build --engine $(ENGINE) '$(PLATFORM)'

##@
##@ Development
##@

## Generate a coverage report (coverage-reports/all.html)
.PHONY: coverage
coverage: | $(COVER_DIR)
	@rm -f $(COVER_DIR)/all.out
	@$(MAKE) test PLATFORM=host-coverage
	@go tool cover -html=$(COVER_DIR)/all.out -o $(COVER_DIR)/all.html

$(COVER_DIR):
	@mkdir -p $@

## Create a draft of release-message.md (with commits since the last tag)
.PHONY: release-notes
release-notes:
	@$(RELEASE_CMD) notes

## Update the version in `makefile-doc.awk` and the `README.md`;
## also commits and tags (with message from release-message.md)
.PHONY: bump
bump:
	@$(RELEASE_CMD) bump "$(V)"

##@
##@ Clean
##@

## Remove caches, coverage reports, and the demo and benchmark files
.PHONY: clean
clean:
	@rm -rf $(COVER_DIR) $(OUT_DIR)/demo $(BENCH_DIR) .ruff_cache .mypy_cache
	@find $(TEST_DIR) tools -type d -name __pycache__ -prune -exec rm -rf {} +

## Remove the binaries of the host platforms
.PHONY: clean-bin
clean-bin:
	@rm -rf $(TEST_DIR)/bin

# --------------------------------------------------------------------------
# Internal stuff (demo)
# --------------------------------------------------------------------------
OUT_DIR := out
DEMO := misc/Makefile.demo
DEMO_FLAGS := -v PALETTE=BG:000000,FG:F7F7F7
DEMO_DIR := $(OUT_DIR)/demo
DEMO_DPI := 300

# out/demo/demo.{html,tex}, and out/demo/ENGINE/demo.{pdf,svg,png} for each LaTeX engine
DEMO_PDFS := $(DEMO_DIR)/tectonic/demo.pdf $(DEMO_DIR)/pdflatex/demo.pdf
DEMO_SVGS := $(DEMO_PDFS:.pdf=.svg)
DEMO_PNGS := $(DEMO_PDFS:.pdf=.png)

.PHONY: demo-all
demo-all: $(DEMO_DIR)/demo.html $(DEMO_SVGS) $(DEMO_PNGS)

$(DEMO_DIR)/demo.html: FORMAT := html
$(DEMO_DIR)/demo.tex: FORMAT := latex
$(DEMO_DIR)/demo.html $(DEMO_DIR)/demo.tex: $(DEMO) $(MAKEFILE_DOC)
	@mkdir -p $(@D)
	@$(AWK) $(DEMO_FLAGS) -v OUTPUT_FORMAT=$(FORMAT) \
		-f $(MAKEFILE_DOC) $(if $(LAYOUT),-f $(LAYOUT)) $(DEMO) > $@

$(DEMO_DIR)/tectonic/demo.pdf: $(DEMO_DIR)/demo.tex
	@mkdir -p $(@D)
	@tectonic --outdir $(@D) $<

$(DEMO_DIR)/pdflatex/demo.pdf: $(DEMO_DIR)/demo.tex
	@mkdir -p $(@D)
	@pdflatex -interaction=nonstopmode -halt-on-error -output-directory=$(@D) $< > /dev/null

$(DEMO_SVGS): %.svg: %.pdf
	@pdftocairo -svg $< $@

$(DEMO_PNGS): %.png: %.pdf
	@magick -density $(DEMO_DPI) $< -quality 90 $@

# --------------------------------------------------------------------------
# Compare the speed of makefile-doc.awk with its version at BENCH_REF
# --------------------------------------------------------------------------

# Copies of the fixtures in the input of `bench` and `bench-awks`
BENCH_COPIES := 20

# Fixtures left out of that input (`BENCH_SKIP=` keeps them all)
BENCH_SKIP := Makefile.long-lines

BENCH_DIR = $(OUT_DIR)/bench
BENCH_FIXTURES = $(filter-out $(addprefix $(TEST_DIR)/fixtures/,$(BENCH_SKIP)), \
                              $(wildcard $(TEST_DIR)/fixtures/Makefile.*))

.PHONY: bench-input
bench-input:
	@rm -rf $(BENCH_DIR) && mkdir -p $(BENCH_DIR)
	@for i in $$(seq $(BENCH_COPIES)); do cat $(BENCH_FIXTURES); done > $(BENCH_DIR)/input.mk

.PHONY: bench
bench: BENCH_AWK = $(AWK) -v COLOR=0 -v WARN=0
bench: BENCH_REFS = $(shell git tag --list 'v*' --sort=version:refname | tail -n 10)
bench: bench-input
	@$(foreach r,$(BENCH_REFS),git show $r:$(MAKEFILE_DOC) > $(BENCH_DIR)/$r.awk &&) true
	@hyperfine --warmup 2 $(foreach r,$(BENCH_REFS),\
		-n $r '$(BENCH_AWK) -f $(BENCH_DIR)/$r.awk $(BENCH_DIR)/input.mk') \
		-n 'working tree' '$(BENCH_AWK) -f $(MAKEFILE_DOC) $(BENCH_DIR)/input.mk'

.PHONY: bench-awks
bench-awks: BENCH_AWKS := awk gawk mawk mawk2024 mawk2020 goawk bawk nawk wak
bench-awks: bench-input
	@PATH=$(CURDIR)/$(TEST_DIR)/bin:$$PATH \
		hyperfine --warmup 2 $(foreach a,$(BENCH_AWKS),\
		-n $a '$a -v COLOR=0 -v WARN=0 -f $(MAKEFILE_DOC) $(BENCH_DIR)/input.mk')
