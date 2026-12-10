#!/usr/bin/awk -f
# Generate docs for Makefile variables and targets
#
#    File: makefile-doc.awk
#  Author: Dimitar Dimitrov
# License: Apache-2.0
# Project: https://github.com/drdv/makefile-doc

### Commentary

#### Usage
#   awk [-v OPTION=value ...] -f makefile-doc.awk [Makefile ...]
# Without a Makefile, the script reads stdin. If stdin is empty, it prints the help. The
# README.md of the project has the details and examples.

#### Docs
#   * Targets and variables are called anchors.
#   * The docs of an anchor are comments above it or inline. Docs above win over inline
#     docs. They start with one of the tags:
#       ##   a default anchor (displayed in COLOR_DEFAULT)
#       ##!  an anchor that needs attention (displayed in COLOR_ATTENTION)
#       ##%  a deprecated anchor (displayed in COLOR_DEPRECATED)
#   * Lines that start with ##@ form a section (displayed in COLOR_SECTION). A section is
#     displayed above the first displayed target and above the first displayed variable after
#     it, before the next section; if there is none, it is not displayed. Hidden anchors
#     (HIDE_VARS, HIDE_DEPRECATED) are skipped.

#### Options
#   They are passed with -v OPTION=value and checked in opt_process. The help lists them:
#   run the script with an empty stdin. README.md describes them, with examples.

#### Code conventions
#   * The parameters of a function come in groups, in this order:
#       inputs    (no marker)
#       #update   the arrays that it updates
#       #fill     the arrays that it fills (their old content does not matter)
#       #locals   the local variables (awk declares them as extra parameters)
#     Each group starts on its own line, followed by its marker. A group that does not fit
#     on one line continues on the next lines, each followed by the same marker. The lines
#     after the first are aligned with the first parameter. The last group closes the
#     parenthesis, so its marker comes after the {: awk accepts no newline before the
#     parenthesis. For example:
#       function f(x, y,
#                  out, #fill
#                  k, n) { #locals
#
#     A signature with a single group is on one line:
#       function g(k, n) { #locals
#
#   * When the code does not make it plain (e.g., keys set in several places or by other
#     functions), a function comment describes the arrays that it updates under Update:, and
#     those that it fills under Fill:. The markers always name them. An entry written as
#     code has the form name[key] = VALUE, where VALUE is a placeholder. Other entries have
#     the form name[key]: description. The descriptions of a list are aligned, with their
#     continuation lines. The code entries are not.
#   * Globals are upper case (a global in lower case is a local that was not declared).
#   * Only POSIX awk, for all the major awks: no match() with an array, no arrays of arrays,
#     no gensub. Groups are read with RSTART and RLENGTH.
#   * `for (key in array)` has no order. An ordered array uses the keys 1, 2, ..., up to its
#     *_COUNT.

#### Structure of the code
#   Helpers                pure functions (no global variables)
#   Global initialization  init_globals: the global variables, grouped by who writes them
#   Options                the options: defaults, checks and derived settings
#   Output formats         everything that depends on OUTPUT_FORMAT
#   Parsing                the parser that reads the Makefiles, and its helpers
#   Rendering              what is displayed (the array DISPLAY), then its layout in ANSI,
#                          HTML or LATEX, or its blocks of KEY:VALUE lines (OUTPUT_FORMAT=DISPLAY)
#   Records                the interface as text (OUTPUT_FORMAT and INPUT_FORMAT=RECORDS)
#   Flow                   BEGIN and END
# A function is in the section that owns the variables it writes. Options and Output formats
# write the settings (opt_process, then fmt_init). Parsing, or Records with
# INPUT_FORMAT=RECORDS, writes the interface, which Rendering or Records reads (see
# init_globals). Rendering uses the section Output formats only through the functions fmt_*
# and the color codes. Parsing and Records do not use it.

#### Terminology
#   * A Makefile rule (without patterns) has the form
#       target-name [...] [&]:[:] [prerequisites] [;] [inline recipe]
#           [recipe]
#
#     where:
#       prerequisites := normal-prerequisites | order-only-prerequisites
#       inline recipe := [command] [; command ...]
#       recipe := [command]
#                 [...]
#
#     with normal-prerequisites and order-only-prerequisites being space separated lists
#     of target names.
#
#   * A target-specific variable assignment has the form
#       target-name [...] [&]:[:] variable assignment
#
#     It sets a single variable and has no recipe, so it is not a rule. It closes the open
#     rule, if any. A target can have any number of them, before or after its rule, but not
#     between the rule and its recipe:
#       t: CFLAGS := -O2
#       t: LDFLAGS := -s
#       t: dep
#           recipe
#
#   * A single-colon target has one recipe, so it has one doc: the last one. A double-colon
#     target has a recipe per rule, so each documented rule has its own doc, displayed as
#     t~1, t~2, ...

### Code

#### Helpers
# Pure functions: they use no global variables.

function max(x, y) {
  return (x >= y) ? x : y
}

function min(x, y) {
  return (x <= y) ? x : y
}

# Return string repeated n times ("" if n <= 0).
#
# A loop is used rather than gsub, whose replacement would need & and \ escaped.
function repeated_string(string, n,
                         s, k) { #locals
  s = ""
  for (k = 1; k <= n; k++) {
    s = s string
  }
  return s
}

# Return the number of characters of a UTF-8 text, one column each.
#
#   - A wide character (e.g., Japanese) takes two columns on most terminals, but counts as one.
#   - Some awks count bytes (mawk, busybox, gawk in the C locale, goawk). There, the
#     continuation bytes (\200 to \277) of the multi-byte characters are not counted.
#   - The bytes are compared one by one: goawk rejects a regex such as [\200-\277], because
#     its regexes match UTF-8 characters, not bytes.
function text_length(text,
                     n, i, count, c) { #locals
  n = length(text)
  if (length("\303\251") == 1) { # the two bytes of an e with an acute accent
    return n
  }
  count = 0
  for (i = 1; i <= n; i++) {
    c = substr(text, i, 1)
    if (c < "\200" || c >= "\300") {
      count++
    }
  }
  return count
}

# Return n spaces.
function spaces(n) {
  return repeated_string(" ", n)
}

# Return array[key], or "" if there is no such key.
#
# Unlike reading array[key], it does not create the key.
function array_get(array, key) {
  return (key in array) ? array[key] : ""
}

# Return the elements 1..n of array joined with delimiter (e.g., n and the array of split()).
function join(array, n, delimiter,
              string, k) { #locals
  string = ""
  for (k = 1; k <= n; k++) {
    if (k == 1) {
      string = array[k]
    } else {
      string = string delimiter array[k]
    }
  }
  return string
}

# Return text with every occurrence of string replaced with replacement, without using a regex.
#
# With gsub, string would be a regex, and & and \ are special in its replacement. Here string
# comes from the user (DSUB), and replacement contains & and \ (the HTML and LaTeX escapes).
function string_replace(string, replacement, text,
                        k, len, result) { #locals
  if (string == "") { # not `if (!string)`: a string that looks like 0 is false
    return text
  }
  # a loop and not a recursion: mawk has a small stack (about 200 nested calls)
  len = length(string)
  result = ""
  while ((k = index(text, string)) > 0) {
    result = result substr(text, 1, k - 1) replacement
    text = substr(text, k + len)
  }
  return result text
}

function strip_blanks(string) {
  sub(/^[ \t]*/, "", string)
  sub(/[ \t]*$/, "", string)
  return string
}

# Return text without the spaces and tabs at the end of each line.
#
# They come, e.g., from the padding and the offset of an empty doc. It uses no regex, because a
# regex such as /[ \t]+\n/ takes quadratic time on the long runs of spaces of the padding.
function strip_trailing_blanks(text,
                               n, lines, k, line, last) { #locals
  last = substr(text, length(text), 1) # lint: ignore[substr: start index] ("" for an empty text)
  if (!index(text, " \n") && !index(text, "\t\n") && last != " " && last != "\t") {
    return text # nothing to strip (the usual case)
  }
  n = split(text, lines, "\n")
  text = ""
  for (k = 1; k <= n; k++) {
    line = lines[k]
    while (line != "" && index(" \t", substr(line, length(line), 1))) {
      line = substr(line, 1, length(line) - 1)
    }
    text = text (k > 1 ? "\n" : "") line
  }
  return text
}

# Return 1 if string ends with an odd number of backslashes (a line continuation), 0 otherwise.
function has_odd_terminal_backslashes(string,
                                      n, k) { #locals
  n = 0
  for (k = length(string); k > 0 && substr(string, k, 1) == "\\"; k--) {
    n++
  }
  return n % 2
}

# Return the words of a space-separated list, joined with commas and a final "or" ("a, b or c").
function or_list(words,
                 n, list, k, text) { #locals
  n = split(words, list, " ")
  text = list[1]
  for (k = 2; k <= n; k++) {
    text = text (k < n ? ", " : " or ") list[k]
  }
  return text
}

# Return 1 if word is one of the blank-separated words of list, 0 otherwise.
#
# The comparison is between strings.
function is_one_of(word, list,
                   parts, n, k) { #locals
  n = split(list, parts, " ")
  for (k = 1; k <= n; k++) {
    if ((word "") == (parts[k] "")) {
      return 1
    }
  }
  return 0
}

function is_bool(value) {
  return value ~ /^[01]$/
}

# Return 1 if value is a color of 6 hex digits (without a leading #), 0 otherwise.
function is_hex_color(value) {
  return length(value) == 6 && value ~ /^[0-9A-Fa-f]+$/
}

# Return the readable name of an anchor from its key in ANCHORS (see parser_form_target_name).
#
# It is the name in the warnings, and the name that SUB and DSUB match.
function anchor_display_name(key,
                             fields) { #locals
  if (split(key, fields, SUBSEP) == 1) {
    return key
  }
  return fields[1] fields[2] (fields[3] != "" ? "~" fields[3] : "")
}

# Return the name of the color of label in the HTML and LaTeX output, e.g., makefile-doc-default.
#
# It is an HTML class and a LaTeX color.
function color_name(label) {
  return "makefile-doc-" tolower(label)
}

#### Global initialization

# Set the global state that does not depend on user options.
#
# It is called from BEGIN. Unit tests call it too, e.g., to reset the state between tests.
function init_globals() {
  # The options (COLOR, HIDE_VARS, SUB, ...) are not set here. -v sets them before BEGIN, and
  # opt_process gives them their defaults.

  # ---------------------------------------------------------------------------------------
  # The control of the run
  # ---------------------------------------------------------------------------------------
  # can be overridden with -v STDERR=file (used by the unit tests)
  STDERR = STDERR == "" ? "/dev/stderr" : STDERR
  ABORT = 0 # set to the exit status when BEGIN fails (END must not print anything)
  OPTION_ERRORS = 0 # number of invalid options (see opt_error)

  # ---------------------------------------------------------------------------------------
  # Constants (never changed after init_globals)
  # ---------------------------------------------------------------------------------------
  VERSION = "v2.9" # the source of truth for the version (tools/release.py updates it)
  OUTPUT_FORMATS = "ANSI HTML LATEX DISPLAY RECORDS" # the values of OUTPUT_FORMAT (see fmt_init)
  INPUT_FORMATS = "MAKEFILE RECORDS" # the values of INPUT_FORMAT
  RECORDS_VERSION = 1 # the version of the RECORDS format (see records_print)
  DISPLAY_VERSION = 1 # the version of the DISPLAY format (see render_print_display)
  PROGRAM = "makefile-doc" # the name at the start of the warnings and the errors

  # The special built-in targets of GNU Make (see parser_all_special). Suffix rules, which
  # GNU Make also counts as special targets, are not among them: they are displayed.
  SPECIAL_TARGETS_REGEX = "^\\.(PHONY|SUFFIXES|DEFAULT|PRECIOUS|INTERMEDIATE|" \
                          "NOTINTERMEDIATE|SECONDARY|SECONDEXPANSION|DELETE_ON_ERROR|" \
                          "IGNORE|LOW_RESOLUTION_TIME|SILENT|EXPORT_ALL_VARIABLES|" \
                          "NOTPARALLEL|ONESHELL|POSIX|WAIT)$"

  # The tag at the start of a doc line. The order of the alternatives matters for goawk up
  # to v1.29.1 (fixed in v1.30.0).
  TAG_REGEX = "^(##!|##%|##)"

  # A character that stands in for another during a split or a replacement, e.g., in
  # opt_split_into_items, opt_split_params and fmt_init_latex. It is assumed absent from
  # options and docs.
  # It is not SUBSEP, although it has the same default value.
  PLACEHOLDER = "\034"

  # The UTF-8 byte order mark. It is a string, not a regex, because the regexes of goawk match
  # characters, so /\357\273\277/ would match the three characters U+00EF U+00BB U+00BF.
  BOM = "\357\273\277"

  opt_define_ansi_params()
  fmt_define_html_attributes()
  fmt_define_latex_functions()

  HEADER_TARGETS = "Available targets:"
  HEADER_VARIABLES = "Variables:"

  # ---------------------------------------------------------------------------------------
  # Settings
  # ---------------------------------------------------------------------------------------
  # PALETTE, parsed by opt_parse_palette: PALETTE_OVERRIDES[key] is the hex color that it gives
  # to key (see opt_is_palette_key).
  split("", PALETTE_OVERRIDES)

  # The settings of the output format, set by fmt_init:
  #   - the hex colors of the HTML and LaTeX output (see fmt_set_hex_colors)
  #   - the color codes of each kind of text
  #   - the text before and after the documentation
  #   - the color of each line ("" for none)
  #   - whether a color must be restored after a reset
  #   - the escapes, FMT_ESCAPE_FROM[k] and FMT_ESCAPE_TO[k], k = 1..FMT_ESCAPE_COUNT (see
  #     fmt_add_escape)
  fmt_reset()

  # SUB and DSUB, filled by opt_add_sub and opt_add_dsub (see opt_process_sub and opt_process_dsub):
  #   SUB_PARAM[name, key]   the parameters L, M, N, S, P, I and T of a SUB substitution
  #   SUB_LABELS[name]       its label (only for a name with a label)
  #   SUB_VALUES[name]       its values
  #   DSUB_PARAM[name, key]  the parameters A and D of a DSUB substitution
  #   DSUB_VALUES[name]      its value
  #   DSUB_NAMES[k]          the names, k = 1..DSUB_COUNT, in the order given
  # The row "" of SUB_PARAM and DSUB_PARAM holds the defaults, which are copied to the row
  # of each substitution. No name is empty, so this row never clashes with a name.
  set_sub_param_defaults()
  split("", SUB_LABELS)
  split("", SUB_VALUES)
  set_dsub_param_defaults()
  split("", DSUB_VALUES)
  split("", DSUB_NAMES)
  DSUB_COUNT = 0

  # ---------------------------------------------------------------------------------------
  # The parser
  # ---------------------------------------------------------------------------------------
  # The parser follows the model that misc/docs/parser-model.tex defines in detail.
  #
  # The data structures of the model:
  #   PARSER_STATE    the state x_i (see parser_init)
  #   PARSER_MEMORY   the memory D_i and S_i (see parser_init)
  #   PARSER_OBS      the observations O_i of the last logical line (see parser_observe)
  #   PARSER_DERIVED  its derived quantities k_i and e_i (see parser_process)
  #
  # Auxiliary data structures:
  #   PARSER_JOINER   joins the physical lines into the logical lines L_i that the model
  #                   reads (see parser_join_init)
  #   PARSER_CONTEXT  for the names and the warnings, PARSER_CONTEXT[key] with the keys
  #                     file                the file being read
  #                     "where", k          the file and line of the record k of ANCHORS
  #                     "before", k         for a record k of ANCHORS of a target-specific
  #                                         assignment, the number of rules of its double-colon
  #                                         target read before it (see parser_resolve_assignments)
  #                     "dc", name          the number of rules so far of the double-colon
  #                                         target name (see parser_count_double_colon)
  #
  # Note:
  # Nothing in this script uses the fact that PARSER_OBS and PARSER_DERIVED are globals (they
  # could be local to parser_process). They are globals because tools/trace-state.awk, which
  # some integration tests use, prints them with a delay of one line: its rule runs before
  # the script on each line, so it prints the previous line, after parser_process has
  # returned.
  split("", PARSER_STATE)
  split("", PARSER_MEMORY)
  split("", PARSER_OBS)
  split("", PARSER_DERIVED)
  parser_join_init(PARSER_JOINER)
  split("", PARSER_CONTEXT)

  # ---------------------------------------------------------------------------------------
  # The interface between parsing and rendering. Parsing (or records_read_anchor) writes it,
  # and rendering (or records_print) reads it.
  # ---------------------------------------------------------------------------------------
  # every definition of a documented anchor, in file order (a redefinition too):
  # ANCHORS[k, field], k = 1..ANCHOR_COUNT, with the fields
  #   kind       target or variable
  #   name       its key: as written for a variable, see parser_form_target_name for a target
  #   doc        its lines without their tags, joined by \n
  #   tag        the tag of its first line: ##, ##! or ##%
  #   section    the section still pending when it is documented, its lines joined by \n
  #              (only if there is one)
  #   override   1 for a variable that the command line cannot change (see parser_is_fixed),
  #              0 otherwise
  #   assignment 1 for a target documented by a target-specific assignment, absent otherwise
  split("", ANCHORS)
  ANCHOR_COUNT = 0

  FILES_PROCESSED = "" # the names of the input files, separated by spaces (see parser_list_files)

  # ---------------------------------------------------------------------------------------
  # Rendering
  # ---------------------------------------------------------------------------------------
  # the anchors to display, in order (the targets, then the variables): DISPLAY[k, field],
  # k = 1..DISPLAY_COUNT, with the fields
  #   kind, tag  as in ANCHORS (of the last definition)
  #   name       the displayed name (see render_display_name)
  #   label      the text of the name column: name, with " (fixed)" after it if override is 1
  #   doc        the doc after DSUB
  #   section    the section above it after DSUB (only if there is one, see render_place_sections)
  #   section_id the number of that section (only if there is one)
  #   sub_row    the name from anchor_display_name if it has a SUB, "" otherwise: its key in
  #              SUB_VALUES (none for "") and its row in SUB_PARAM ("" is the row of defaults)
  split("", DISPLAY)
  DISPLAY_COUNT = 0
}

