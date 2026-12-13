# Check the section Options of the script: opt_process (the defaults of the options, and
# the report of the invalid ones, without exiting: BEGIN exits when opt_process returns a
# number other than 0), and SUBST (opt_process_subst and its helpers).

# as if no option was given with -v
function clear_options() {
  INPUT_FORMAT = OUTPUT_FORMAT = HIDE_VARS = PADDING = HIDE_DEPRECATED = OFFSET = COLOR = ""
  RECIPEPREFIX = SUBST = PALETTE = BLANK_ENDS_DOC = ""
  COLOR_DEFAULT = COLOR_ATTENTION = COLOR_DEPRECATED = COLOR_SECTION = COLOR_BACKTICKS = ""
}

function test_process_options_defaults() {
  init_globals()
  clear_options()
  check("opt_process: no option, no invalid option", opt_process(), 0)
  check("opt_process: the defaults",
        INPUT_FORMAT " " OUTPUT_FORMAT " " HIDE_VARS " " HIDE_DEPRECATED " " OFFSET \
        " [" PADDING "]", "MAKEFILE ANSI 0 0 3 [ ]")
  check("opt_process: the default recipe prefix is a tab", RECIPEPREFIX, "\t")
  check("opt_process: BLANK_ENDS_DOC is 0 by default", BLANK_ENDS_DOC, 0)
  clear_options()
  init_globals()
}

function test_process_options_errors() {
  init_globals()
  clear_options()
  INPUT_FORMAT = "json"
  OUTPUT_FORMAT = "html latex" # two valid words (#205)
  HIDE_VARS = 2
  PADDING = "ab"
  OFFSET = -1
  check("opt_process: returns the number of invalid options", opt_process(), 5)
  check("opt_process: reports every invalid option",
        stderr_text(),
        "makefile-doc: error: INPUT_FORMAT should be MAKEFILE or ANCHOR_RECORDS\n" \
        "makefile-doc: error: OUTPUT_FORMAT should be ANSI, HTML, LATEX, DISPLAY_RECORDS or " \
        "ANCHOR_RECORDS\n" \
        "makefile-doc: error: HIDE_VARS should be 0 or 1\n" \
        "makefile-doc: error: PADDING should have length 1\n" \
        "makefile-doc: error: OFFSET should be a non-negative integer\n")
  check("opt_process: does not stop the script (BEGIN does)", ABORT, 0)
  clear_options()
  init_globals()
}

function test_opt_split_into_items(items, n) { #locals
  n = opt_split_into_items("a:1;b:2\\;3; \t;;c:", items)
  check("opt_split_into_items: empty items are skipped", n, 3)
  check("opt_split_into_items: an escaped ; is part of an item", items[2], "b:2;3")
  check("opt_split_into_items: the items in order", items[1] " " items[3], "a:1 c:")
  check("opt_split_into_items: an empty spec has no items", opt_split_into_items("", items), 0)
}

function test_process_subst() {
  init_globals()
  opt_process_subst("$(S):cd b\\; cmake ..;; \t;tv $(T) :x:y  ")
  check("opt_process_subst: empty items are skipped", SUBST_COUNT, 2)
  check("opt_process_subst: an escaped ; is part of the value", SUBST_VALUES[1], "cd b; cmake ..")
  check("opt_process_subst: the default scope", SUBST_SCOPES[1], "tvd")
  check("opt_process_subst: a scope, blanks around NAME",
        SUBST_NAMES[2] " " SUBST_SCOPES[2], "$(T) tv")
  check("opt_process_subst: the value is the rest after the colon, its blanks kept",
        "[" SUBST_VALUES[2] "]", "[x:y  ]")
  check("opt_process_subst: no error", OPTION_ERRORS, 0)
}

function test_opt_add_subst_errors() {
  init_globals()
  opt_add_subst("x")
  opt_add_subst("dx$(X):v")
  opt_add_subst("$(X:v")
  opt_add_subst("$(X) v")
  opt_add_subst("t$(X):a\nb")
  check("opt_add_subst: the errors",
        stderr_text(),
        "makefile-doc: error: SUBST: 'x' should be [SCOPE]NAME:VALUE\n" \
        "makefile-doc: error: SUBST: 'dx$(X):v' has an invalid scope " \
        "(use the letters t, v and d)\n" \
        "makefile-doc: error: SUBST: '$(X:v' should have a reference as NAME, e.g., $(X)\n" \
        "makefile-doc: error: SUBST: '$(X) v' should be [SCOPE]NAME:VALUE\n" \
        "makefile-doc: error: SUBST: the value of $(X) has a newline, " \
        "which is only for the scope d\n")
  check("opt_add_subst: an invalid item is not kept", SUBST_COUNT, 0)

  opt_add_subst("d$(X):a\nb")
  check("opt_add_subst: a newline in the scope d", SUBST_VALUES[1], "a\nb")
  init_globals()
}

function test_opt_add_subst_repeated() {
  init_globals()
  opt_add_subst("t$(X):a")
  opt_add_subst("vd$(X):b")
  check("opt_add_subst: a reference once for each scope letter",
        SUBST_COUNT " " OPTION_ERRORS, "2 0")
  opt_add_subst("$(X):c")
  check("opt_add_subst: a reference given twice for a scope letter",
        stderr_text(), "makefile-doc: error: SUBST: $(X) is given more than once for the scope t\n")
  init_globals()
}

function test_opt_add_subst_longest_first() {
  init_globals()
  opt_add_subst("$(X):a")
  opt_add_subst("$(f $(X)):b")
  opt_add_subst("$(Y):c")
  check("opt_add_subst: longest NAME first, in the order given for equal lengths",
        SUBST_NAMES[1] " " SUBST_VALUES[1] ", " SUBST_NAMES[2] " " SUBST_VALUES[2] ", " \
        SUBST_NAMES[3] " " SUBST_VALUES[3], "$(f $(X)) b, $(X) a, $(Y) c")
}

function test_opt_reference_length() {
  check("opt_reference_length: $(...)", opt_reference_length("$(X)Y"), 4)
  check("opt_reference_length: ${...}", opt_reference_length("${X}Y"), 4)
  check("opt_reference_length: $c", opt_reference_length("$XY"), 2)
  check("opt_reference_length: a colon inside", opt_reference_length("$(S:.c=.o):v"), 10)
  check("opt_reference_length: nested", opt_reference_length("$(a $(b)):v"), 9)
  check("opt_reference_length: only its own brackets", opt_reference_length("${a ( b}"), 8)
  check("opt_reference_length: not closed", opt_reference_length("$(a $(b)"), 0)
  check("opt_reference_length: $$ is not a reference", opt_reference_length("$$(X)"), 0)
  check("opt_reference_length: a $ alone", opt_reference_length("$ X"), 0)
  check("opt_reference_length: no $", opt_reference_length("X"), 0)
}

BEGIN {
  test_process_options_defaults()
  test_process_options_errors()
  test_opt_split_into_items()
  test_process_subst()
  test_opt_add_subst_errors()
  test_opt_add_subst_repeated()
  test_opt_add_subst_longest_first()
  test_opt_reference_length()
  done()
}
