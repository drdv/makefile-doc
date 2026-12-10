# Check the section Options of the script: opt_process (the defaults of the options, and
# the report of the invalid ones, without exiting: BEGIN exits when opt_process returns a
# number other than 0), and SUB and DSUB (opt_process_sub, opt_process_dsub and their helpers).

# as if no option was given with -v
function clear_options() {
  INPUT_FORMAT = OUTPUT_FORMAT = HIDE_VARS = PADDING = HIDE_DEPRECATED = OFFSET = COLOR = ""
  RECIPEPREFIX = SUB = DSUB = PALETTE = BLANK_ENDS_DOC = ""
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
        "makefile-doc: error: INPUT_FORMAT should be MAKEFILE or RECORDS\n" \
        "makefile-doc: error: OUTPUT_FORMAT should be ANSI, HTML, LATEX, DISPLAY or RECORDS\n" \
        "makefile-doc: error: HIDE_VARS should be 0 or 1\n" \
        "makefile-doc: error: PADDING should have length 1\n" \
        "makefile-doc: error: OFFSET should be a non-negative integer\n")
  check("opt_process: does not stop the script (BEGIN does)", ABORT, 0)
  clear_options()
  init_globals()
}

function test_process_substitutions_with_labels() {
  init_globals()
  opt_process_sub("<L:1,M:0>NAME:LABEL:v1 v2;target:target_renamed:three items here")
  check("opt_process_sub: number of labels", array_length(SUB_LABELS), 2)
  check("opt_process_sub: number of values", array_length(SUB_VALUES), 2)
  check("opt_process_sub: params", SUB_PARAM["NAME", "L"] " " SUB_PARAM["NAME", "M"],
        "1 0")
  check("opt_process_sub: label", SUB_LABELS["NAME"], "LABEL")
  check("opt_process_sub: values", SUB_VALUES["NAME"], "v1 v2")
  check("opt_process_sub: no params (the defaults)",
        SUB_PARAM["target", "L"] " " SUB_PARAM["target", "M"] " " SUB_PARAM["target", "N"],
        "1 1 -1")
  check("opt_process_sub: label (2nd substitution)", SUB_LABELS["target"],
        "target_renamed")
  check("opt_process_sub: values (2nd substitution)", SUB_VALUES["target"],
        "three items here")
}

function test_process_substitutions_semicolon() {
  init_globals()
  opt_process_dsub("$(S):cd b\\; cmake ..;T:x")
  check("opt_process_dsub: an escaped ; is part of the value", DSUB_VALUES["$(S)"],
        "cd b; cmake ..")
  check("opt_process_dsub: an unescaped ; separates items",
        DSUB_NAMES[1] " " DSUB_NAMES[2], "$(S) T")
}

function test_process_substitutions_empty_parts() {
  init_globals()
  opt_process_sub("T1:;T2:L2:;T3:V31 V32")
  check_true("opt_process_sub: a row of params for each substitution",
             ("T1", "L") in SUB_PARAM && ("T2", "L") in SUB_PARAM && ("T3", "L") in SUB_PARAM)
  check("opt_process_sub: number of labels", array_length(SUB_LABELS), 1)
  check("opt_process_sub: number of values", array_length(SUB_VALUES), 3)
  check_true("opt_process_sub: NAME: has no label", !("T1" in SUB_LABELS))
  check("opt_process_sub: NAME: has empty values", SUB_VALUES["T1"], "")
  check("opt_process_sub: NAME:LABEL: has a label", SUB_LABELS["T2"], "L2")
  check("opt_process_sub: NAME:LABEL: has empty values", SUB_VALUES["T2"], "")
  check("opt_process_sub: NAME:VALUES", SUB_VALUES["T3"], "V31 V32")
}

function test_process_substitutions_empty_items() {
  init_globals()
  opt_process_dsub(";T1:a; \t;T2:b;")
  check("opt_process_dsub: empty items are skipped", DSUB_COUNT, 2)
  check("opt_process_dsub: names stay in order", DSUB_NAMES[1] " " DSUB_NAMES[2], "T1 T2")
  check("opt_process_dsub: empty items are not errors", OPTION_ERRORS, 0)
}