# Empty SUB_PARAM, then set its row of defaults, "" (see init_globals).
function set_sub_param_defaults() {
  split("", SUB_PARAM)
  SUB_PARAM["", "L"] = 1 # 0: start display on current line, 1: start display on next line
  SUB_PARAM["", "M"] = 1 # 1: multi-line display, 0: single-line display
  SUB_PARAM["", "N"] = -1 # max number of values to display (-1 means no limit)
  SUB_PARAM["", "S"] = "" # separator
  SUB_PARAM["", "P"] = "" # prefix
  SUB_PARAM["", "I"] = "" # initial string, e.g., (
  SUB_PARAM["", "T"] = "" # termination string, e.g., )
}

# Empty DSUB_PARAM, then set its row of defaults, "" (see init_globals).
function set_dsub_param_defaults() {
  split("", DSUB_PARAM)
  DSUB_PARAM["", "A"] = 0 # 1: replace in the names of anchors
  DSUB_PARAM["", "D"] = 1 # 1: replace in the docs and sections
}

#### Options
# The options given with -v: their defaults, their checks and the settings derived from them.

# Check the options and derive the settings, and return the number of invalid options.
#
# Every invalid option is reported. BEGIN exits when their number is not 0.
function opt_process() {
  INPUT_FORMAT = INPUT_FORMAT == "" ? "MAKEFILE" : toupper(INPUT_FORMAT)
  if (!is_one_of(INPUT_FORMAT, INPUT_FORMATS)) {
    opt_error("INPUT_FORMAT should be " or_list(INPUT_FORMATS))
    INPUT_FORMAT = "MAKEFILE"
  }

  OUTPUT_FORMAT = OUTPUT_FORMAT == "" ? "ANSI" : toupper(OUTPUT_FORMAT)
  if (!is_one_of(OUTPUT_FORMAT, OUTPUT_FORMATS)) {
    opt_error("OUTPUT_FORMAT should be " or_list(OUTPUT_FORMATS))
    OUTPUT_FORMAT = "ANSI"
  }

  opt_colors()

  RECIPEPREFIX = RECIPEPREFIX == "" ? "\t" : substr(RECIPEPREFIX, 1, 1)
  BLANK_ENDS_DOC = BLANK_ENDS_DOC == "" ? 0 : BLANK_ENDS_DOC

  HIDE_VARS = HIDE_VARS == "" ? 0 : HIDE_VARS
  PADDING = PADDING == "" ? " " : PADDING
  HIDE_DEPRECATED = HIDE_DEPRECATED == "" ? 0 : HIDE_DEPRECATED
  OFFSET = OFFSET == "" ? 3 : OFFSET
  WARN = WARN == "" ? 1 : WARN
  if (!is_bool(HIDE_VARS)) {
    opt_error("HIDE_VARS should be 0 or 1")
  }
  if (text_length(PADDING) != 1) {
    opt_error("PADDING should have length 1")
  }
  if (!is_bool(HIDE_DEPRECATED)) {
    opt_error("HIDE_DEPRECATED should be 0 or 1")
  }
  if (OFFSET !~ /^[0-9]+$/) {
    opt_error("OFFSET should be a non-negative integer")
  }
  if (!is_bool(WARN)) {
    opt_error("WARN should be 0 or 1")
  }
  if (!is_bool(BLANK_ENDS_DOC)) {
    opt_error("BLANK_ENDS_DOC should be 0 or 1")
  }

  # (with "", gawk --lint does not warn when the option is not set)
  opt_process_sub(SUB "")
  opt_process_dsub(DSUB "")

  opt_report_assignment_operands()
  return OPTION_ERRORS
}

# Report an invalid value of an option.
#
# The script goes on, so that all the invalid options are reported, and stops after opt_process
# (see BEGIN).
function opt_error(message) {
  printf("%s: error: %s\n", PROGRAM, message) > STDERR
  OPTION_ERRORS++
}

# Print a warning on stderr unless WARN is 0, in the GNU format.
#
# The format is "program:location: warning: message", or "program: warning: message" when
# location is "".
function print_warning(location, message) {
  if (!WARN) {
    return
  }
  if (location != "") {
    printf("%s:%s: warning: %s\n", PROGRAM, location, message) > STDERR
  } else {
    printf("%s: warning: %s\n", PROGRAM, message) > STDERR
  }
}

# Report the operands that are assignments, e.g., HIDE_VARS=1.
#
# awk makes them after BEGIN, which is too late for the options. Options must be given with -v.
function opt_report_assignment_operands(k) { #locals
  for (k = 1; k < ARGC; k++) {
    if (ARGV[k] ~ /^[A-Za-z_][A-Za-z0-9_]*=/) {
      opt_error(sprintf("'%s' is an assignment: give options with -v (-v %s)",
                        ARGV[k], ARGV[k]))
    }
  }
}

# Split spec, the value of SUB or DSUB, into items, and return their number n.
#
# The items are separated by ; (\; is a ; inside an item). Empty items are skipped.
#
# Fill:
#   items[1..n]: the items in the order given
function opt_split_into_items(spec,
                              items, #fill
                              parts, n_parts, n, k) { #locals
  split("", items)
  gsub(/\\;/, PLACEHOLDER, spec)
  n_parts = split(spec, parts, ";")
  n = 0
  for (k = 1; k <= n_parts; k++) {
    gsub(PLACEHOLDER, ";", parts[k])
    if (parts[k] !~ /^[ \t]*$/) {
      items[++n] = parts[k]
    }
  }
  return n
}

# Cut item, <p1:v1,...>NAME:REST, at the first colon after the optional parameters.
#
# A colon escaped as \: does not cut the item, so that NAME can contain a colon, e.g.,
# $(SRCS\:.c=.o).
#
# Blanks before the item are ignored, so that the parameters can follow a blank (e.g., after
# "; "). Blanks at its end are not: they are part of REST (e.g., of a DSUB value).
#
# Return 0 if there is no such colon, 1 otherwise.
#
# Fill:
#   parts["params"]: p1:v1,... ("" without parameters)
#   parts["name"]:   NAME, without blanks around it, each \: replaced with : (it can be "")
#   parts["rest"]:   REST (a \: in it is kept as written)
function opt_split_item_into_parts(item,
                                   parts, #fill
                                   colon) { #locals
  split("", parts)
  parts["params"] = ""
  sub(/^[ \t]+/, "", item) # not strip_blanks: the blanks at the end are part of REST
  if (match(item, /^<[^>]*>/)) {
    parts["params"] = substr(item, 2, RLENGTH - 2)
    item = substr(item, RLENGTH + 1)
  }
  gsub(/\\:/, PLACEHOLDER, item) # an escaped colon does not cut the item
  colon = index(item, ":")
  if (colon == 0) {
    return 0
  }
  parts["name"] = string_replace(PLACEHOLDER, ":", strip_blanks(substr(item, 1, colon - 1)))
  parts["rest"] = string_replace(PLACEHOLDER, "\\:", substr(item, colon + 1))
  return 1
}

# Add each item of spec, the value of SUB, with opt_add_sub.
#
# An item without a colon or a name, or whose name is given twice, is reported and skipped.
function opt_process_sub(spec,
                         items, n, k, parts) { #locals
  n = opt_split_into_items(spec, items)
  for (k = 1; k <= n; k++) {
    if (!opt_split_item_into_parts(items[k], parts)) {
      opt_error(sprintf("SUB: '%s' should be NAME:[[LABEL]:][VALUES]", items[k]))
    } else if (parts["name"] == "") {
      opt_error(sprintf("SUB: '%s' has an empty NAME", items[k]))
    } else if (parts["name"] in SUB_VALUES) {
      opt_error(sprintf("SUB: '%s' is given more than once", parts["name"]))
    } else {
      opt_add_sub(parts["name"], parts["params"], parts["rest"])
    }
  }
}

# Add each item of spec, the value of DSUB, with opt_add_dsub.
#
# An item without a colon or a name, or whose name is given twice, is reported and skipped.
#
# This is nearly identical to opt_process_sub, but a shared function would have to branch on various
# things and, in the end, the code becomes less easy to read.
function opt_process_dsub(spec,
                          items, n, k, parts) { #locals
  n = opt_split_into_items(spec, items)
  for (k = 1; k <= n; k++) {
    if (!opt_split_item_into_parts(items[k], parts)) {
      opt_error(sprintf("DSUB: '%s' should be NAME:VALUE", items[k]))
    } else if (parts["name"] == "") {
      opt_error(sprintf("DSUB: '%s' has an empty NAME", items[k]))
    } else if (parts["name"] in DSUB_VALUES) {
      opt_error(sprintf("DSUB: '%s' is given more than once", parts["name"]))
    } else {
      opt_add_dsub(parts["name"], parts["params"], parts["rest"])
    }
  }
}

# Split string, the parameters of the substitution name in option, and return their number n.
#
# The parameters are "k1:v1,k2:v2,...". In a pair, only the first colon is a separator, and a
# comma in a value is written \,. Empty pairs are skipped, and a repeated key is reported and
# skipped.
#
# Fill:
#   keys[1..n]:   the keys in the order given
#   values[key]:  their values
function opt_split_params(option, name, string,
                          keys, values, #fill
                          pairs, n_pairs, n, k, colon, key) { #locals
  split("", keys)
  split("", values)
  gsub(/\\,/, PLACEHOLDER, string)
  n_pairs = split(string, pairs, ",")
  n = 0
  for (k = 1; k <= n_pairs; k++) {
    if (pairs[k] ~ /^[ \t]*$/) {
      continue # an empty pair, e.g., after a trailing comma
    }
    gsub(PLACEHOLDER, ",", pairs[k])
    colon = index(pairs[k], ":")
    key = strip_blanks(colon ? substr(pairs[k], 1, colon - 1) : pairs[k])
    if (key in values) {
      opt_error(sprintf("%s: parameter %s of %s is given more than once", option, key, name))
      continue
    }
    keys[++n] = key
    values[key] = colon ? substr(pairs[k], colon + 1) : ""
  }
  return n
}

# Add the SUB substitution of name, from its parameters params and rest, [[LABEL]:]VALUES.
#
#   - The row name of SUB_PARAM starts with the defaults (the row ""), and each valid
#     parameter replaces its default. An invalid parameter is reported.
#   - A blank label is no label.
function opt_add_sub(name, params, rest,
                     keys, values, n, k, key, value, colon, label) { #locals
  SUB_PARAM[name, "L"] = SUB_PARAM["", "L"]
  SUB_PARAM[name, "M"] = SUB_PARAM["", "M"]
  SUB_PARAM[name, "N"] = SUB_PARAM["", "N"]
  SUB_PARAM[name, "S"] = SUB_PARAM["", "S"]
  SUB_PARAM[name, "P"] = SUB_PARAM["", "P"]
  SUB_PARAM[name, "I"] = SUB_PARAM["", "I"]
  SUB_PARAM[name, "T"] = SUB_PARAM["", "T"]

  n = opt_split_params("SUB", name, params, keys, values)
  for (k = 1; k <= n; k++) {
    key = keys[k]
    value = strip_blanks(values[key])
    if (key == "L" || key == "M") {
      if (is_bool(value)) {
        SUB_PARAM[name, key] = value + 0
      } else {
        opt_error(sprintf("SUB: parameter %s of %s should be 0 or 1", key, name))
      }
    } else if (key == "N") {
      if (value ~ /^(-1|[0-9]+)$/) {
        SUB_PARAM[name, key] = value + 0
      } else {
        opt_error(sprintf("SUB: parameter N of %s should be -1 or a non-negative integer", name))
      }
    } else if (key == "S" || key == "P" || key == "I" || key == "T") {
      SUB_PARAM[name, key] = values[key] # not stripped: blanks are part of the text
    } else {
      opt_error(sprintf("SUB: unknown parameter %s of %s (use L, M, N, S, P, I or T)", key, name))
    }
  }

  colon = index(rest, ":")
  if (colon > 0) {
    label = strip_blanks(substr(rest, 1, colon - 1))
    rest = substr(rest, colon + 1)
    if (label != "") {
      SUB_LABELS[name] = label
    }
  }
  SUB_VALUES[name] = rest
}

# Add the DSUB substitution of name, from its parameters params and its value.
#
#   - The row name of DSUB_PARAM starts with the defaults (the row ""), and each valid
#     parameter replaces its default. An invalid parameter is reported.
#   - A and D cannot both be 0 (the value would be replaced nowhere).
function opt_add_dsub(name, params, value,
                      keys, values, n, k, key) { #locals
  DSUB_PARAM[name, "A"] = DSUB_PARAM["", "A"]
  DSUB_PARAM[name, "D"] = DSUB_PARAM["", "D"]
  n = opt_split_params("DSUB", name, params, keys, values)
  for (k = 1; k <= n; k++) {
    key = keys[k]
    if (key != "A" && key != "D") {
      opt_error(sprintf("DSUB: unknown parameter %s of %s (use A or D)", key, name))
    } else if (!is_bool(strip_blanks(values[key]))) {
      opt_error(sprintf("DSUB: parameter %s of %s should be 0 or 1", key, name))
    } else {
      DSUB_PARAM[name, key] = strip_blanks(values[key]) + 0
    }
  }
  if (!DSUB_PARAM[name, "A"] && !DSUB_PARAM[name, "D"]) {
    opt_error(sprintf("DSUB: %s is replaced nowhere (A and D are both 0)", name))
  }
  DSUB_NAMES[++DSUB_COUNT] = name
  DSUB_VALUES[name] = value
}

# Print the help: the usage, then the options with their current values.
#
# The values are in double quotes, so that empty values and blanks show.
function opt_print_help() {
  print "Usage: awk [-v option=value] -f makefile-doc.awk [Makefile ...] (default: stdin)"
  print "Description: Generate docs for Makefile variables and targets"
  print "Version: " VERSION
  print "Options (current values):"
  opt_print_option("HIDE_VARS", "hide documented variables (0 or 1)", HIDE_VARS)
  opt_print_option("HIDE_DEPRECATED", "hide deprecated anchors (0 or 1)", HIDE_DEPRECATED)
  opt_print_option("PADDING", "character between anchors and docs", PADDING)
  opt_print_option("OFFSET", "spaces after the longest name", OFFSET)
  opt_print_option("WARN", "print warnings on stderr (0 or 1)", WARN)
  opt_print_option("COLOR", "use colors (0 or 1)", COLOR)
  opt_print_option("INPUT_FORMAT", or_list(INPUT_FORMATS), INPUT_FORMAT)
  opt_print_option("OUTPUT_FORMAT", or_list(OUTPUT_FORMATS), OUTPUT_FORMAT)
  # (PALETTE, SUB and DSUB have no default: with "", gawk --lint does not warn about them)
  opt_print_option("PALETTE", "colors of the HTML and LaTeX output", PALETTE "")
  opt_print_option("SUB", "rename anchors and list values", SUB "")
  opt_print_option("DSUB", "replace text in docs and names", DSUB "")
  opt_print_option("BLANK_ENDS_DOC", "a blank line drops the doc (0 or 1)", BLANK_ENDS_DOC)
  opt_print_option("RECIPEPREFIX", "the .RECIPEPREFIX of the Makefile",
                   RECIPEPREFIX == "\t" ? "\\t" : RECIPEPREFIX)
  opt_print_option("COLOR_DEFAULT", "anchors documented with ##", COLOR_DEFAULT)
  opt_print_option("COLOR_ATTENTION", "anchors documented with ##!", COLOR_ATTENTION)
  opt_print_option("COLOR_DEPRECATED", "anchors documented with ##%", COLOR_DEPRECATED)
  opt_print_option("COLOR_SECTION", "sections", COLOR_SECTION)
  opt_print_option("COLOR_BACKTICKS", "text in backticks", COLOR_BACKTICKS)
}

# Print one line of the help: an option, its description and its value.
function opt_print_option(name, description, value) {
  printf("  %-16s  %-35s  \"%s\"\n", name, description, value)
}

# Check COLOR, PALETTE and the COLOR_* options.
#
# Without colors, every COLOR_* option is 0, so that rendering tests only the color codes.
function opt_colors() {
  COLOR = COLOR == "" ? opt_default_color() : COLOR
  if (!is_bool(COLOR)) {
    opt_error("COLOR should be 0 or 1")
    COLOR = 1
  }

  opt_parse_palette()

  COLOR_DEFAULT = COLOR_DEFAULT == "" ? 34 : COLOR_DEFAULT
  COLOR_ATTENTION = COLOR_ATTENTION == "" ? 31 : COLOR_ATTENTION
  COLOR_DEPRECATED = COLOR_DEPRECATED == "" ? 33 : COLOR_DEPRECATED
  COLOR_SECTION = COLOR_SECTION == "" ? 32 : COLOR_SECTION
  COLOR_BACKTICKS = COLOR_BACKTICKS == "" ? 33 : COLOR_BACKTICKS
  COLOR_DEFAULT = opt_ansi_param("COLOR_DEFAULT", COLOR_DEFAULT)
  COLOR_ATTENTION = opt_ansi_param("COLOR_ATTENTION", COLOR_ATTENTION)
  COLOR_DEPRECATED = opt_ansi_param("COLOR_DEPRECATED", COLOR_DEPRECATED)
  COLOR_SECTION = opt_ansi_param("COLOR_SECTION", COLOR_SECTION)
  COLOR_BACKTICKS = opt_ansi_param("COLOR_BACKTICKS", COLOR_BACKTICKS)
  if (!COLOR) {
    COLOR_DEFAULT = COLOR_ATTENTION = COLOR_DEPRECATED = COLOR_SECTION = COLOR_BACKTICKS = 0
  }
}

# Return the default of COLOR: 0 if NO_COLOR is set to a non-empty value (no-color.org), else 1.
function opt_default_color() {
  return ("NO_COLOR" in ENVIRON && ENVIRON["NO_COLOR"] != "") ? 0 : 1
}

# Return the ANSI color parameter given for a COLOR_* option (0 means no color).
#
# An unsupported value is reported (see opt_error).
function opt_ansi_param(option, ansi_param) {
  if (ansi_param in ANSI_COLOR_PARAMS || ansi_param in ANSI_ATTRIBUTE_PARAMS) {
    # The explicit cast to int here is needed only because of a busybox awk bug,
    # see misc/busybox_awk_bug_20251107.awk
    return int(ansi_param)
  }
  opt_error(sprintf("%s should be one of 0, 1, 3, 4, 9, 30-37, 40-47, 90-97, 100-107",
                    option))
  return 0
}

# Parse PALETTE, a list KEY:HEX_COLOR[,...], into PALETTE_OVERRIDES.
#
# It gives the hex colors of the ANSI color codes in the HTML and LaTeX output, and of FG and
# BG (fmt_set_hex_colors applies them). The blanks around KEY and HEX_COLOR are ignored.
# Invalid entries are reported.
function opt_parse_palette(entries, n, k, entry, parts, n_parts, key, hex_color) { #locals
  split("", PALETTE_OVERRIDES)
  n = split(PALETTE, entries, ",")
  for (k = 1; k <= n; k++) {
    entry = entries[k]
    if (entry ~ /^[ \t]*$/) {
      continue # an empty entry, e.g., after a trailing comma
    }
    n_parts = split(entry, parts, ":")
    key = strip_blanks(parts[1])
    hex_color = n_parts == 2 ? strip_blanks(parts[2]) : "" # no colon, or a 2nd colon: invalid
    if (!opt_is_palette_key(key)) {
      opt_error(sprintf("PALETTE: '%s' should start with FG, BG or one of %s",
                        entry, "30-37, 40-47, 90-97, 100-107"))
    } else if (!is_hex_color(hex_color)) {
      opt_error(sprintf("PALETTE: '%s' should end with a color of 6 hex digits (without #)",
                        entry))
    } else {
      PALETTE_OVERRIDES[key] = hex_color
    }
  }
}

# Return 1 if key is a valid KEY of PALETTE (an ANSI color code, FG or BG), 0 otherwise.
function opt_is_palette_key(key) {
  return key == "FG" || key == "BG" || (key in ANSI_COLOR_PARAMS)
}

# Define the ANSI parameters that the color options accept.
#
#   ANSI_COLOR_PARAMS[param]      the colors 30-37, 40-47, 90-97 and 100-107
#   ANSI_ATTRIBUTE_PARAMS[param]  0 (no color) and the attributes 1, 3, 4 and 9
function opt_define_ansi_params(k) { #locals
  for (k = 30; k <= 37; k++) { ANSI_COLOR_PARAMS[k] = 1 }
  for (k = 40; k <= 47; k++) { ANSI_COLOR_PARAMS[k] = 1 }
  for (k = 90; k <= 97; k++) { ANSI_COLOR_PARAMS[k] = 1 }
  for (k = 100; k <= 107; k++) { ANSI_COLOR_PARAMS[k] = 1 }

  ANSI_ATTRIBUTE_PARAMS[0] = 1 # no color
  ANSI_ATTRIBUTE_PARAMS[1] = 1 # bold
  ANSI_ATTRIBUTE_PARAMS[3] = 1 # italic
  ANSI_ATTRIBUTE_PARAMS[4] = 1 # underline
  ANSI_ATTRIBUTE_PARAMS[9] = 1 # strikethrough
}

#### Output formats
# Everything that depends on OUTPUT_FORMAT (ANSI, HTML or LATEX): the color codes, the
# escapes, the header and the footer. The color options are checked in Options. In this
# section, only fmt_init reads OUTPUT_FORMAT: it calls the fmt_init_* function of the format.
# Rendering calls fmt_escape, fmt_color and fmt_document, and uses the color codes. RECORDS is
# not rendered (see Records), so fmt_init has no branch for it. Neither has DISPLAY: it keeps the
# defaults of fmt_reset (no escapes, no colors), so the text is written as it is (see
# render_print_display).
#
# To add a format:
#   - add its name to OUTPUT_FORMATS (the checks of OUTPUT_FORMAT and the help use it)
#   - add a branch to fmt_init that calls its fmt_init_* function
#   - write its fmt_init_* function, which sets its escapes (fmt_add_escape), OUTPUT_HEADER,
#     OUTPUT_FOOTER, FMT_LINE_COLOR, FMT_RESTORE_AFTER_RESET and the six color codes (a
#     setting it leaves unset keeps its default from fmt_reset: no escapes, no header, no
#     colors)

# Set the hex colors of the HTML and LaTeX output: the defaults, then PALETTE_OVERRIDES.
#
#   HEX_COLORS[key]  the hex color of key (see opt_is_palette_key): for an ANSI color code, from
#                    the Solarized palette by default
#                    https://github.com/altercation/solarized?tab=readme-ov-file#the-values,
#                    and for FG and BG, the colors of the text and of the background ("" if not
#                    set)
function fmt_set_hex_colors(k, key) { #locals
  split("", HEX_COLORS)
  HEX_COLORS["FG"] = ""
  HEX_COLORS["BG"] = ""

  HEX_COLORS[30] = "073642" # black
  HEX_COLORS[31] = "dc322f" # red
  HEX_COLORS[32] = "859900" # green
  HEX_COLORS[33] = "b58900" # yellow
  HEX_COLORS[34] = "268bd2" # blue
  HEX_COLORS[35] = "d33682" # magenta
  HEX_COLORS[36] = "2aa198" # cyan
  HEX_COLORS[37] = "eee8d5" # white

  HEX_COLORS[90] = "002b36" # brblack
  HEX_COLORS[91] = "cb4b16" # brred
  HEX_COLORS[92] = "586e75" # brgreen
  HEX_COLORS[93] = "657b83" # bryellow
  HEX_COLORS[94] = "839496" # brblue
  HEX_COLORS[95] = "6c71c4" # brmagenta
  HEX_COLORS[96] = "93a1a1" # brcyan
  HEX_COLORS[97] = "fdf6e3" # brwhite

  # a background has the color of its foreground
  for (k = 40; k <= 47; k++) { HEX_COLORS[k] = HEX_COLORS[k - 10] }
  for (k = 100; k <= 107; k++) { HEX_COLORS[k] = HEX_COLORS[k - 10] }

  for (key in PALETTE_OVERRIDES) {
    HEX_COLORS[key] = PALETTE_OVERRIDES[key]
  }
}

# Set the colors of the HTML and LaTeX output, then the settings of the output format.
function fmt_init() {
  fmt_set_hex_colors()

  fmt_reset()
  if (OUTPUT_FORMAT == "ANSI") {
    fmt_init_ansi()
  } else if (OUTPUT_FORMAT == "HTML") {
    fmt_init_html()
  } else if (OUTPUT_FORMAT == "LATEX") {
    fmt_init_latex()
  }
}

# Set the settings of the output format to their defaults: no escapes, no header, no colors.
function fmt_reset() {
  COLOR_DEFAULT_CODE = ""
  COLOR_ATTENTION_CODE = ""
  COLOR_DEPRECATED_CODE = ""
  COLOR_SECTION_CODE = ""
  COLOR_BACKTICKS_CODE = ""
  COLOR_RESET_CODE = ""
  OUTPUT_HEADER = ""
  OUTPUT_FOOTER = ""
  FMT_LINE_COLOR = ""
  FMT_RESTORE_AFTER_RESET = 0
  split("", FMT_ESCAPE_FROM)
  split("", FMT_ESCAPE_TO)
  FMT_ESCAPE_COUNT = 0
}

# Register an escape rule of the output format: replace string with replacement.
#
# fmt_escape applies the rules in the order they are registered.
function fmt_add_escape(string, replacement) {
  FMT_ESCAPE_FROM[++FMT_ESCAPE_COUNT] = string
  FMT_ESCAPE_TO[FMT_ESCAPE_COUNT] = replacement
}

# ---------------------------------------------------------------------------------------
# ANSI
# ---------------------------------------------------------------------------------------