function test_process_substitutions_invalid() {
  init_globals()
  opt_process_sub("T1")
  check("opt_process_sub: name only is an error",
        stderr_text(),
        "makefile-doc: error: SUB: 'T1' should be NAME:[[LABEL]:][VALUES]\n")
  check("opt_process_sub: name only is not kept", array_length(SUB_VALUES), 0)

  opt_process_dsub("T1")
  check("opt_process_dsub: name only is an error that names DSUB",
        stderr_text(),
        "makefile-doc: error: DSUB: 'T1' should be NAME:VALUE\n")

  opt_process_sub(":v")
  check("opt_process_sub: empty name is an error",
        stderr_text(),
        "makefile-doc: error: SUB: ':v' has an empty NAME\n")

  opt_process_sub(":v;T3:w")
  stderr_text()
  check("opt_process_sub: the valid items are kept", SUB_VALUES["T3"], "w")
  check("opt_process_sub: every invalid item is counted", OPTION_ERRORS, 4)
}

function test_opt_split_params(keys, values, n) { #locals
  init_globals()
  n = opt_split_params("SUB", "t", " L :0,S:\\,,P:x:y,,T:}", keys, values)
  check("opt_split_params: number of pairs (empty ones are skipped)", n, 4)
  check("opt_split_params: keys in order (blanks removed)", keys[1] keys[2] keys[3] keys[4],
        "LSPT")
  check("opt_split_params: value", values["L"], "0")
  check("opt_split_params: escaped comma", values["S"], ",")
  check("opt_split_params: only the first colon is a separator", values["P"], "x:y")
  check("opt_split_params: no parameters", opt_split_params("SUB", "t", "", keys, values), 0)
  n = opt_split_params("DSUB", "x", "D:0,Z:1,D:1", keys, values)
  check("opt_split_params: a repeated key is skipped", n " " values["D"], "2 0")
  check("opt_split_params: a repeated key is reported",
        stderr_text(), "makefile-doc: error: DSUB: parameter D of x is given more than once\n")
  init_globals()
}

function test_opt_split_into_items(items, n) { #locals
  n = opt_split_into_items("a:1;b:2\\;3; \t;;c:", items)
  check("opt_split_into_items: empty items are skipped", n, 3)
  check("opt_split_into_items: an escaped ; is part of an item", items[2], "b:2;3")
  check("opt_split_into_items: the items in order", items[1] " " items[3], "a:1 c:")
  check("opt_split_into_items: an empty spec has no items", opt_split_into_items("", items), 0)
}

function test_opt_split_item_into_parts(parts, r) { #locals
  r = opt_split_item_into_parts("<L:0> t :a:b", parts)
  check("opt_split_item_into_parts: an item with a colon is cut", r, 1)
  check("opt_split_item_into_parts: params", parts["params"], "L:0")
  check("opt_split_item_into_parts: the name without blanks", parts["name"], "t")
  check("opt_split_item_into_parts: the rest after the 1st colon", parts["rest"], "a:b")
  r = opt_split_item_into_parts("t:v", parts)
  check("opt_split_item_into_parts: without params", r " [" parts["params"] "]", "1 []")
  r = opt_split_item_into_parts(":v", parts)
  check("opt_split_item_into_parts: an empty name", r " [" parts["name"] "]", "1 []")
  r = opt_split_item_into_parts("t", parts)
  check("opt_split_item_into_parts: no colon", r, 0)
  r = opt_split_item_into_parts("<L:0>t", parts)
  check("opt_split_item_into_parts: a colon in the params only", r, 0)
  r = opt_split_item_into_parts(" \t<L:0>t:v  ", parts)
  check("opt_split_item_into_parts: blanks before the params are ignored",
        parts["params"] " " parts["name"], "L:0 t")
  check("opt_split_item_into_parts: blanks at the end are part of the rest", parts["rest"], "v  ")
  r = opt_split_item_into_parts("$(SRCS\\:.c=.o):x:a\\:b", parts)
  check("opt_split_item_into_parts: an escaped colon does not cut the item", r, 1)
  check("opt_split_item_into_parts: an escaped colon is a colon in the name", parts["name"],
        "$(SRCS:.c=.o)")
  check("opt_split_item_into_parts: an escaped colon in the rest is kept", parts["rest"],
        "x:a\\:b")
  r = opt_split_item_into_parts("t\\:v", parts)
  check("opt_split_item_into_parts: only an escaped colon", r, 0)
  r = opt_split_item_into_parts("<P:a\\:b>t:v", parts)
  check("opt_split_item_into_parts: an escaped colon in the params is kept", parts["params"],
        "P:a\\:b")
}