# Set the settings of the ANSI output.
#
# A terminal needs no escapes and no header. A reset turns off all the colors, so a color is
# restored after it (see fmt_color).
function fmt_init_ansi() {
  FMT_RESTORE_AFTER_RESET = 1
  COLOR_DEFAULT_CODE = fmt_ansi_code(COLOR_DEFAULT)
  COLOR_ATTENTION_CODE = fmt_ansi_code(COLOR_ATTENTION)
  COLOR_DEPRECATED_CODE = fmt_ansi_code(COLOR_DEPRECATED)
  COLOR_SECTION_CODE = fmt_ansi_code(COLOR_SECTION)
  COLOR_BACKTICKS_CODE = fmt_ansi_code(COLOR_BACKTICKS)
  COLOR_RESET_CODE = "\033[0m"
}

# Return the escape sequence that starts the color or attribute ansi_color_param ("" for 0).
function fmt_ansi_code(ansi_color_param) {
  return ansi_color_param ? "\033[" ansi_color_param "m" : ""
}

# ---------------------------------------------------------------------------------------
# HTML
# ---------------------------------------------------------------------------------------

# Define the CSS property of each ANSI parameter, and the value of the attributes.
#
# The values of the colors are in HEX_COLORS.
function fmt_define_html_attributes(k) { #locals
  ANSI_TO_HTML_VALUE[0] = ""
  ANSI_TO_HTML_VALUE[1] = "bold"
  ANSI_TO_HTML_VALUE[3] = "italic"
  ANSI_TO_HTML_VALUE[4] = "underline"
  ANSI_TO_HTML_VALUE[9] = "line-through"

  ANSI_TO_HTML_ATTR[0] = ""
  ANSI_TO_HTML_ATTR[1] = "font-weight"
  ANSI_TO_HTML_ATTR[3] = "font-style"
  ANSI_TO_HTML_ATTR[4] = "text-decoration"
  ANSI_TO_HTML_ATTR[9] = "text-decoration"

  for (k = 30; k <= 37; k++) { ANSI_TO_HTML_ATTR[k] = "color" }
  for (k = 40; k <= 47; k++) { ANSI_TO_HTML_ATTR[k] = "background-color" }
  for (k = 90; k <= 97; k++) { ANSI_TO_HTML_ATTR[k] = "color" }
  for (k = 100; k <= 107; k++) { ANSI_TO_HTML_ATTR[k] = "background-color" }
}

# Set the settings of the HTML output.
#
# It is an HTML fragment to paste into a page, with the styles, then the documentation.
function fmt_init_html() {
  # <, > and & are markup. & goes first, so that the & of the other escapes is not escaped
  # again.
  fmt_add_escape("&", "&amp;")
  fmt_add_escape("<", "&lt;")
  fmt_add_escape(">", "&gt;")
  OUTPUT_HEADER = "<style>\n" \
      fmt_html_style(COLOR_ATTENTION, "ATTENTION") \
      fmt_html_style(COLOR_SECTION, "SECTION") \
      fmt_html_style(COLOR_DEPRECATED, "DEPRECATED") \
      fmt_html_style(COLOR_DEFAULT, "DEFAULT") \
      fmt_html_style(COLOR_BACKTICKS, "BACKTICKS") \
      fmt_html_box_style() \
      "</style>\n<div class=\"makefile-doc\">\n<pre>\n"
  OUTPUT_FOOTER = "</pre>\n</div>\n"
  COLOR_DEFAULT_CODE = fmt_html_code(COLOR_DEFAULT, "DEFAULT")
  COLOR_ATTENTION_CODE = fmt_html_code(COLOR_ATTENTION, "ATTENTION")
  COLOR_DEPRECATED_CODE = fmt_html_code(COLOR_DEPRECATED, "DEPRECATED")
  COLOR_SECTION_CODE = fmt_html_code(COLOR_SECTION, "SECTION")
  COLOR_BACKTICKS_CODE = fmt_html_code(COLOR_BACKTICKS, "BACKTICKS")
  COLOR_RESET_CODE = "</span>"
}

# Return the tag that starts the style of label (its class, see color_name), or "" for 0.
function fmt_html_code(ansi_color_param, label) {
  return ansi_color_param ? "<span class=\"" color_name(label) "\">" : ""
}

# Return the CSS rule (one line) for a color option, or "" if there is nothing to style.
function fmt_html_style(ansi_color_param, label,
                        value) { #locals
  if (!ansi_color_param) {
    return ""
  }
  if (ansi_color_param in HEX_COLORS) {
    value = "#" HEX_COLORS[ansi_color_param]
  } else {
    value = ANSI_TO_HTML_VALUE[ansi_color_param]
  }
  return sprintf("  .%s { %s: %s; }\n",
                 color_name(label), ANSI_TO_HTML_ATTR[ansi_color_param], value)
}

# Return the CSS rule (one line) of the element with the class makefile-doc.
#
# It is an inline-block, so that a background (BG) covers only the text, not the whole width of
# the page as for a div.
function fmt_html_box_style(style) { #locals
  style = "display: inline-block;"
  if (HEX_COLORS["FG"] != "") {
    style = style " color: #" HEX_COLORS["FG"] ";"
  }
  if (HEX_COLORS["BG"] != "") {
    style = style " background-color: #" HEX_COLORS["BG"] ";"
  }
  return "  .makefile-doc { " style " }\n"
}

# ---------------------------------------------------------------------------------------
# LaTeX
# ---------------------------------------------------------------------------------------

# Define the LaTeX command of each ANSI parameter.
#
# The colors are defined by fmt_latex_header.
function fmt_define_latex_functions(k) { #locals
  ANSI_TO_LATEX_FUN[0] = ""
  ANSI_TO_LATEX_FUN[1] = "\\textbf"
  ANSI_TO_LATEX_FUN[3] = "\\emph"
  ANSI_TO_LATEX_FUN[4] = "\\uline"
  ANSI_TO_LATEX_FUN[9] = "\\sout"

  for (k = 30; k <= 37; k++) { ANSI_TO_LATEX_FUN[k] = "\\textcolor" }
  for (k = 40; k <= 47; k++) { ANSI_TO_LATEX_FUN[k] = "\\bgcolor" }
  for (k = 90; k <= 97; k++) { ANSI_TO_LATEX_FUN[k] = "\\textcolor" }
  for (k = 100; k <= 107; k++) { ANSI_TO_LATEX_FUN[k] = "\\bgcolor" }
}

# Set the settings of the LaTeX output, a complete document.
function fmt_init_latex() {
  # In \begin{alltt} ... \end{alltt}, only \, { and } are special. The backslashes go through
  # PLACEHOLDER: escaping them first would escape the braces of \textbackslash{}, and
  # escaping them last would escape the backslashes of \{ and \}.
  fmt_add_escape("\\", PLACEHOLDER)
  fmt_add_escape("{", "\\{")
  fmt_add_escape("}", "\\}")
  fmt_add_escape(PLACEHOLDER, "\\textbackslash{}")
  OUTPUT_HEADER = fmt_latex_header() "\n"
  OUTPUT_FOOTER = "\\end{alltt}\n\\end{varwidth}\n\\end{document}\n"
  # The text color FG is given to each line. With one \color for the whole documentation,
  # varwidth would not crop the page to the text.
  if (HEX_COLORS["FG"] != "") {
    FMT_LINE_COLOR = "\\textcolor{" color_name("FG") "}{"
  }
  COLOR_DEFAULT_CODE = fmt_latex_code(COLOR_DEFAULT, "DEFAULT")
  COLOR_ATTENTION_CODE = fmt_latex_code(COLOR_ATTENTION, "ATTENTION")
  COLOR_DEPRECATED_CODE = fmt_latex_code(COLOR_DEPRECATED, "DEPRECATED")
  COLOR_SECTION_CODE = fmt_latex_code(COLOR_SECTION, "SECTION")
  COLOR_BACKTICKS_CODE = fmt_latex_code(COLOR_BACKTICKS, "BACKTICKS")
  COLOR_RESET_CODE = "}"
}

# Return the command that starts the color or attribute ansi_color_param ("" for 0).
#
# LaTeX refers to a color by name, so a color is the one that fmt_latex_header defines for label.
function fmt_latex_code(ansi_color_param, label) {
  if (!ansi_color_param) {
    return ""
  }
  if (ansi_color_param in ANSI_COLOR_PARAMS) {
    return ANSI_TO_LATEX_FUN[ansi_color_param] "{" color_name(label) "}{"
  }
  return ANSI_TO_LATEX_FUN[ansi_color_param] "{"
}

# Return a \definecolor line that sets the color of label (see color_name) to hex_color.
function fmt_latex_definecolor(label, hex_color) {
  return sprintf("\\definecolor{%s}{HTML}{%s}\n", color_name(label), hex_color)
}

# Return the hex color of an ANSI parameter, or black (unused) if it is not a color.
function fmt_latex_hex_color(ansi_color_param) {
  return (ansi_color_param in HEX_COLORS) ? HEX_COLORS[ansi_color_param] : "000000"
}

# Return the preamble of the LaTeX output, up to the start of the documentation.
function fmt_latex_header(header) { #locals
  header = "\\documentclass{article}\n"
  # With pdflatex, Latin Modern in T1, which has a bold monospace font for \textbf. With
  # xelatex, lualatex and tectonic, fontspec, for any Unicode text that the monospace font has.
  header = header "\\usepackage{iftex}\n"
  header = header "\\ifPDFTeX\n"
  header = header "  \\usepackage[T1]{fontenc}\n"
  header = header "  \\usepackage{lmodern}\n"
  header = header "\\else\n"
  header = header "  \\usepackage{fontspec}\n"
  header = header "\\fi\n"
  header = header "\\usepackage{xcolor}\n"
  header = header "\\usepackage{alltt}\n"
  header = header "\\usepackage[top=0cm, bottom=0cm, left=0cm, right=0cm]{geometry}\n"
  header = header "\\usepackage{varwidth}\n"
  header = header "\\usepackage[active,tightpage]{preview}\n"
  header = header "\\usepackage[normalem]{ulem}\n"
  header = header "\n"
  header = header "\\setlength{\\fboxsep}{0pt}\n"
  header = header "\n"
  header = header "\\newcommand{\\bgcolor}[2]{\\colorbox{#1}{\\vphantom{Ay}#2}}\n"
  header = header "\n"
  header = header "\\PreviewEnvironment{varwidth}\n"
  header = header "\n"
  # FG is given to each line (see fmt_document)
  if (HEX_COLORS["FG"] != "") {
    header = header fmt_latex_definecolor("FG", HEX_COLORS["FG"])
  }
  if (HEX_COLORS["BG"] != "") {
    header = header fmt_latex_definecolor("BG", HEX_COLORS["BG"])
  }
  header = header fmt_latex_definecolor("ATTENTION", fmt_latex_hex_color(COLOR_ATTENTION))
  header = header fmt_latex_definecolor("SECTION", fmt_latex_hex_color(COLOR_SECTION))
  header = header fmt_latex_definecolor("DEPRECATED", fmt_latex_hex_color(COLOR_DEPRECATED))
  header = header fmt_latex_definecolor("DEFAULT", fmt_latex_hex_color(COLOR_DEFAULT))
  header = header fmt_latex_definecolor("BACKTICKS", fmt_latex_hex_color(COLOR_BACKTICKS))
  header = header "\n"
  header = header "\\pagestyle{empty}\n"
  header = header "\\begin{document}\n"
  header = header "\n"
  header = header "\\begin{varwidth}{\\linewidth}\n"
  if (HEX_COLORS["BG"] != "") {
    header = header "\\pagecolor{" color_name("BG") "}\n"
  }
  header = header "\n"
  header = header "\\begin{alltt}"
  return header
}

# ---------------------------------------------------------------------------------------
# What rendering calls
# ---------------------------------------------------------------------------------------

# Return text with the escapes of the output format.
#
# Call it before adding the colors: their codes are markup that must not be escaped.
function fmt_escape(text,
                    k) { #locals
  for (k = 1; k <= FMT_ESCAPE_COUNT; k++) {
    text = string_replace(FMT_ESCAPE_FROM[k], FMT_ESCAPE_TO[k], text)
  }
  return text
}

# Return text colored with color_code, each line on its own.
#
# So no color crosses a line break: in LaTeX, varwidth cannot crop the page to a color that
# does. Empty lines are not colored. In ANSI, a reset inside text, e.g., after text in
# backticks, turns off all the colors, so color_code is restored after it
# (FMT_RESTORE_AFTER_RESET).
function fmt_color(text, color_code,
                   n, lines, k) { #locals
  if (color_code == "") {
    return text
  }
  if (FMT_RESTORE_AFTER_RESET) {
    text = string_replace(COLOR_RESET_CODE, COLOR_RESET_CODE color_code, text)
  }
  n = split(text, lines, "\n")
  for (k = 1; k <= n; k++) {
    if (lines[k] != "") {
      lines[k] = color_code lines[k] COLOR_RESET_CODE
    }
  }
  return join(lines, n, "\n")
}

# Return the document: OUTPUT_HEADER, body and OUTPUT_FOOTER.
function fmt_document(body) {
  if (FMT_LINE_COLOR != "") {
    body = fmt_color(body, FMT_LINE_COLOR)
  }
  return OUTPUT_HEADER body OUTPUT_FOOTER
}

#### Parsing
# The parser follows misc/docs/parser-model.tex, and the comments use its names, written in
# ASCII. For example, L_i is the logical line i, r_bar is r with a bar, and O_i[x] is the
# observation x of L_i. They refer to the note by the labels that it prints, e.g.,
# [note: tab:questions].
#
# parser_join joins a physical line with the next ones while it ends with an odd number of
# backslashes [note: sec:input]. Each logical line is then read in the five steps of the
# overview [note: sec:overview]:
#  1. reset at the first line of a file  (parser_file_start)
#  2. observations                       (parser_observe)
#  3. k_i and e_i                        (parser_kind, parser_documented)
#  4. anchor record                      (parser_record_anchor, see init_globals)
#  5. state and memory transitions       (parser_step, parser_carry)
# Step 4 reads the state and the memory before step 5 changes them. The rule FNR == 1 at the
# end of the section runs step 1, and the rule { ... } after it runs parser_process (steps 2
# to 5). After the last file, END runs parser_finish, which is outside the model.

# Record an anchor as the next record of ANCHORS (see init_globals).
function parser_add_anchor(kind, name, doc, tag, has_section, section, override, assignment) {
  ANCHOR_COUNT++
  ANCHORS[ANCHOR_COUNT, "kind"] = kind
  ANCHORS[ANCHOR_COUNT, "name"] = name
  ANCHORS[ANCHOR_COUNT, "doc"] = doc
  ANCHORS[ANCHOR_COUNT, "tag"] = tag
  ANCHORS[ANCHOR_COUNT, "override"] = override ? 1 : 0
  if (has_section) {
    ANCHORS[ANCHOR_COUNT, "section"] = section
  }
  if (assignment != "") {
    ANCHORS[ANCHOR_COUNT, "assignment"] = assignment
  }
}