function test_opt_add_sub() {
  init_globals()
  opt_add_sub("t", "L:0,M:1,N:-1,S:x,P:y,I:{,T:}", "")
  opt_add_sub("t", "N:12, L : 1 ", "")
  check("opt_add_sub: valid parameters", stderr_text(), "")

  opt_add_sub("t", "Z:1", "")
  check("opt_add_sub: unknown parameter",
        stderr_text(),
        "makefile-doc: error: SUB: unknown parameter Z of t (use L, M, N, S, P, I or T)\n")
  opt_add_sub("t", "L:2,M:", "")
  check("opt_add_sub: L and M should be 0 or 1",
        stderr_text(),
        "makefile-doc: error: SUB: parameter L of t should be 0 or 1\n" \
        "makefile-doc: error: SUB: parameter M of t should be 0 or 1\n")
  check("opt_add_sub: an invalid parameter keeps its default", SUB_PARAM["t", "L"], 1)
  opt_add_sub("t", "N:-2", "")
  opt_add_sub("t", "N:1.5", "")
  check("opt_add_sub: N should be -1 or a non-negative integer",
        stderr_text(),
        "makefile-doc: error: SUB: parameter N of t should be -1 or a non-negative integer\n" \
        "makefile-doc: error: SUB: parameter N of t should be -1 or a non-negative integer\n")
  opt_add_sub("t", "L:0,M:1,L:1", "")
  check("opt_add_sub: a repeated parameter",
        stderr_text(),
        "makefile-doc: error: SUB: parameter L of t is given more than once\n")
  check("opt_add_sub: every error is counted", OPTION_ERRORS, 6)
  init_globals()
}

function test_opt_add_sub_values() {
  init_globals()
  opt_add_sub("t", "L:0,M:0,N:3,S:\\,,P:--,I:{,T:}", "")
  check("opt_add_sub: L", SUB_PARAM["t", "L"], 0)
  check("opt_add_sub: M", SUB_PARAM["t", "M"], 0)
  check("opt_add_sub: N", SUB_PARAM["t", "N"], 3)
  check("opt_add_sub: S is an escaped comma", SUB_PARAM["t", "S"], ",")
  check("opt_add_sub: P", SUB_PARAM["t", "P"], "--")
  check("opt_add_sub: I", SUB_PARAM["t", "I"], "{")
  check("opt_add_sub: T", SUB_PARAM["t", "T"], "}")
  check_true("opt_add_sub: L, M and N are numbers (a string \"0\" would be true)",
             !SUB_PARAM["t", "L"] && !SUB_PARAM["t", "M"])

  opt_add_sub("u", "", "")
  check("opt_add_sub: default L", SUB_PARAM["u", "L"], 1)
  check("opt_add_sub: default M", SUB_PARAM["u", "M"], 1)
  check("opt_add_sub: default N", SUB_PARAM["u", "N"], -1)
  check("opt_add_sub: default S", SUB_PARAM["u", "S"], "")
  check("opt_add_sub: default P", SUB_PARAM["u", "P"], "")
  check("opt_add_sub: default I", SUB_PARAM["u", "I"], "")
  check("opt_add_sub: default T", SUB_PARAM["u", "T"], "")
  check("opt_add_sub: the defaults are unchanged", SUB_PARAM["", "L"] SUB_PARAM["", "N"], "1-1")
  init_globals()
}