# Parse the line pending in the joiner when the file ends with a backslash, i.e., the last
# line is continued but there is no next line to join.
#
# As GNU Make does, the logical line ends at the end of the file, and it is parsed without its
# last backslash: with the last line foo: \, the file has the rule foo.
#
# awk has no hook at the end of a file, so this is called at the first line of the next file
# (before the reset) and in END. It does nothing when no line is pending, so calling it twice
# is harmless (tools/trace-state.awk calls it before the script does).
function parser_file_end() {
  if (!PARSER_JOINER["joining"]) {
    return
  }

  PARSER_JOINER["joining"] = 0
  parser_process(PARSER_JOINER["pending"], PARSER_JOINER["start"],
                 PARSER_STATE, PARSER_MEMORY, PARSER_CONTEXT,
                 PARSER_OBS, PARSER_DERIVED)
}

# Return the tag of a doc line (##, ##! or ##%), or "" if it does not start with one.
function parser_get_doc_tag(string) {
  return match(string, TAG_REGEX) ? substr(string, 1, RLENGTH) : ""
}

# Answer the questions that give O_i[line_kind] [note: tab:questions].
#
# See the examples in test/parser.spec.
function parser_structure(line,
                          obs, #update
                          scan, key, first_word, define_name, parts) { #locals
  # question 1: a blank line
  if (line ~ /^[ \t]*$/) {
    obs["line_kind"] = "neutral"
    return
  }

  # question 2: a comment
  if (line ~ /^[ \t]*#/) {
    if      (line ~ /^[ \t]*###/) { obs["line_kind"] = "banner"  }
    else if (line ~ /^[ \t]*##@/) { obs["line_kind"] = "section" }
    else if (line ~ /^[ \t]*##/ ) { obs["line_kind"] = "doc"     }
    else                          { obs["line_kind"] = "neutral" }
    return
  }

  # question 3: an assignment
  parser_scan(line, scan)
  if (scan["line_kind"] == "assignment") {
    for (key in scan) {
      obs[key] = scan[key]
    }
    obs["fixed"] = parser_is_fixed(obs["override"], obs["operator"])
    return
  }

  # question 4: a keyword (define also after the qualifiers, e.g., `export define V`)
  first_word = line
  sub(/^[ \t]+/, "", first_word)

  # The first word ends at a blank or at a #, as in GNU Make, which removes comments before it
  # looks for keywords: endif#x is the keyword endif. It does not end at a (: GNU Make requires a
  # blank after a keyword, so ifeq(a,b) is not a conditional (GNU Make rejects the line).
  sub(/[ \t#].*$/, "", first_word)
  if (first_word ~ /^(ifeq|ifneq|ifdef|ifndef|else|endif)$/) {
    obs["line_kind"] = "neutral"
    return
  }
  define_name = parser_define_name(line, parts)
  if (define_name != "") {
    obs["line_kind"] = "assignment"
    obs["anchor_kind"] = "variable"
    obs["anchor_name"] = define_name
    obs["override"] = parts["override"]
    obs["fixed"] = parser_is_fixed(parts["override"], parts["operator"])
    obs["comment"] = parts["comment"]
    return
  }
  if (first_word ~ /^(include|-include|sinclude|load|-load|vpath|export|unexport|undefine)$/) {
    obs["line_kind"] = "other"
    return
  }

  # question 5: a rule, and question 6: its targets are special. A target-specific assignment is
  # a rule line too, of the kind assignment whatever its targets.
  if (scan["line_kind"] == "target-specific") {
    for (key in scan) {
      obs[key] = scan[key]
    }
    obs["line_kind"] = "assignment"
    return
  }
  if (scan["line_kind"] == "rule") {
    # A rule without targets (: dep) is a special rule too. GNU Make ignores it and its recipe
    # lines: as a special rule, it opens a rule, so that they are recipe lines, and documents
    # nothing.
    if (scan["anchor_name"] == "" || parser_all_special(scan["anchor_name"])) {
      obs["line_kind"] = "special rule"
    } else {
      for (key in scan) {
        obs[key] = scan[key]
      }
    }
    return
  }

  # no question answered yes
  obs["line_kind"] = "other"
}

# Return 1 if every target of names is a special target (e.g., `.PHONY .SILENT`), 0 otherwise.
function parser_all_special(names,
                            words, n, k) { #locals
  n = split(names, words, " ")
  for (k = 1; k <= n; k++) {
    if (words[k] !~ SPECIAL_TARGETS_REGEX) {
      return 0
    }
  }
  return n > 0
}

# Return 1 if the command line cannot change a variable assigned with operator, 0 otherwise.
#
# override is 1 if the assignment has the override qualifier. The command line can still change
# the variable with += (GNU Make appends the value to it) and ?= (it is already set).
function parser_is_fixed(override, operator) {
  return (override && operator !~ /^[+?]=$/) ? 1 : 0
}

# Return the name of the variable of a define line, e.g., V in `override define V :=`, or "".
#
# Fill:
#   parts["override"]: 1 if override comes before define, 0 otherwise
#   parts["operator"]: the operator after the name ("" if none)
#   parts["comment"]:  the comment, from its # to the end of the line ("" if none)
function parser_define_name(line,
                            parts, #fill
                            rest, masked, k) { #locals
  rest = substr(line, parser_qualifiers(line, parts))
  parts["operator"] = ""
  parts["comment"] = ""
  if (rest !~ /^define[ \t]+[^ \t]/) {
    return ""
  }
  sub(/^define[ \t]+/, "", rest)
  masked = parser_mask(rest)
  k = index(masked, "#")
  if (k) {
    parts["comment"] = substr(rest, k)
    rest = substr(rest, 1, k - 1)
  }
  if (match(rest, /(:::=|::=|:=|\+=|\?=|!=|=)[ \t]*$/)) {
    parts["operator"] = substr(rest, RSTART, RLENGTH)
    sub(/[ \t]+$/, "", parts["operator"])
  }
  sub(/[ \t].*$/, "", rest)
  sub(/(:::=|::=|:=|\+=|\?=|!=|=)$/, "", rest) # an operator without a blank before it

  return rest
}

# The searches of the lexical layer [note: sec:lexical].
#
# The searches give a definitive answer to question 3. Searching for an assignment, however, also
# involves detecting a colon (e.g., :=, ::=), so the search gives in addition a guess for the
# answer to question 5: a rule, or a target-specific assignment. This guess can fail only if the
# line starts with a keyword (question 4). For example:
#
#   vpath %.c src:include
#   define t: V := 1
#
# are a directive and the define of t. So the guess is used only if question 4 says no
# [note: tab:questions].
#
# The searches run on the masked line, and the fields are cut from line. scan has the fields of
# obs that they find, and scan["line_kind"] is assignment, rule, target-specific or "".
function parser_scan(line,
                     scan, #fill
                     masked, first, op_end, rest, k, colon) { #locals
  split("", scan)
  scan["line_kind"] = ""
  masked = parser_mask(line)
  first = match(masked, /[#=:]/)
  if (!first) {
    return
  }
  if (substr(masked, first, 1) == "#") {
    scan["comment"] = substr(line, first)
    return
  }

  op_end = parser_operator_end(masked, first)
  if (op_end) {
    if (parser_scan_assignment(line, masked, first, op_end, scan)) {
      return
    }
    # Not an assignment. The first colon after the operator is the separating colon, unless
    # a # comes before it. E.g., `a b = c: d` is a rule with the targets a, b, = and c.
    rest = substr(masked, op_end + 1)
    k = match(rest, /[#:]/)
    if (!k || substr(rest, k, 1) == "#") {
      return
    }
    colon = op_end + k
  } else {
    colon = first
  }
  parser_scan_rule(line, masked, colon, scan)
}

# Return the position of the = of the operator at position p of masked, or 0 if there is none.
#
# An operator has at most three colons (:::=), as in GNU Make: `V ::::= 1` has no operator.
function parser_operator_end(masked, p,
                             q) { #locals
  if (substr(masked, p, 1) == "=") {
    return p
  }
  q = p # the end of the colons of the operator
  while (substr(masked, q + 1, 1) == ":" && q - p < 2) {
    q++
  }
  return substr(masked, q + 1, 1) == "=" ? q + 1 : 0
}

# Fill scan and return 1 if the line is an assignment whose operator ends at op_end, else 0.
function parser_scan_assignment(line, masked, p, op_end,
                                scan, #update
                                start, left, name_start, name, qualifiers) { #locals
  start = (substr(masked, p, 1) == "=" && p > 1 && substr(masked, p - 1, 1) ~ /[?+!]/) ? p - 1 : p
  # The left side holds the qualifiers, then the name, a single word. A reference is part of a
  # word, so the words are found on the masked line. The name is cut from line.
  left = substr(masked, 1, start - 1)
  name_start = parser_qualifiers(left, qualifiers)
  name = substr(left, name_start)
  sub(/[ \t]+$/, "", name)
  if (name == "" || name ~ /[ \t]/) {
    return 0
  }
  scan["line_kind"] = "assignment"
  scan["anchor_kind"] = "variable"
  scan["anchor_name"] = substr(line, name_start, length(name))
  scan["override"] = qualifiers["override"]
  scan["comment"] = parser_comment_after(line, masked, op_end, 0)
  scan["operator"] = substr(line, start, op_end - start + 1)
  scan["value"] = substr(line, op_end + 1, length(line) - op_end - length(scan["comment"]))
  sub(/^[ \t]+/, "", scan["value"])
  return 1
}

# Fill scan for a rule whose separating colon (:, :: or &:) starts at position colon of masked.
function parser_scan_rule(line, masked, colon,
                          scan, #update
                          colon_end, grouped, name, after, rest, hit, c) { #locals
  colon_end = colon
  while (substr(masked, colon_end + 1, 1) == ":") {
    colon_end++
  }
  # grouped (&:) only when & touches the colon, as in GNU Make: a b & : c has the target &
  grouped = colon > 1 && substr(masked, colon - 1, 1) == "&"
  name = substr(line, 1, colon - 1 - grouped)
  sub(/^[ \t]+/, "", name)
  sub(/[ \t]+$/, "", name)
  if (name == "") { # a rule without targets, e.g., `: dep` (see question 6 of parser_structure)
    scan["line_kind"] = "rule"
    scan["anchor_name"] = ""
    return
  }
  scan["line_kind"] = "rule"
  scan["anchor_kind"] = "target"
  scan["anchor_name"] = name
  scan["double"] = colon_end > colon
  scan["grouped"] = grouped
  after = colon_end + 1
  rest = substr(masked, after) # not inline in match(): misc/onetrue_awk_bug_20261123.awk
  hit = match(rest, /[#;=]/)
  if (!hit) {
    return
  }
  hit += after - 1
  c = substr(masked, hit, 1)
  if (c == "#") {
    scan["comment"] = substr(line, hit)
  } else if (c == "=") { # a target-specific assignment: after its operator, ; hides #
    scan["line_kind"] = "target-specific"
    scan["comment"] = parser_comment_after(line, masked, hit, 1)
  }
}

# Return the comment that follows position p in line, from its # to the end of the line, or "".
#
# The search runs on masked after p:
#   is_target_specific = 0  the first # starts the comment
#   is_target_specific = 1  the same, unless a ; comes first. Then there is no comment,
#                           because GNU Make puts everything after the ; into the value.
function parser_comment_after(line, masked, p, is_target_specific,
                              rest, k) { #locals
  rest = substr(masked, p + 1)
  k = match(rest, is_target_specific ? "[#;]" : "#")
  return (k && substr(rest, k, 1) == "#") ? substr(line, p + k) : ""
}

# Return the position after the qualifiers at the start of text.
#
# The qualifiers are export, unexport, override and private, in any order and any number, as in
# GNU Make (parse_var_assignment). text is the left side of an assignment or a define line. The
# position is after the blanks that follow the qualifiers, or 1 if there are none.
#
# Fill:
#   qualifiers["override"]: 1 if override is among them, 0 otherwise
function parser_qualifiers(text,
                           qualifiers, #fill
                           len) { #locals
  split("", qualifiers)
  sub(/[ \t]+$/, "", text) # a last word followed only by blanks is not a qualifier
  match(text, /^[ \t]*((export|unexport|override|private)[ \t]+)*/)
  len = RLENGTH
  qualifiers["override"] = (" " substr(text, 1, len)) ~ /[ \t]override[ \t]/
  return len + 1
}

# Mask line [note: sec:lexical]: return it with its references and escape pairs replaced by _.
#
# The result has the same length as line. The replaced parts are:
#   $(...) ${...}   a reference, up to its matching bracket
#   $c              a one-character reference
#   \\ \# \: \;     an escape pair
# See the examples in test_parser_mask (test/unit/test_parser.awk).
function parser_mask(line,
                     n, pieces, k, piece, len, j, c, depth, opening, closing, skip, out) { #locals
  if (!index(line, "$") && !index(line, "\\")) {
    return line # nothing to mask (the usual case)
  }
  # The line is split at each $ once, and the pieces are read in order: piece k (k > 1) starts
  # just after the (k-1)-th $. The one true awk and wak count UTF-8 characters without an index,
  # so their substr walks the string from its start: reading the line from each $ would take
  # quadratic time on a long line.
  n = split(line, pieces, "$")
  out = parser_mask_escapes(pieces[1])
  depth = 0 # the depth of the reference being read, 0 outside a reference
  skip = 0  # 1 if the $ before the current piece is the c of a $c
  for (k = 2; k <= n; k++) {
    piece = pieces[k]
    if (skip) { # its $ is already masked
      skip = 0
      out = out parser_mask_escapes(piece)
      continue
    }
    if (!depth) {
      c = substr(piece, 1, 1)
      if (c != "(" && c != "{") { # $c, or a $ at the end of the line
        if (piece != "") {
          out = out "__" parser_mask_escapes(substr(piece, 2))
        } else if (k < n) {
          out = out "__" # $$
          skip = 1
        } else {
          out = out "$"
        }
        continue
      }
      opening = c
      closing = c == "(" ? ")" : "}"
    }
    out = out "_" # the $ that starts the reference, or a $ inside it
    # the piece up to the bracket that closes the reference, if it is in the piece
    len = length(piece)
    for (j = 1; j <= len; j++) {
      c = substr(piece, j, 1)
      if (c == opening) {
        depth++
      } else if (c == closing) {
        depth--
        if (depth == 0) {
          break
        }
      }
    }
    if (j <= len) {
      out = out repeated_string("_", j) parser_mask_escapes(substr(piece, j + 1))
    } else {
      out = out repeated_string("_", len) # not closed yet (or ever: masked to the end)
    }
  }
  return out
}

# Return text, which has no $, with its escape pairs (\\ \# \: \;) replaced by __.
function parser_mask_escapes(text) {
  gsub(/\\[\\#:;]/, "__", text)
  return text
}

# Set the initial state [note: eq:x0] and memory [note: eq:memory0].
#
# prefix is p_0, the RECIPEPREFIX option: one character, a tab by default (see opt_process).
#
# Fill:
#   state["r"]:           r_i, 1 if a rule is open
#   state["d"]:           d_i, 1 if a doc is pending
#   state["s"]:           s_i, 1 if a section is pending
#   state["p"]:           p_i, the recipe prefix
#   memory["doc", k]:     the lines of D_i, k = 1..memory["dn"]
#   memory["dn"]:         the number of lines of D_i
#   memory["doc_tag"]:    the tag of the first line of D_i ("" if D_i is empty)
#   memory["section", k]: the lines of S_i, k = 1..memory["sn"]
#   memory["sn"]:         the number of lines of S_i
function parser_init(prefix,
                     state, memory) { #fill
  split("", state)
  state["r"] = 0
  state["d"] = 0
  state["s"] = 0
  state["p"] = prefix
  split("", memory)
  memory["dn"] = 0
  memory["doc_tag"] = ""
  memory["sn"] = 0
}

# Reset the state and the memory at the first line of a file [note: eq:reset].
function parser_file_start(state, memory) { #update
  state["r"] = 0
  state["d"] = 0
  memory["dn"] = 0
}

# Fill obs with O_i = obs(L_i), the observations of a line [note: tab:obs].
#
# They depend only on the line, not on the state or the memory. Every field is set for every
# line. A field that has no value for a given line is set to "". See the examples in
# test/parser.spec.
#
# Fill:
#   obs["line_kind"]:   the kind of the line as if no rule were open: assignment, rule,
#                       special rule, neutral, banner, section, doc or other
#   obs["anchor_kind"]: target or variable for an assignment or a rule line
#   obs["anchor_name"]: the stripped name of the anchor
#   obs["comment"]:     the comment after the anchor, from its # to the end of the line
#   obs["override"]:    for an assignment, 1 if the override qualifier is present, 0 otherwise
#   obs["fixed"]:       for an assignment of a variable, see parser_is_fixed
#   obs["operator"]:    for an assignment, its operator (=, :=, ::=, :::=, +=, ?= or !=)
#   obs["value"]:       for an assignment, the value without its leading blanks and comment
#   obs["double"]:      for a rule, 1 for a double-colon rule (::), 0 otherwise
#   obs["grouped"]:     for a rule, 1 for grouped targets (&:), 0 otherwise
#   obs["first_char"]:  the first character of the line ("" for an empty line)
#   obs["blank"]:       1 if the line is blank (empty, or only blanks), 0 otherwise
#   obs["inline"]:      1 if the line has an anchor and its comment starts with ## but not
#                       ##@ or ### (an inline doc), 0 otherwise
#   obs["inline_doc"]:  that comment without its tag and the one blank after it
#   obs["text"]:        for a doc or section line, the line without its leading blanks, its
#                       tag and the one blank after it
#   obs["tag"]:         the tag of a doc line or of the inline doc: ##, ##! or ##%
#   obs["prefix"]:      the prefix that the line assigns to .RECIPEPREFIX
function parser_observe(line,
                        obs) { #fill
  split("", obs)
  obs["line_kind"] = ""
  obs["anchor_kind"] = ""
  obs["anchor_name"] = ""
  obs["comment"] = ""
  obs["override"] = ""
  obs["fixed"] = ""
  obs["operator"] = ""
  obs["value"] = ""
  obs["double"] = ""
  obs["grouped"] = ""
  obs["first_char"] = ""
  obs["blank"] = ""
  obs["inline"] = ""
  obs["inline_doc"] = ""
  obs["text"] = ""
  obs["tag"] = ""
  obs["prefix"] = ""

  parser_structure(line, obs)
  obs["first_char"] = substr(line, 1, 1)
  obs["blank"] = line ~ /^[ \t]*$/
  obs["inline"] = \
    obs["anchor_kind"] != "" &&
    obs["comment"] ~ /^##/ &&
    obs["comment"] !~ /^(##@|###)/

  if (obs["line_kind"] == "doc") {
    obs["text"] = line
    sub(/^[ \t]+/, "", obs["text"])
    obs["tag"] = parser_get_doc_tag(obs["text"])
    sub(TAG_REGEX, "", obs["text"])
    sub(/^[ \t]/, "", obs["text"])                 # the one blank after the tag
  } else if (obs["line_kind"] == "section") {
    obs["text"] = line
    sub(/^[ \t]*##@/, "", obs["text"])
    sub(/^[ \t]/, "", obs["text"])                 # the one blank after the tag
  } else if (obs["inline"]) {
    obs["inline_doc"] = obs["comment"]
    obs["tag"] = parser_get_doc_tag(obs["inline_doc"])
    sub(TAG_REGEX, "", obs["inline_doc"])
    sub(/^[ \t]/, "", obs["inline_doc"])           # the one blank after the tag
  }
  # obs["prefix"] is set only when the assignment to .RECIPEPREFIX is on the line itself.
  #   - A define is not followed, because its value is on the next lines: after
  #       define .RECIPEPREFIX
  #       >
  #       endef
  #     GNU Make uses the prefix >, and the parser keeps the previous one.
  #   - A target-specific assignment (t: .RECIPEPREFIX = >) does not change the prefix, as in
  #     GNU Make.
  if (obs["line_kind"] == "assignment" && obs["anchor_kind"] == "variable" &&
      obs["anchor_name"] == ".RECIPEPREFIX" && obs["operator"] != "") {
    obs["prefix"] = parser_new_prefix(obs["operator"], obs["value"])
  }
}

# Return O_i[prefix], the prefix set by an assignment to .RECIPEPREFIX [note: tab:obs].
#
# It comes from the operator and the value [note: sec:limits]. It is "" when the prefix does not
# change (or is not known), and a tab for an empty value.
#
# As GNU Make:
#   =              the first character of the value, as written (GNU Make does not expand it), e.g.,
#                  .RECIPEPREFIX = $a changes the prefix to $
#   :=, ::=, :::=  the first character of the value, when it does not start with a reference: a
#                  reference later in the value does not change it; a value that starts with $$ (an
#                  escaped $, not a reference) gives $
#   ?=             "": .RECIPEPREFIX is always defined (origin default), so nothing changes
#   +=             "", when .RECIPEPREFIX has a value: its first character does not change
#   \#             a value that starts with an escaped # gives #: GNU Make removes the backslash
#
# Unlike GNU Make (we return ""):
#   :=, ::=, :::=  with a reference at the start: GNU Make expands it (its value, possibly empty, is
#                  not known from the line)
#   !=             GNU Make runs the command (its output is not known from the line)
#   +=             when .RECIPEPREFIX is empty (the default), GNU Make takes the first character.
#                  Handling it would need the state of the parser, but by design, the observations
#                  depend only on the line.
function parser_new_prefix(operator, value) {
  if (operator == "+=" || operator == "?=" || operator == "!=") {
    return ""
  }
  if (operator ~ /^:+=$/ && substr(value, 1, 1) == "$") {
    return substr(value, 2, 1) == "$" ? "$" : ""
  }
  if (index(value, "\\#") == 1) {
    return "#"
  }
  return value == "" ? "\t" : substr(value, 1, 1)
}

# Return k_i, the kind of the line [note: eq:k].
function parser_kind(state, obs) {
  return (state["r"] && obs["first_char"] == state["p"]) ? "recipe" : obs["line_kind"]
}

# Return e_i, whether the line is an anchor that gets documented [note: eq:e].
function parser_documented(state, obs, k) {
  return (k == "rule" || k == "assignment") && (state["d"] || obs["inline"])
}

# Apply the state transition [note: eq:r, eq:d, eq:s, eq:p].
function parser_step(obs, k, e,
                     state) { #update
  if (k == "recipe" || k == "rule" || k == "special rule") { # [note: eq:r]
    state["r"] = 1
  } else if (k == "assignment" || k == "other") {
    state["r"] = 0
  }
  if (k == "doc") { # [note: eq:d]
    state["d"] = 1
  } else if (k == "recipe" || k == "banner" || k == "rule" || k == "assignment" ||
             k == "other" || (BLANK_ENDS_DOC && obs["blank"])) {
    state["d"] = 0
  }
  if (k == "section") { # [note: eq:s]
    state["s"] = 1
  } else if (e) {
    state["s"] = 0
  }
  if (k != "recipe" && obs["prefix"] != "") { # [note: eq:p]
    state["p"] = obs["prefix"]
  }
}

# Apply the memory transition [note: eq:D, eq:S].
function parser_carry(state, obs, k,
                      memory) { #update
  if (k == "doc") { # [note: eq:D]
    if (memory["dn"] == 0) {
      memory["doc_tag"] = obs["tag"] # the tag of a doc is the tag of its first line
    }
    memory["doc", ++memory["dn"]] = obs["text"]
  } else if (!state["d"]) {
    memory["dn"] = 0
  }
  if (k == "section") { # [note: eq:S]
    memory["section", ++memory["sn"]] = obs["text"]
  } else if (!state["s"]) {
    memory["sn"] = 0
  }
}

# Process the logical line L_i, given in line, in steps 2 to 5 [note: sec:overview].
#
# It starts at the physical line line_number of its file.
#
# Fill:
#   derived["k"] = k_i
#   derived["e"] = e_i
function parser_process(line, line_number,
                        state, memory, context, #update
                        obs, derived, #fill
                        k, e, targets) { #locals
  parser_observe(line, obs)
  k = parser_kind(state, obs)
  e = parser_documented(state, obs, k)
  targets = obs["anchor_kind"] == "target" ? parser_targets(obs) : ""
  parser_count_double_colon(obs, k, targets, context)
  if (e) {
    parser_record_anchor(obs, targets, state, memory, line_number, context)
  }
  parser_step(obs, k, e, state)
  parser_carry(state, obs, k, memory)
  derived["k"] = k
  derived["e"] = e
}

# Return the targets of obs, with each run of blanks as one space (as GNU Make reads them).
function parser_targets(obs,
                        targets) { #locals
  targets = obs["anchor_name"]
  gsub(/[ \t]+/, " ", targets)
  return targets
}

# Advance the counter of a double-colon target at each of its rules.
#
# Every rule of t:: counts (k_i = rule), documented or not, so that its Nth rule is t~N, as
# GNU Make numbers them, and the documented rules can have gaps. A target-specific assignment
# is not a rule and does not count. The counters are in context, across files. This is
# outside the model [note: sec:output].
function parser_count_double_colon(obs, k, targets,
                                   context, #update
                                   key) { #locals
  if (obs["double"] && k == "rule") {
    key = parser_double_colon_key(obs, targets)
    context[key] = array_get(context, key) + 1
  }
}

# Return the key in context of the counter of the double-colon target of obs (see parser_targets).
function parser_double_colon_key(obs, targets) {
  return "dc" SUBSEP targets (obs["grouped"] ? "&" : "")
}

# Record a documented anchor (e_i = 1) as the next record A_n of ANCHORS [note: eq:record].
#
# The file and line of the record go to context, for the warnings of parser_warn_redefinitions.
#
# A target documented by a target-specific assignment keeps its plain name, and the number of
# rules of its double-colon target read so far goes to context. Whether the target has
# double-colon rules is known only after the last file, so parser_resolve_assignments gives the
# final name.
function parser_record_anchor(obs, targets, state, memory, line_number,
                              context, #update
                              kind, name, doc, tag, assignment, before) { #locals
  kind = obs["anchor_kind"]
  name = kind == "target" ? parser_form_target_name(obs, targets, context) : obs["anchor_name"]
  assignment = ""
  if (kind == "target" && obs["line_kind"] == "assignment") {
    assignment = 1
    before = array_get(context, parser_double_colon_key(obs, targets)) + 0
  }
  if (state["d"]) {
    doc = parser_memory_lines(memory, "doc", memory["dn"])
    tag = memory["doc_tag"]
  } else {
    doc = obs["inline_doc"]
    tag = obs["tag"]
  }
  parser_add_anchor(kind, name, doc, tag, state["s"],
                    parser_memory_lines(memory, "section", memory["sn"]),
                    obs["fixed"], assignment)
  context["where", ANCHOR_COUNT] = array_get(context, "file") ":" line_number
  if (assignment != "") {
    context["before", ANCHOR_COUNT] = before
  }
}

# Finish parsing after the last file, with the final names and then the warnings.
function parser_finish(context) {
  parser_resolve_assignments(context)
  parser_warn_redefinitions(context)
}

# Give the targets documented by target-specific assignments their final names.
#
# This runs after the last file, because only then is it known whether a target has
# double-colon rules. For each record of a target-specific assignment
#   - if the target has double-colon rules, the record takes the name of the next rule (t~N),
#     or of the last rule if no rule follows
#   - otherwise, the record keeps the plain name t, as for a single-colon target
# The colon of the assignment does not matter, as in GNU Make.
#
# This is outside the model [note: sec:output].
function parser_resolve_assignments(context,
                                    k, fields, total, n) { #locals
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    if ((k, "assignment") in ANCHORS) {
      if (split(ANCHORS[k, "name"], fields, SUBSEP) == 1) {
        fields[2] = "" # a plain target (otherwise a grouped one)
      }
      total = array_get(context, "dc" SUBSEP fields[1] fields[2]) + 0
      if (total > 0) {
        n = context["before", k] + 1
        ANCHORS[k, "name"] = fields[1] SUBSEP fields[2] SUBSEP (n < total ? n : total)
      }
    }
  }
}

# Warn about each redefined doc, in file order.
#
# This runs after the last file, when the names are final (see parser_resolve_assignments). The
# warning gives the file and line of the later record, whose doc wins. This is outside the model
# [note: sec:output].
function parser_warn_redefinitions(context,
                                   k, key, seen) { #locals
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    key = ANCHORS[k, "kind"] SUBSEP ANCHORS[k, "name"]
    if (key in seen) {
      print_warning(context["where", k], sprintf("redefined docs of %s '%s'",
                    ANCHORS[k, "kind"], anchor_display_name(ANCHORS[k, "name"])))
    }
    seen[key] = 1
  }
}

# Return the lines memory[key, 1..n] joined with \n.
function parser_memory_lines(memory, key, n,
                             k, lines) { #locals
  lines = ""
  for (k = 1; k <= n; k++) {
    lines = k == 1 ? memory[key, k] : lines "\n" memory[key, k]
  }
  return lines
}

# Return the key of a documented target in ANCHORS.
#
# The key is
#   name                    for a plain target
#   name SUBSEP g SUBSEP n  for a grouped or a double-colon target
# with
#   name  the targets (see parser_targets)
#   g     & if the targets are grouped, "" otherwise
#   n     N for the Nth rule of a double-colon target (see parser_count_double_colon), "" otherwise
#         (a target-specific assignment gets it after the last file, see
#         parser_resolve_assignments)
# The fields keep a target named t~1 apart from the first rule of t::. anchor_display_name
# returns the name as displayed. This is outside the model [note: sec:output].
function parser_form_target_name(obs, targets, context,
                                 grouped, n) { #locals
  grouped = obs["grouped"] ? "&" : ""
  n = ""
  if (obs["double"] && obs["line_kind"] == "rule") {
    n = context[parser_double_colon_key(obs, targets)]
  }
  return (grouped != "" || n != "") ? targets SUBSEP grouped SUBSEP n : targets
}

# ---------------------------------------------------------------------------------------
# The input of the model: the logical lines, joined from the physical lines
# ---------------------------------------------------------------------------------------

# Empty the joiner, so that no line is being joined.
#
# At the first line of a file, this drops a line continued at the end of the previous file.
#
# Fill:
#   joiner["joining"]: 1 if the last physical line continues on the next one, 0 otherwise
#   joiner["pending"]: the text joined so far
#   joiner["start"]:   the number of the first physical line of the logical line
#   joiner["line"]:    the logical line, once it is complete
function parser_join_init(joiner) { #fill
  split("", joiner)
  joiner["joining"] = 0
  joiner["pending"] = ""
  joiner["start"] = 0
  joiner["line"] = ""
}

# Add a physical line (number line_number in its file) to the logical line being joined.
#
#   return 1  the logical line is complete: joiner["line"], which starts at the physical line
#             joiner["start"]
#   return 0  the line continues on the next one, because it ends with an odd number of
#             backslashes (recipe lines too). It is kept in joiner["pending"].
#
# A final \r is removed (CRLF line endings). A backslash, the newline and the blanks around
# them become one space, and a line of only blanks adds nothing, as GNU Make does outside
# recipes (it keeps them in a recipe line, whose text the parser does not use). E.g., called
# with each of the four physical lines
#   SRCS := a.c   \
#           b.c \
#       \
#           c.c
# it returns 0, 0, 0, then 1 with joiner["line"] = "SRCS := a.c b.c c.c" (joiner["pending"]
# is "SRCS := a.c", then "SRCS := a.c b.c" twice).
function parser_join(physical, line_number,
                     joiner, #update
                     stripped) { #locals
  sub(/\r$/, "", physical) # CRLF line endings
  if (!joiner["joining"]) {
    joiner["start"] = line_number
  }
  if (!has_odd_terminal_backslashes(physical)) {
    if (joiner["joining"]) {
      sub(/^[ \t]+/, "", physical)
      physical = joiner["pending"] " " physical
      joiner["joining"] = 0
    }
    joiner["line"] = physical
    return 1
  }
  physical = substr(physical, 1, length(physical) - 1)
  stripped = physical
  sub(/[ \t]+$/, "", stripped)
  if (joiner["joining"]) {
    sub(/^[ \t]+/, "", stripped)
    if (stripped != "") {
      joiner["pending"] = joiner["pending"] " " stripped
    }
  } else {
    # a recipe line of only its prefix (e.g., a tab, then the backslash) keeps the prefix
    joiner["pending"] = stripped == "" ? substr(physical, 1, 1) : stripped
    joiner["joining"] = 1
  }
  return 0
}

# Set FILES_PROCESSED to the input files.
#
# They are the operands of awk, or - (stdin) if there are none. It is called in END, because an
# empty file has no line to run the rule FNR == 1. An assignment operand never gets here,
# because opt_process rejects it.
function parser_list_files(k) { #locals
  FILES_PROCESSED = ""
  for (k = 1; k < ARGC; k++) {
    if (ARGV[k] != "") { # awk skips an empty operand
      FILES_PROCESSED = (FILES_PROCESSED == "" ? "" : FILES_PROCESSED " ") ARGV[k]
    }
  }
  if (FILES_PROCESSED == "") {
    FILES_PROCESSED = "-"
  }
}

# Step 1, at the first line of each file.
#
#   - remove a UTF-8 byte order mark (BOM) at the start of the line, as GNU Make does
#   - parse a line continued at the end of the previous file
#   - empty the joiner, and reset the state and the memory [note: eq:reset]
#
# stdin is named -. POSIX leaves FILENAME unspecified for it, and most awks set it to -.
FNR == 1 && INPUT_FORMAT == "MAKEFILE" {
  if (index($0, BOM) == 1) { # remove the BOM from the first physical line
    $0 = substr($0, length(BOM) + 1) # length and substr count it alike, as 3 bytes or 1 character
  }
  parser_file_end()
  parser_join_init(PARSER_JOINER)
  parser_file_start(PARSER_STATE, PARSER_MEMORY)
  PARSER_CONTEXT["file"] = FILENAME == "" ? "-" : FILENAME
}

INPUT_FORMAT == "MAKEFILE" {
  if (parser_join($0, FNR, PARSER_JOINER)) {
    parser_process(PARSER_JOINER["line"], PARSER_JOINER["start"],
                   PARSER_STATE, PARSER_MEMORY, PARSER_CONTEXT,
                   PARSER_OBS, PARSER_DERIVED)
  }
}

#### Rendering
# The documentation is displayed in two stages. render_prepare decides what is displayed and
# writes the DISPLAY records. render_documentation then lays them out in the output format.
# render_print_documentation runs both and prints the result.

# Fill DISPLAY from ANCHORS and HIDE_VARS, HIDE_DEPRECATED, SUB, DSUB.
function render_prepare(k, last, sections, section_ids) { #locals
  split("", last)

  for (k = 1; k <= ANCHOR_COUNT; k++) {
    last[ANCHORS[k, "kind"] SUBSEP ANCHORS[k, "name"]] = k
  }
  # last[key]  the index in ANCHORS of the last definition of the anchor

  render_place_sections(last, sections, section_ids)
  # Together (last, sections) give the following rule: the last definition of an anchor
  # decides whether it is displayed and a displayed anchor appears once:
  #   - at the position of its last definition, the targets first, then the variables
  #   - with the doc and tag of its last definition
  #   - with the section given to its last definition, if any

  render_add_anchor_kind("target", last, sections, section_ids)
  render_add_anchor_kind("variable", last, sections, section_ids)
}

# Add to DISPLAY the displayed anchors of kind, in the order of their last definition.
function render_add_anchor_kind(kind, last, sections, section_ids,
                                k, key) { #locals
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    key = ANCHORS[k, "kind"] SUBSEP ANCHORS[k, "name"]
    if (last[key] == k && ANCHORS[k, "kind"] == kind && render_is_displayed(k)) {
      render_add_display_record(k, key, sections, section_ids)
    }
  }
}

# Return 1 if the anchor of record k is displayed, 0 otherwise.
#
# HIDE_VARS and HIDE_DEPRECATED only hide anchors: the parsing and the warnings do not depend
# on them.
function render_is_displayed(k) {
  if (HIDE_VARS && ANCHORS[k, "kind"] == "variable") {
    return 0
  }

  if (HIDE_DEPRECATED && ANCHORS[k, "tag"] == "##%") {
    return 0
  }

  return 1
}

# Give each section to a displayed anchor, by the rule in Docs.
#
# Sections with no documented anchor between them are already merged by the parser. Only the
# last definition of an anchor takes a section: an earlier one is skipped, like a hidden anchor.
# last is as in render_prepare.
#
# Fill:
#   sections[key]:    the section displayed above the anchor
#   section_ids[key]: the number of that section, in the order of the Makefiles (from 1), the
#                     same for the target and the variable that it is displayed above
function render_place_sections(last,
                               sections, section_ids, #fill
                               k, key, kind, waiting, section, count) { #locals
  split("", sections)
  split("", section_ids)
  # waiting[kind]: 1 if the current section has not been given to an anchor of kind yet
  waiting["target"] = waiting["variable"] = 0
  count = 0
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    kind = ANCHORS[k, "kind"]
    if ((k, "section") in ANCHORS) {
      section = ANCHORS[k, "section"]
      count++
      waiting["target"] = waiting["variable"] = 1
    }

    key = kind SUBSEP ANCHORS[k, "name"]
    if (waiting[kind] && last[key] == k && render_is_displayed(k)) {
      sections[key] = section
      section_ids[key] = count
      waiting[kind] = 0
    }
  }
}

# Add the record of a displayed anchor to DISPLAY (see init_globals for its fields).
#
# k is its last definition in ANCHORS, and key is its key in sections and section_ids.
function render_add_display_record(k, key, sections, section_ids,
                                   name) { #locals
  name = anchor_display_name(ANCHORS[k, "name"])
  DISPLAY_COUNT++
  DISPLAY[DISPLAY_COUNT, "kind"] = ANCHORS[k, "kind"]
  DISPLAY[DISPLAY_COUNT, "name"] = render_display_name(name)
  DISPLAY[DISPLAY_COUNT, "tag"] = ANCHORS[k, "tag"]
  DISPLAY[DISPLAY_COUNT, "doc"] = render_apply_dsub(ANCHORS[k, "doc"], "D")
  if (key in sections) {
    DISPLAY[DISPLAY_COUNT, "section"] = render_apply_dsub(sections[key], "D")
    DISPLAY[DISPLAY_COUNT, "section_id"] = section_ids[key]
  }

  # "(fixed)": the command line cannot change the variable (see parser_is_fixed)
  DISPLAY[DISPLAY_COUNT, "label"] = DISPLAY[DISPLAY_COUNT, "name"]
  if (ANCHORS[k, "override"]) {
    DISPLAY[DISPLAY_COUNT, "label"] = DISPLAY[DISPLAY_COUNT, "label"] " (fixed)"
  }
  DISPLAY[DISPLAY_COUNT, "sub_row"] = (name in SUB_VALUES) ? name : ""
}

function render_display_name(anchor) {
  if (anchor in SUB_LABELS) {
    return SUB_LABELS[anchor]
  }
  return render_apply_dsub(anchor, "A")
}

# Return text after the DSUB substitutions whose parameter param is 1, in the order given.
function render_apply_dsub(text, param,
                           k, name) { #locals
  for (k = 1; k <= DSUB_COUNT; k++) {
    name = DSUB_NAMES[k]
    if (DSUB_PARAM[name, param]) {
      text = string_replace(name, DSUB_VALUES[name], text)
    }
  }
  return text
}

# Return the line made of character that frames the headers and ends the documentation.
#
# len_anchors is the width of the column of names.
function render_separator(character, len_anchors) {
  return repeated_string(character, max(len_anchors,
                                        max(length(HEADER_TARGETS),
                                            length(HEADER_VARIABLES))))
}

# Return string with the text of each region in backticks colored with color_code.
#
# The backticks are removed. With color_code "", only the backticks are removed (see
# render_doc_width).
function render_substitute_backticks(string, color_code,
                                     before_match, inside_match, after_match) { #locals
  # (gensub with a back-reference would do this in one call, but it is only in gawk)
  while (match(string, /`([^`]+)`/)) {
    before_match = substr(string, 1, RSTART - 1)
    inside_match = substr(string, RSTART + 1, RLENGTH - 2)
    after_match = substr(string, RSTART + RLENGTH)

    string = before_match fmt_color(inside_match, color_code) after_match
  }
  return string
}

# Return doc with its text in backticks colored, if COLOR_BACKTICKS_CODE is set.
function render_backticks(doc) {
  if (COLOR_BACKTICKS_CODE != "") {
    return render_substitute_backticks(doc, COLOR_BACKTICKS_CODE)
  }
  return doc
}

# Return the width of the last line of doc, as it is displayed.
#
# The backticks that render_backticks removes are not counted.
function render_doc_width(doc,
                          n, lines) { #locals
  if (COLOR_BACKTICKS_CODE != "") {
    doc = render_substitute_backticks(doc, "")
  }
  n = split(doc, lines, "\n")
  return n > 0 ? text_length(lines[n]) : 0
}

# Return the color code of an anchor, given by the tag of its doc.
function render_anchor_color(tag) {
  if (tag == "##!") {
    return COLOR_ATTENTION_CODE
  } else if (tag == "##%") {
    return COLOR_DEPRECATED_CODE
  }
  return COLOR_DEFAULT_CODE # ## (a doc starts with one of the three tags)
}

# Return the doc as it follows the column of names.
#
# len_anchors is the width of the column of names.
function render_doc(doc, len_anchors,
                    n, lines) { #locals
  # colored before the lines are indented: a span in backticks that continues on the next
  # line does not color the indentation
  doc = render_backticks(fmt_escape(doc))
  n = split(doc, lines, "\n")
  return spaces(OFFSET) join(lines, n, "\n" spaces(OFFSET + len_anchors))
}

# Return a section with the escapes of the output format and the colors of the text in backticks.
function render_section(section) {
  section = strip_trailing_blanks(section)
  return render_backticks(fmt_escape(section))
}

# Return the SUB values of an anchor after a column of names of width len_anchors.
function render_sub_values(sub_row, len_anchors, doc_width) {
  return render_sub_values_at(sub_row, len_anchors + OFFSET, doc_width)
}

# Return the SUB values of an anchor, which follow its doc, then a newline.
#
#   - The values are SUB_VALUES[sub_row], space-separated, and their parameters are in the
#     row sub_row of SUB_PARAM. The row "" has no values.
#   - The items are on one line (M=0) or one per line (M=1). They start on the next line (L=1),
#     or after the doc (L=0), where the doc starts if it is empty.
#   - doc_column is the column where the doc starts (0 for the DISPLAY format), and doc_width
#     is the width of the last line of the doc (see render_doc_width).
function render_sub_values_at(sub_row, doc_column, doc_width,
                              values, n, k, items, initial, prefix, separator, termination, #locals
                              start, column, delimiter) { #locals
  n = split(array_get(SUB_VALUES, sub_row), values, " ")
  if (SUB_PARAM[sub_row, "N"] >= 0) {
    n = min(n, SUB_PARAM[sub_row, "N"])
  }
  if (n == 0) {
    return "\n"
  }

  initial = SUB_PARAM[sub_row, "I"]
  prefix = SUB_PARAM[sub_row, "P"]
  separator = SUB_PARAM[sub_row, "S"]
  termination = SUB_PARAM[sub_row, "T"]

  # the items
  for (k = 1; k < n; k++) {
    items[k] = prefix values[k] separator
  }
  items[n] = prefix values[n] termination
  items[1] = initial items[1]
  for (k = 1; k <= n; k++) {
    items[k] = render_backticks(fmt_escape(items[k]))
  }

  # the layout: start is what comes before the first value, and column is where it starts
  if (SUB_PARAM[sub_row, "L"]) {
    start = "\n" spaces(doc_column)
    column = doc_column
  } else if (doc_width > 0) {
    start = " "
    column = doc_column + doc_width + 1
  } else {
    start = ""
    column = doc_column
  }
  if (SUB_PARAM[sub_row, "M"]) {
    delimiter = "\n" spaces(column + text_length(initial)) # aligned with the first value
  } else {
    delimiter = " "
  }
  return start join(items, n, delimiter) "\n"
}

# Return the text of one displayed anchor, as it appears in the documentation.
#
# len_anchors is the width of the column of names.
function render_anchor(k, len_anchors,
                       section, label, formatted_anchor, padding, output) { #locals
  output = ""
  if ((k, "section") in DISPLAY) { # (an empty section is a blank line)
    section = render_section(DISPLAY[k, "section"])
    output = fmt_color(section, COLOR_SECTION_CODE) "\n"
  }

  label = DISPLAY[k, "label"]
  formatted_anchor = fmt_escape(label)
  # The padding is measured on the label, because an HTML or LaTeX escape is longer than its
  # character. It is escaped too, because PADDING can be any character.
  padding = fmt_escape(repeated_string(PADDING, len_anchors - text_length(label)))
  formatted_anchor = fmt_color(formatted_anchor padding, render_anchor_color(DISPLAY[k, "tag"]))

  output = output formatted_anchor render_doc(DISPLAY[k, "doc"], len_anchors) \
           render_sub_values(DISPLAY[k, "sub_row"], len_anchors,
                             render_doc_width(DISPLAY[k, "doc"]))
  return strip_trailing_blanks(output)
}

# Return the documentation of the DISPLAY records in the output format.
function render_documentation(k, len_anchors, separator, targets, variables, body) { #locals
  len_anchors = 0
  for (k = 1; k <= DISPLAY_COUNT; k++) {
    len_anchors = max(len_anchors, text_length(DISPLAY[k, "label"]))
  }
  separator = render_separator("-", len_anchors)

  targets = render_block("target", HEADER_TARGETS, separator, len_anchors)
  variables = render_block("variable", HEADER_VARIABLES, separator, len_anchors)

  body = targets
  if (targets != "" && variables != "") {
    body = body "\n"
  }

  body = body variables
  if (body != "") {
    body = body separator "\n"
  }

  return fmt_document(body)
}

# Return the anchors of kind under header, between two separators, or "" if there are none.
#
# len_anchors is the width of the column of names.
function render_block(kind, header, separator, len_anchors,
                      k, block) { #locals
  block = ""
  for (k = 1; k <= DISPLAY_COUNT; k++) {
    if (DISPLAY[k, "kind"] == kind) {
      block = block render_anchor(k, len_anchors)
    }
  }
  return block == "" ? "" : separator "\n" header "\n" separator "\n" block
}

# Print the documentation on stdout, after a warning on stderr if nothing is displayed.
function render_print_documentation(document) { #locals
  render_prepare()
  document = render_documentation()
  if (DISPLAY_COUNT == 0 && ANCHOR_COUNT > 0) {
    print_warning("", "all documented targets/variables are hidden in " FILES_PROCESSED)
  }
  printf("%s", document)
}

# Print DISPLAY in the DISPLAY format, after a warning on stderr if nothing is displayed.
#
# Format: the syntax of the RECORDS format (see Records), with the header
#   format    makefile-doc-display DISPLAY_VERSION
#   files     FILES_PROCESSED
# and a block for each displayed anchor, in the order of the display (the targets, then the
# variables):
#   kind      target or variable
#   name      the text of the column of names (DISPLAY label)
#   tag       default, attention or deprecated (the tag ##, ##! or ##%)
#   section_id the number of the section that the anchor falls under: the section_id of the
#             last section above it in the list of its kind, 0 if none (the targets and the
#             variables of a section have the same number)
#   doc       one key per line of the column of docs, with the SUB values, at least one
#   section   one key per line of the section above the anchor, only if there is one
#
# The text is ready to display: HIDE_VARS, HIDE_DEPRECATED, SUB, DSUB and the placement of the
# sections are applied. The lines of a doc keep the blanks that align them, counted from the
# start of the column of docs. The text has no escapes and keeps its backticks, and PADDING,
# OFFSET and the colors are ignored.
function render_print_display(k, current) { #locals
  render_prepare()
  if (DISPLAY_COUNT == 0 && ANCHOR_COUNT > 0) {
    print_warning("", "all documented targets/variables are hidden in " FILES_PROCESSED)
  }
  printf("format:makefile-doc-display %d\nfiles:%s\n", DISPLAY_VERSION, FILES_PROCESSED)
  # current[kind]: the section_id of the last section in the list of kind so far
  current["target"] = current["variable"] = 0
  for (k = 1; k <= DISPLAY_COUNT; k++) {
    if ((k, "section_id") in DISPLAY) {
      current[DISPLAY[k, "kind"]] = DISPLAY[k, "section_id"]
    }
    printf("\n%s", render_display_block(k, current[DISPLAY[k, "kind"]]))
  }
}

# Return the record k of DISPLAY, under the section numbered section_id, as a block of the
# DISPLAY format.
function render_display_block(k, section_id,
                              doc, block) { #locals
  doc = DISPLAY[k, "doc"] render_sub_values_at(DISPLAY[k, "sub_row"], 0,
                                               render_doc_width(DISPLAY[k, "doc"]))
  doc = strip_trailing_blanks(substr(doc, 1, length(doc) - 1)) # without the last newline

  block = "kind:" DISPLAY[k, "kind"] "\n" "name:" DISPLAY[k, "label"] "\n" \
          "tag:" render_display_tag(DISPLAY[k, "tag"]) "\n" "section_id:" section_id "\n" \
          records_lines("doc", doc)
  if ((k, "section") in DISPLAY) {
    block = block records_lines("section", strip_trailing_blanks(DISPLAY[k, "section"]))
  }
  return block
}

# Return the meaning of a tag: default (##), attention (##!) or deprecated (##%).
function render_display_tag(tag) {
  if (tag == "##!") {
    return "attention"
  } else if (tag == "##%") {
    return "deprecated"
  }
  return "default"
}

#### Records
# OUTPUT_FORMAT=RECORDS prints the interface (see init_globals) as text, and INPUT_FORMAT=RECORDS
# reads that text instead of Makefiles.
#
# Format: blocks separated by a blank line, with one KEY:VALUE per line (the value is the rest of
# the line after the first colon).
#
# The first block is the header:
#   format    makefile-doc RECORDS_VERSION
#   files     FILES_PROCESSED
#
# Each record of ANCHORS follows, in order, as a block:
#   kind       target or variable
#   name       the name, without the fields of parser_form_target_name
#   grouped    1, only for grouped targets
#   rule       N, only for the Nth rule of a double-colon target
#   assignment 1, only for a target documented by a target-specific assignment
#   tag        ##, ##! or ##%
#   override   1, only for variables that the command line cannot change (0 if the key is missing)
#   doc        one key per line of the doc, at least one
#   section    one key per line of the section, only if there is a section
#
# Writing: the options of the display (HIDE_VARS, HIDE_DEPRECATED, SUB, DSUB, PADDING, OFFSET and
# the colors) are ignored, so the records hold every anchor, as parsed.
#
# Reading:
#   - Each file starts with a header.
#   - RS is "" (the paragraph mode of POSIX awk), so a record of awk is a block.
#   - A line that ends with a CR is an error: with CRLF line endings, the blank lines are not
#     empty, so the blocks would not be separated.
#   - A key that is not known is ignored, and so is a block whose kind is not target or variable.
#   - Grouped, rule or assignment on a variable, and override on a target, are errors.
#   - Files and doc are required (doc can be empty), and the blanks around a name are ignored.
#   - An invalid block is an error: makefile-doc stops without output (exit status 1).
#   - The warnings about the Makefiles are not repeated: they were printed with the records.

# Print the interface in the RECORDS format.
function records_print(k) { #locals
  printf("format:makefile-doc %d\nfiles:%s\n", RECORDS_VERSION, FILES_PROCESSED)
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    printf("\n%s", records_anchor(k))
  }
}

# Return the record k of ANCHORS as a block.
function records_anchor(k,
                        fields, block) { #locals
  if (split(ANCHORS[k, "name"], fields, SUBSEP) == 1) {
    fields[2] = fields[3] = "" # a plain target or a variable (see parser_form_target_name)
  }

  block = "kind:" ANCHORS[k, "kind"] "\n" "name:" fields[1] "\n"
  if (fields[2] != "") { block = block "grouped:1\n" }
  if (fields[3] != "") { block = block "rule:" fields[3] "\n" }
  if ((k, "assignment") in ANCHORS) { block = block "assignment:1\n" }

  block = block "tag:" ANCHORS[k, "tag"] "\n"
  if (ANCHORS[k, "override"]) {
    block = block "override:1\n"
  }

  block = block records_lines("doc", ANCHORS[k, "doc"])
  if ((k, "section") in ANCHORS) {
    block = block records_lines("section", ANCHORS[k, "section"])
  }

  return block
}

# Return a line key:line for each line of text, or key: if text is "".
function records_lines(key, text,
                       lines, n, k, result) { #locals
  n = split(text, lines, "\n")
  if (n == 0) {
    return key ":\n"
  }

  result = ""
  for (k = 1; k <= n; k++) {
    result = result key ":" lines[k] "\n"
  }

  return result
}

# Report an invalid block of the RECORDS input, with its number in the file, and stop.
function records_error(message) {
  printf("%s:%s: error: block %d: %s\n", PROGRAM, FILENAME == "" ? "-" : FILENAME, FNR,
         message) > STDERR
  ABORT = 1
  exit 1
}

# Split block, a block of the RECORDS input, into its keys.
#
# Only doc and section can be repeated: their lines are joined by \n.
#
# Fill:
#   values[key]  the value of key
function records_split(block,
                       values, #fill
                       lines, n, k, colon, key, value) { #locals
  split("", values)
  n = split(block, lines, "\n")
  for (k = 1; k <= n; k++) {
    if (lines[k] ~ /\r$/) {
      records_error("CRLF line endings are not supported (remove the CRs, e.g., with tr -d '\\r')")
    }
    if (lines[k] == "") {
      continue # the final newline, which BusyBox awk keeps in the last block
    }

    colon = index(lines[k], ":")
    if (colon == 0) {
      records_error(sprintf("'%s' should be KEY:VALUE", lines[k]))
    }

    key = substr(lines[k], 1, colon - 1)
    value = substr(lines[k], colon + 1)
    if (!(key in values)) {
      values[key] = value
    } else if (key == "doc" || key == "section") {
      values[key] = values[key] "\n" value
    } else {
      records_error(sprintf("%s is given more than once", key))
    }
  }
}

# Read the header of a RECORDS file: check its format, and add its files to FILES_PROCESSED.
function records_read_header(block,
                             values) { #locals
  records_split(block, values)

  if (array_get(values, "format") != "makefile-doc " RECORDS_VERSION) {
    records_error(sprintf("the header should have format:makefile-doc %d", RECORDS_VERSION))
  }
  if (strip_blanks(array_get(values, "files")) == "") {
    records_error("files is missing or empty")
  }

  FILES_PROCESSED = (FILES_PROCESSED == "" ? "" : FILES_PROCESSED " ") array_get(values, "files")
}

# Read a record of the RECORDS input as the next record of ANCHORS.
#
# The name gets back the fields of parser_form_target_name from grouped and rule.
function records_read_anchor(block,
                             values, kind, name, grouped, rule) { #locals
  records_split(block, values)

  if (!("kind" in values)) {
    records_error("kind is missing")
  }
  kind = values["kind"]
  if (kind != "target" && kind != "variable") {
    return # a kind of a newer version
  }
  if (kind == "variable" && ("grouped" in values)) {
    records_error("grouped is only for targets")
  }
  if (kind == "variable" && ("rule" in values)) {
    records_error("rule is only for targets")
  }
  if (kind == "variable" && ("assignment" in values)) {
    records_error("assignment is only for targets")
  }
  if (kind == "target" && ("override" in values)) {
    records_error("override is only for variables")
  }

  name = strip_blanks(array_get(values, "name"))
  grouped = array_get(values, "grouped")
  rule = array_get(values, "rule")
  if (name == "") {
    records_error("name is missing or empty")
  }
  if (!is_one_of(array_get(values, "tag"), "## ##! ##%")) {
    records_error("tag should be ##, ##! or ##%")
  }
  if (!("doc" in values)) {
    records_error("doc is missing")
  }
  if (grouped != "" && !is_bool(grouped)) {
    records_error("grouped should be 0 or 1")
  }
  if (rule != "" && rule !~ /^[1-9][0-9]*$/) {
    records_error("rule should be a positive integer")
  }
  if (("override" in values) && !is_bool(values["override"])) {
    records_error("override should be 0 or 1")
  }
  if (("assignment" in values) && !is_bool(values["assignment"])) {
    records_error("assignment should be 0 or 1")
  }

  if (grouped == "1" || rule != "") {
    name = name SUBSEP (grouped == "1" ? "&" : "") SUBSEP rule
  }
  parser_add_anchor(kind, name,
                    array_get(values, "doc"), values["tag"],
                    ("section" in values), array_get(values, "section"),
                    array_get(values, "override") == "1",
                    array_get(values, "assignment") == "1" ? 1 : "")
}

# Read a block of the RECORDS input: the header of a file, or a record.
INPUT_FORMAT == "RECORDS" {
  if (FNR == 1) {
    records_read_header($0)
  } else {
    records_read_anchor($0)
  }
}

#### Flow
# BEGIN: the initialization and the options; END: the rendering or the records (or the help).

# Initialize the global variables and, unless LIBRARY is 1 (see README.md), process the options.
BEGIN {
  init_globals()
  if (!LIBRARY) {
    if (opt_process() > 0) {
      ABORT = 1
      exit 1
    }
    fmt_init()
    parser_init(RECIPEPREFIX, PARSER_STATE, PARSER_MEMORY)
    if (INPUT_FORMAT == "RECORDS") {
      RS = "" # a record of awk is a block (see Records)
    }
  }
}

# Display the documentation or print the records, or print the help.
#
# END runs even after an exit in BEGIN, so it does nothing when BEGIN failed.
END {
  if (ABORT) {
    exit ABORT
  }

  if (!LIBRARY) {
    # Without a Makefile, awk reads stdin. If stdin is empty, e.g., < /dev/null or Ctrl-D in
    # a terminal, print the help.
    if (ARGC == 1 && NR == 0) {
      opt_print_help()
      exit 1
    }

    if (INPUT_FORMAT == "MAKEFILE") {
      parser_file_end()
      parser_finish(PARSER_CONTEXT)
      parser_list_files()
    }
    if (ANCHOR_COUNT == 0) { # FILES_PROCESSED is "" only for records without a header
      print_warning("", "no documented targets/variables in " \
                        (FILES_PROCESSED != "" ? FILES_PROCESSED : "the records"))
    }

    if (OUTPUT_FORMAT == "RECORDS") {
      records_print()
    } else if (OUTPUT_FORMAT == "DISPLAY") {
      render_print_display()
    } else {
      render_print_documentation()
    }
  }
}

### makefile-doc.awk ends here