function test_process_substitutions_colons() {
  init_globals()
  opt_process_sub("t:t:/a:b;u:/a:b;v::/a:b;w::")
  check("opt_process_sub: value with colons after a label", SUB_VALUES["t"], "/a:b")
  check_true("opt_process_sub: an empty label is no label", !("v" in SUB_LABELS))
  check("opt_process_sub: value with colons after an empty label", SUB_VALUES["v"],
        "/a:b")
  check_true("opt_process_sub: NAME:: has no label", !("w" in SUB_LABELS))
  check("opt_process_sub: NAME:: has empty values", SUB_VALUES["w"], "")
  check("opt_process_sub: an empty label is not an error", OPTION_ERRORS, 0)
  check("opt_process_sub: without a label, the 2nd colon ends the label",
        SUB_LABELS["u"], "/a")
  check("opt_process_sub: without a label, the rest is the value", SUB_VALUES["u"], "b")
}

function test_process_substitutions_spaces_in_name() {
  init_globals()
  opt_process_sub(" \tt :v")
  check("opt_process_sub: spaces around the name are removed", SUB_VALUES["t"], "v")

  init_globals()
  opt_process_sub("t: \tnew :v;u: :w")
  check("opt_process_sub: spaces around the label are removed", SUB_LABELS["t"], "new")
  check_true("opt_process_sub: a blank label is no label", !("u" in SUB_LABELS))
  check("opt_process_sub: value after a blank label", SUB_VALUES["u"], "w")
}

function test_process_substitutions_dsub() {
  init_globals()
  opt_process_dsub("$(X):a:b;$(Y):;$(Z):c")
  check("opt_process_dsub: the value is everything after the 1st colon",
        DSUB_VALUES["$(X)"] "|" DSUB_VALUES["$(Y)"], "a:b|")
  check("opt_process_dsub: names in the order given",
        DSUB_NAMES[1] " " DSUB_NAMES[2] " " DSUB_NAMES[3], "$(X) $(Y) $(Z)")

  init_globals()
  opt_process_dsub("<A:1>$(X):a:b")
  check("opt_process_dsub: parameters",
        DSUB_PARAM["$(X)", "A"] " " DSUB_PARAM["$(X)", "D"], "1 1")
  check("opt_process_dsub: value with colons", DSUB_VALUES["$(X)"], "a:b")
}

function test_process_substitutions_name_with_angle_brackets() {
  init_globals()
  opt_process_sub("<><t>:new:v;<L:0><u>:w")
  check("opt_process_sub: empty parameters before a NAME that starts with <...>",
        SUB_LABELS["<t>"] " " SUB_VALUES["<t>"], "new v")
  check("opt_process_sub: parameters before a NAME that starts with <...>",
        SUB_PARAM["<u>", "L"] " " SUB_VALUES["<u>"], "0 w")

  opt_process_dsub("<><b>:B;<A:1, D:0><i>:I")
  check("opt_process_dsub: empty parameters before a NAME that starts with <...>",
        DSUB_NAMES[1] " " DSUB_VALUES["<b>"], "<b> B")
  check("opt_process_dsub: parameters before a NAME that starts with <...>",
        DSUB_NAMES[2] " " DSUB_PARAM["<i>", "A"] DSUB_PARAM["<i>", "D"] " " DSUB_VALUES["<i>"],
        "<i> 10 I")
  check("opt_process_dsub: a NAME that starts with <...> is not an error",
        OPTION_ERRORS, 0)
}

function test_process_substitutions_blanks_before_params() {
  init_globals()
  opt_process_sub("a:x; <L:0>b:p q")
  check("opt_process_sub: params after a blank",
        SUB_PARAM["b", "L"] " " SUB_VALUES["b"], "0 p q")

  init_globals()
  opt_process_dsub("doc:DOC; <A:1>X:[a]  ;Y:b")
  check("opt_process_dsub: params after a blank, and the blanks at the end of the value kept",
        DSUB_PARAM["X", "A"] " [" DSUB_VALUES["X"] "]", "1 [[a]  ]")
  check("opt_process_dsub: params after a blank are not errors", OPTION_ERRORS, 0)

  init_globals()
  opt_process_dsub(" <b>:B")
  check("opt_process_dsub: a NAME that starts with <...> needs params before it, after blanks too",
        stderr_text(), "makefile-doc: error: DSUB: ' <b>:B' has an empty NAME\n")
}

function test_process_substitutions_repeated() {
  init_globals()
  opt_process_sub("t:a;u:b;t:c;t:a")
  check("opt_process_sub: a repeated name is an error (also an identical repeat)",
        stderr_text(),
        "makefile-doc: error: SUB: 't' is given more than once\n" \
        "makefile-doc: error: SUB: 't' is given more than once\n")
  check("opt_process_sub: every repeat is counted", OPTION_ERRORS, 2)

  opt_process_dsub("$(X):a;$(X):b")
  check("opt_process_dsub: a repeated name is an error",
        stderr_text(),
        "makefile-doc: error: DSUB: '$(X)' is given more than once\n")

  init_globals()
  opt_process_sub("t:a")
  opt_process_dsub("t:b")
  check("opt_process_sub, opt_process_dsub: the same name in both is not an error",
        OPTION_ERRORS, 0)
}

function test_opt_add_dsub() {
  init_globals()
  opt_add_dsub("x", "", "")
  opt_add_dsub("x", "A:1", "")
  opt_add_dsub("x", " A : 1 , D:0,", "")
  check("opt_add_dsub: valid parameters are not errors", OPTION_ERRORS, 0)

  opt_add_dsub("x", "L:0", "")
  check("opt_add_dsub: unknown parameter",
        stderr_text(), "makefile-doc: error: DSUB: unknown parameter L of x (use A or D)\n")
  opt_add_dsub("x", "A:yes", "")
  check("opt_add_dsub: A should be 0 or 1",
        stderr_text(), "makefile-doc: error: DSUB: parameter A of x should be 0 or 1\n")
  opt_add_dsub("x", "D:0", "")
  check("opt_add_dsub: replaced nowhere",
        stderr_text(), "makefile-doc: error: DSUB: x is replaced nowhere (A and D are both 0)\n")
  opt_add_dsub("x", "A:1, A :1", "")
  check("opt_add_dsub: a repeated parameter",
        stderr_text(), "makefile-doc: error: DSUB: parameter A of x is given more than once\n")
  check("opt_add_dsub: every invalid parameter is counted", OPTION_ERRORS, 4)
  init_globals()
}

function test_process_substitutions_dsub_params() {
  init_globals()
  opt_process_dsub("<A:1>b:2;<A:1,D:0>c:3;d:6")
  check("opt_process_dsub: default A and D",
        DSUB_PARAM["d", "A"] " " DSUB_PARAM["d", "D"], "0 1")
  check("opt_process_dsub: A:1",
        DSUB_PARAM["b", "A"] " " DSUB_PARAM["b", "D"], "1 1")
  check("opt_process_dsub: A:1,D:0",
        DSUB_PARAM["c", "A"] " " DSUB_PARAM["c", "D"], "1 0")
  init_globals()
}

BEGIN {
  test_process_options_defaults()
  test_process_options_errors()
  test_process_substitutions_with_labels()
  test_process_substitutions_empty_parts()
  test_process_substitutions_semicolon()
  test_process_substitutions_empty_items()
  test_process_substitutions_invalid()
  test_opt_split_into_items()
  test_opt_split_item_into_parts()
  test_opt_split_params()
  test_opt_add_sub()
  test_opt_add_sub_values()
  test_process_substitutions_colons()
  test_process_substitutions_spaces_in_name()
  test_process_substitutions_dsub()
  test_process_substitutions_name_with_angle_brackets()
  test_process_substitutions_blanks_before_params()
  test_process_substitutions_repeated()
  test_opt_add_dsub()
  test_process_substitutions_dsub_params()
  done()
}
