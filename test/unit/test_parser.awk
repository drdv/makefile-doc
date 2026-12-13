# Check the functions of the parser (the parser_* functions of the script), stage by stage:
# the observations (against the examples of test/parser.spec), the kind of the line, the
# state, the memory and the record (against the equations of misc/docs/parser-model.tex),
# then the whole parser.

# ---------------------------------------------------------------------------------------
# line -> obs: the observations, the lexical layer
# ---------------------------------------------------------------------------------------

# Read the blocks of a spec file into blocks[k, key] (k = 1..n) and return n. A value in
# brackets keeps its spaces (the first [ and the last ] of the line delimit it); a line that
# starts with # is a comment, a blank line ends a block.
function read_spec(path,
                   blocks, #fill
                   line, n, in_block, colon, key, value) { #locals
  n = 0
  in_block = 0
  while ((getline line < path) > 0) {
    if (line ~ /^[ \t]*$/) {
      in_block = 0
    } else if (substr(line, 1, 1) != "#") {
      if (!in_block) {
        n++
        in_block = 1
      }
      colon = index(line, ":")
      key = substr(line, 1, colon - 1)
      value = substr(line, colon + 1)
      sub(/^[ \t]+/, "", value)
      if (substr(value, 1, 1) == "[" && substr(value, length(value)) == "]") {
        value = substr(value, 2, length(value) - 2)
      }
      blocks[n, key] = value
    }
  }
  close(path)
  return n
}

function test_parser_observe(spec, n, k, obs, id) { #locals
  n = read_spec("test/parser.spec", spec)
  check_true("read_spec: test/parser.spec has blocks", n > 0)
  for (k = 1; k <= n; k++) {
    id = spec[k, "id"]
    parser_observe(spec[k, "line"], obs)
    check("line_kind: " id, obs["line_kind"], array_get(spec, k SUBSEP "line_kind"))
    check("anchor_kind: " id, obs["anchor_kind"], array_get(spec, k SUBSEP "anchor_kind"))
    check("anchor_name: " id, obs["anchor_name"], array_get(spec, k SUBSEP "anchor_name"))
    check("comment: " id, obs["comment"], array_get(spec, k SUBSEP "comment"))
  }
}

function test_parser_mask() {
  check("parser_mask: a line without references or escapes is unchanged",
        parser_mask("t: dep ; x # c"), "t: dep ; x # c")
  check("parser_mask: a reference", parser_mask("V := $(shell echo x#y) # c"),
        "V := _________________ # c")
  check("parser_mask: a reference with braces", parser_mask("V := ${x#y} # c"),
        "V := ______ # c")
  check("parser_mask: a nested reference", parser_mask("V := $(a $(b #)) # c"),
        "V := ___________ # c")
  check("parser_mask: parentheses nest in $(...)", parser_mask("V = $(a (b) #) # c"),
        "V = __________ # c")
  check("parser_mask: braces do not nest in $(...)", parser_mask("V = $(a {b) #} # c"),
        "V = _______ #} # c")
  check("parser_mask: a reference that is not closed", parser_mask("V := $(foo # c"),
        "V := _________")
  check("parser_mask: $$", parser_mask("V := $$(echo #x)"), "V := __(echo #x)")
  check("parser_mask: $$ then a reference", parser_mask("V = $$$(x #) # c"),
        "V = ________ # c")
  check("parser_mask: a one-character reference", parser_mask("V := a$#b # c"),
        "V := a__b # c")
  check("parser_mask: $; and $:", parser_mask("t: a$;b X$:Y"), "t: a__b X__Y")
  check("parser_mask: \\#", parser_mask("V := a\\#b # c"), "V := a__b # c")
  check("parser_mask: \\\\ then #", parser_mask("V := a\\\\# c"), "V := a__# c")
  check("parser_mask: \\\\ then \\#", parser_mask("V := a\\\\\\# c"), "V := a____ c")
  check("parser_mask: \\:", parser_mask("foo\\:bar: dep"), "foo__bar: dep")
  check("parser_mask: \\;", parser_mask("t: dep \\; x"), "t: dep __ x")
  check("parser_mask: \\= is not an escape", parser_mask("t: x\\=y"), "t: x\\=y")
  check("parser_mask: a $ at the end", parser_mask("V := a$"), "V := a$")
  check("parser_mask: a \\ at the end", parser_mask("V := a\\"), "V := a\\")
  check("parser_mask: a$b", parser_mask("a$b"), "a__")
  check("parser_mask: a$$b", parser_mask("a$$b"), "a__b")
  check("parser_mask: a$$$b", parser_mask("a$$$b"), "a____")
}

# what follows the qualifiers of text (see parser_qualifiers), in brackets, then the override
# flag, e.g., "[CFLAGS] 1"
function after_qualifiers(text,
                          qualifiers, p) { #locals
  p = parser_qualifiers(text, qualifiers)
  return "[" substr(text, p) "] " qualifiers["override"]
}

function test_parser_qualifiers() {
  check("parser_qualifiers: none", after_qualifiers("CFLAGS "), "[CFLAGS ] 0")
  check("parser_qualifiers: override among them", after_qualifiers("export override CFLAGS "),
        "[CFLAGS ] 1")
  check("parser_qualifiers: repeated, with runs of blanks",
        after_qualifiers("private  override \t export X"), "[X] 1")
  check("parser_qualifiers: leading blanks", after_qualifiers("  private X"), "[X] 0")
  check("parser_qualifiers: a qualifier as the name", after_qualifiers("export "), "[export ] 0")
  check("parser_qualifiers: a qualifier as the name, after one",
        after_qualifiers("override export "), "[export ] 1")
  check("parser_qualifiers: a name that starts with a qualifier",
        after_qualifiers("export override1 "), "[override1 ] 0")
  check("parser_qualifiers: a define line", after_qualifiers("override define V :="),
        "[define V :=] 1")
  check("parser_qualifiers: empty", after_qualifiers(""), "[] 0")
}

# a field of the observation of a line without state (parser_observe), "" if not set
function observed(line, field,
                  obs) { #locals
  parser_observe(line, obs)
  return array_get(obs, field)
}

function test_parser_special_rules() {
  check("special rule: .PHONY", observed(".PHONY: t", "line_kind"), "special rule")
  check("special rule: .SILENT", observed(".SILENT: t", "line_kind"), "special rule")
  check("special rule: .IGNORE", observed(".IGNORE: t", "line_kind"), "special rule")
  check("special rule: .SECONDARY", observed(".SECONDARY: t", "line_kind"), "special rule")
  check("special rule: .INTERMEDIATE", observed(".INTERMEDIATE: t", "line_kind"), "special rule")
  check("special rule: .PRECIOUS", observed(".PRECIOUS: t", "line_kind"), "special rule")
  check("special rule: leading whitespace and spaces before :",
        observed(" \t.PHONY  : t", "line_kind"), "special rule")
  check("special rule: tab before :", observed(".PHONY\t: t", "line_kind"), "special rule")
  check("special rule: .SECONDEXPANSION without prerequisites",
        observed(".SECONDEXPANSION:", "line_kind"), "special rule")
  check("special rule: .DELETE_ON_ERROR", observed(".DELETE_ON_ERROR:", "line_kind"),
        "special rule")
  check("special rule: .SUFFIXES", observed(".SUFFIXES:", "line_kind"), "special rule")
  check("special rule: .DEFAULT", observed(".DEFAULT:", "line_kind"), "special rule")
  check("special rule: .NOTINTERMEDIATE", observed(".NOTINTERMEDIATE: t", "line_kind"),
        "special rule")
  check("special rule: .LOW_RESOLUTION_TIME", observed(".LOW_RESOLUTION_TIME: t", "line_kind"),
        "special rule")
  check("special rule: .EXPORT_ALL_VARIABLES", observed(".EXPORT_ALL_VARIABLES:", "line_kind"),
        "special rule")
  check("special rule: .NOTPARALLEL", observed(".NOTPARALLEL:", "line_kind"), "special rule")
  check("special rule: .ONESHELL", observed(".ONESHELL:", "line_kind"), "special rule")
  check("special rule: .POSIX", observed(".POSIX:", "line_kind"), "special rule")
  check("special rule: a suffix rule is a rule", observed(".c.o:", "line_kind"), "rule")
  check("special rule: a hidden file is a rule", observed(".venv/.sentinel:", "line_kind"), "rule")
  check("special rule: a name with lower-case letters is a rule",
        observed(".PHONYx: t", "line_kind"), "rule")
  check("special rule: an upper-case name that is not special is a rule",
        observed(".ENV:", "line_kind"), "rule")
  check("special rule: a special name with a suffix is a rule",
        observed(".PHONY_ALL:", "line_kind"), "rule")
  check("special rule: .PHONY as a prerequisite is a rule", observed("t: .PHONY", "line_kind"),
        "rule")
}

function test_parser_variable_names() {
  check("variable name: := without spaces", observed("VAR2_1:=1##comment", "anchor_name"), "VAR2_1")
  check("variable name: ?= with spaces", observed("var2_1   ?=  1##comment", "anchor_name"),
        "var2_1")
  check("variable name: :::=", observed("x   :::=fsws", "anchor_name"), "x")
  check("variable name: += without value", observed("__a__   +=", "anchor_name"), "__a__")
  check("variable name: = with inline doc", observed("X = ## doc", "anchor_name"), "X")
  check("variable name: ::= with value and inline doc",
        observed("this_is_A_VARIABLE ::= this is a value ## doc", "anchor_name"),
        "this_is_A_VARIABLE")
  check("variable name: ?= with inline doc and no value", observed("x4?=## doc", "anchor_name"),
        "x4")
  check("variable name: repeated qualifiers",
        observed("override private  override     private  export _w::=", "anchor_name"), "_w")
  check("variable name: name starting with a qualifier",
        observed("private  override  export override1     ::=     1", "anchor_name"), "override1")
  check("variable name: name made of qualifiers",
        observed("private  override  export export_override::=1", "anchor_name"), "export_override")
  check("override: a qualifier", observed("override PREFIX := /usr", "override"), 1)
  check("override: among other qualifiers", observed("export override V = 1", "override"), 1)
  check("override: not a qualifier when it is the name", observed("override := 1", "override"), 0)
  check("override: none", observed("V := 1", "override"), 0)
  check("override: on a define", observed("override define V", "override"), 1)
  check("fixed: override with :=", observed("override V := 1", "fixed"), 1)
  check("fixed: not without override", observed("V := 1", "fixed"), 0)
  check("fixed: not with += (appended to the command line value)",
        observed("override CFLAGS += -g", "fixed"), 0)
  check("fixed: not with ?= (the command line sets it first)",
        observed("override MODE ?= fast", "fixed"), 0)
  check("fixed: a define without operator", observed("override define V", "fixed"), 1)
  check("fixed: not a define with +=", observed("override define V +=", "fixed"), 0)
  check("fixed: not a define with ?= without a blank", observed("override define V?=", "fixed"), 0)
  check("fixed: a define with :=, before a comment",
        observed("override define V := # c", "fixed"), 1)
  check("fixed: not on a target-specific assignment",
        observed("t: override V := 1", "fixed"), "")
  check("variable name: unexport is a qualifier too",
        observed("override unexport V := 1", "anchor_name"), "V")
}

# the inline doc of a line (parser_observe), or "<none>"
function inline_doc(line,
                    obs) { #locals
  parser_observe(line, obs)
  return obs["inline"] ? obs["comment"] : "<none>"
}

function test_parser_inline_docs() {
  check("inline doc: ## (a ; in the doc is kept)",
        inline_doc("target: ## some ;description"), "## some ;description")
  check("inline doc: ##! (a ; in the doc is kept)",
        inline_doc("target: ##! some description;"), "##! some description;")
  check("inline doc: ##%", inline_doc("target: ##% some description"), "##% some description")
  check("inline doc: after deps without a space",
        inline_doc("target: deps1 deps2 | deps3## some description"), "## some description")
  check("inline doc: none after an empty inline recipe",
        inline_doc("target:; ## some description"), "<none>")
  check("inline doc: none after an inline recipe",
        inline_doc("target:; @echo 1 ##! some description"), "<none>")
  check("inline doc: none after an inline recipe with two commands",
        inline_doc("target: ; @echo 1 ; echo 2 ##% some description"), "<none>")
  check("inline doc: none after deps and an inline recipe",
        inline_doc("target: deps1 deps2 | deps3 ; echo 1 ## some description"), "<none>")
  check("inline doc: none without a doc", inline_doc("target: "), "<none>")
  check("inline doc: none after deps without a doc",
        inline_doc("target: deps1 deps2 | deps3"), "<none>")
  check("inline doc: none for an inline ##@ (a section is not inline)",
        inline_doc("target: ##@ some text"), "<none>")
  check("inline doc: none for an inline ##@ on a variable",
        inline_doc("X := 1 ##@ some text"), "<none>")
  check("inline doc: none for an inline banner", inline_doc("target: ### Build ###"), "<none>")
  check("inline doc: none for an inline banner on a variable",
        inline_doc("X := 1 ### Build"), "<none>")
  check("inline doc: variable with a ; in its value", inline_doc("X := a;b ## doc"), "## doc")
  check("inline doc: none in an ordinary comment",
        inline_doc("target: deps # a comment ## text"), "<none>")
  check("inline doc: none in an ordinary comment on a variable",
        inline_doc("X := 1 # a comment ## text"), "<none>")
  check("inline doc: after an escaped # in a value", inline_doc("X := a\\#b ## doc"), "## doc")
  check("inline doc: none after an escaped backslash (\\\\ then a comment)",
        inline_doc("X := a\\\\# note ## text"), "<none>")
  check("inline doc: after an escaped backslash and an escaped #",
        inline_doc("X := a\\\\\\#b ## doc"), "## doc")
  check("inline doc: a ## in the doc is kept", inline_doc("target: ## a ## b"), "## a ## b")
}

function test_parser_double_colon() {
  check("double colon: ::", observed("t::", "double"), 1)
  check("double colon: :", observed("t:", "double"), 0)
  check("double colon: :: with a target variable", observed("t:: A:=1", "double"), 1)
  check("double colon: grouped", observed("a b &::", "double"), 1)
  check("double colon: :: in the recipe of a : rule",
        observed("t: ; @echo \"a::b\"", "double"), 0)
}

function test_parser_grouped() {
  check("grouped: &:", observed("a b &: c", "grouped"), 1)
  check("grouped: & glued to the last target", observed("a b&: c", "grouped"), 1)
  check("grouped: &::", observed("a b &:: c", "grouped"), 1)
  check("grouped: a blank between & and : is not grouped", observed("a b & : c", "grouped"), 0)
  check("grouped: the & of a b & : is a target", observed("a b & : c", "anchor_name"), "a b &")
  check("grouped: & inside a name", observed("a&b: c", "grouped"), 0)
}

# not in test/parser.spec: a GNU Make built without dynamic loading rejects every load line
function test_parser_load() {
  check("load: a directive", observed("load ext.so", "line_kind"), "other")
  check("load: the : of a path does not make a rule",
        observed("-load C:/ext/ext.dll", "line_kind"), "other")
  check("load: with a setup function", observed("load ./ext.so(setup) ## x", "line_kind"),
        "other")
}

function test_parser_get_doc_tag() {
  check("parser_get_doc_tag: ##", parser_get_doc_tag("##   doc"), "##")
  check("parser_get_doc_tag: ##!", parser_get_doc_tag("##!   doc"), "##!")
  check("parser_get_doc_tag: ##%", parser_get_doc_tag("##%   doc"), "##%")
  check("parser_get_doc_tag: ##Z is ##", parser_get_doc_tag("##Z   doc"), "##")
  check("parser_get_doc_tag: no tag", parser_get_doc_tag("!#   doc"), "")
}

function test_parser_tag_meaning() {
  check("parser_tag_meaning: ##", parser_tag_meaning("##"), "default")
  check("parser_tag_meaning: ##!", parser_tag_meaning("##!"), "attention")
  check("parser_tag_meaning: ##%", parser_tag_meaning("##%"), "deprecated")
}

# ---------------------------------------------------------------------------------------
# (state, obs) -> state, memory and record: the equations of the note
# ---------------------------------------------------------------------------------------

# The table of the note [note: tab:state-by-kind]: r_i, d_i and s_i for each kind, where r, d and s
# are the values before the line (r_bar_{i-1}, d_bar_{i-1}, s_{i-1}) and s!e is s_{i-1} and not e_i
function step_table(table) { #fill
  table["recipe"] = "1 0 s"
  table["neutral"] = "r d s"
  table["doc"] = "r 1 s"
  table["section"] = "r d 1"
  table["banner"] = "r 0 s"
  table["rule"] = "1 0 s!e"
  table["special rule"] = "1 d s"
  table["assignment"] = "0 0 s!e"
  table["other"] = "0 0 s"
}

# the value of an entry of step_table, from the state before the line and e_i
function step_entry(entry, r, d, s, e) {
  if (entry == "r") {
    return r
  } else if (entry == "d") {
    return d
  } else if (entry == "s") {
    return s
  } else if (entry == "s!e") {
    return (s && !e) ? 1 : 0
  }
  return entry + 0
}

# parser_documented (e_i) and parser_step against the step table, for every kind of line and
# every state before the line (and with and without an inline doc for an anchor), with e_i as
# in the note, and p_i (a recipe line does not change the prefix)
function test_parser_step(table, kinds, n_kinds, j, kind, cols, r, d, s, a, e, state, obs, #locals
                          got, got_e, want, failures) { #locals
  step_table(table)
  n_kinds = split("recipe|neutral|doc|section|banner|rule|special rule|assignment|other",
                  kinds, "|")
  for (j = 1; j <= n_kinds; j++) {
    kind = kinds[j]
    split(table[kind], cols, " ")
    failures = ""
    for (r = 0; r <= 1; r++) {
      for (d = 0; d <= 1; d++) {
        for (s = 0; s <= 1; s++) {
          for (a = 0; a <= 1; a++) {
            if (a && kind != "rule" && kind != "assignment") {
              continue # only an anchor has an inline doc
            }
            split("", state)
            state["r"] = r
            state["d"] = d
            state["s"] = s
            state["p"] = "\t"
            split("", obs)
            obs["inline"] = a
            obs["prefix"] = ">"
            e = ((kind == "rule" || kind == "assignment") && (d || a)) ? 1 : 0
            want = step_entry(cols[1], r, d, s, e) step_entry(cols[2], r, d, s, e) \
                   step_entry(cols[3], r, d, s, e) " e=" e \
                   " p=" (kind == "recipe" ? "\t" : ">")
            got_e = parser_documented(state, obs, kind)
            parser_step(obs, kind, got_e, state)
            got = state["r"] state["d"] state["s"] " e=" (got_e ? 1 : 0) " p=" state["p"]
            if (got != want) {
              failures = failures sprintf(" [rds=%d%d%d a=%d: got %s, want %s]", r, d, s, a,
                                          got, want)
            }
          }
        }
      }
    }
    check("parser_documented, parser_step: " kind " (every state before the line)", failures, "")
  }
}

# a blank line, which drops the doc only with BLANK_ENDS_DOC
function test_parser_blank(state, obs) { #locals
  check("blank: an empty line", observed("", "blank"), 1)
  check("blank: only blanks", observed(" \t ", "blank"), 1)
  check("blank: a comment", observed("# c", "blank"), 0)
  split("", state)
  state["d"] = 1
  parser_observe("", obs)
  parser_step(obs, "neutral", 0, state)
  check("parser_step: a blank line keeps the doc", state["d"], 1)
  BLANK_ENDS_DOC = 1
  parser_step(obs, "neutral", 0, state)
  check("parser_step: with BLANK_ENDS_DOC, a blank line drops the doc", state["d"], 0)
  state["d"] = 1
  parser_observe("# c", obs)
  parser_step(obs, "neutral", 0, state)
  check("parser_step: with BLANK_ENDS_DOC, a comment keeps the doc", state["d"], 1)
  BLANK_ENDS_DOC = ""
}

# the pending text, as D/S (the lines of each joined by +) and the tag of D
function memory_text(memory,
                     text) { #locals
  text = parser_memory_lines(memory, "doc", memory["dn"]) "/" \
         parser_memory_lines(memory, "section", memory["sn"]) \
         "/" (memory["dn"] ? memory["doc_tag"] : "")
  gsub(/\n/, "+", text)
  return text
}

# the memory of one doc line (a) and one section line (s), and a state with d_i and s_i
function carry_setup(d, s,
                     memory, state) { #fill
  split("", memory)
  memory["dn"] = 1
  memory["doc", 1] = "a"
  memory["doc_tag"] = "##"
  memory["sn"] = 1
  memory["section", 1] = "s"
  split("", state)
  state["d"] = d
  state["s"] = s
}

# parser_carry against the equations of the memory (D_i and S_i)
function test_parser_carry(memory, state, obs, k) { #locals
  carry_setup(1, 1, memory, state)
  k = "doc"
  obs["text"] = "b"
  obs["tag"] = "##!"
  parser_carry(state, obs, k, memory)
  check("parser_carry: a doc line adds its text (the tag stays that of the first line)",
        memory_text(memory), "a+b/s/##")

  memory["dn"] = 0
  parser_carry(state, obs, k, memory)
  check("parser_carry: the first line of a doc gives its tag", memory_text(memory), "b/s/##!")

  carry_setup(1, 1, memory, state)
  k = "section"
  obs["text"] = "t"
  parser_carry(state, obs, k, memory)
  check("parser_carry: a section line adds its text", memory_text(memory), "a/s+t/##")

  carry_setup(0, 1, memory, state)
  k = "rule"
  parser_carry(state, obs, k, memory)
  check("parser_carry: d_i = 0 drops the doc text", memory_text(memory), "/s/")

  carry_setup(1, 0, memory, state)
  parser_carry(state, obs, k, memory)
  check("parser_carry: s_i = 0 drops the section text", memory_text(memory), "a//##")

  carry_setup(1, 1, memory, state)
  k = "neutral"
  parser_carry(state, obs, k, memory)
  check("parser_carry: otherwise the text is kept", memory_text(memory), "a/s/##")
}

# the doc, tag and section (or <none>) of the last record
function last_record() {
  return ANCHORS[ANCHOR_COUNT, "doc"] "|" ANCHORS[ANCHOR_COUNT, "tag"] "|" \
         (((ANCHOR_COUNT, "section") in ANCHORS) ? ANCHORS[ANCHOR_COUNT, "section"] : "<none>")
}

# parser_record_anchor against the equations of the record, and the warning about a redefined doc
function test_parser_record_anchor(context, obs, state, memory) { #locals
  init_globals()
  carry_setup(1, 1, memory, state)
  memory["dn"] = 2
  memory["doc", 2] = "b"
  obs["anchor_kind"] = "variable"
  obs["anchor_name"] = "V"
  obs["inline_doc"] = "i"
  obs["tag"] = "##%"
  obs["override"] = 0
  obs["fixed"] = 0
  context["file"] = "f"
  parser_record_anchor(obs, "", state, memory, 7, context)
  check("parser_record_anchor: d_bar = 1: the pending doc and its tag; s = 1: the section",
        last_record(), "a\nb|default|s")

  state["d"] = 0
  state["s"] = 0
  WARN = 1
  parser_record_anchor(obs, "", state, memory, 9, context)
  check("parser_record_anchor: d_bar = 0: the inline doc and its tag; s = 0: no section",
        last_record(), "i|deprecated|<none>")
  check("parser_record_anchor: no warning while parsing", stderr_text(), "")
  check("parser_record_anchor: the file and line of the record", context["where", 2], "f:9")
  parser_warn_redefinitions(context)
  WARN = ""
  check("parser_warn_redefinitions: a redefined doc is reported with its file and line",
        stderr_text(), "makefile-doc:f:9: warning: redefined docs of variable 'V'\n")
  init_globals()
}

function test_parser_form_target_name(context, obs) { #locals
  init_globals()
  obs["anchor_name"] = "a \t b"
  check("parser_targets: blanks collapsed", parser_targets(obs), "a b")
  obs["grouped"] = 0
  obs["double"] = 0
  check("parser_form_target_name: a plain target", parser_form_target_name(obs, "a b", context),
        "a b")
  obs["grouped"] = 1
  check("parser_form_target_name: grouped", parser_form_target_name(obs, "a b", context),
        "a b" SUBSEP "&" SUBSEP "")

  obs["grouped"] = 0
  obs["double"] = 1
  obs["line_kind"] = "rule"
  parser_count_double_colon(obs, "rule", "t", context)
  check("parser_form_target_name: first double-colon rule",
        parser_form_target_name(obs, "t", context), "t" SUBSEP "" SUBSEP "1")
  parser_count_double_colon(obs, "rule", "t", context)
  check("parser_form_target_name: second double-colon rule",
        parser_form_target_name(obs, "t", context), "t" SUBSEP "" SUBSEP "2")
  check("parser_form_target_name: the counter is not advanced",
        parser_form_target_name(obs, "t", context), "t" SUBSEP "" SUBSEP "2")

  obs["double"] = 0
  check("parser_form_target_name: a target named t~1 is not the first rule of t::",
        parser_form_target_name(obs, "t~1", context), "t~1")
}

# parser_record_anchor for a target-specific assignment: the plain name, the number of rules
# so far, and no warning until parser_resolve_assignments
function test_parser_record_assignment(context, obs, state, memory) { #locals
  init_globals()
  carry_setup(1, 0, memory, state)
  obs["anchor_kind"] = "target"
  obs["anchor_name"] = "t"
  obs["line_kind"] = "assignment"
  obs["double"] = 1
  obs["grouped"] = 0
  obs["override"] = 0
  obs["fixed"] = 0
  context["file"] = "f"
  context["dc" SUBSEP "t"] = 2
  WARN = 1
  parser_record_anchor(obs, "t", state, memory, 3, context)
  parser_record_anchor(obs, "t", state, memory, 4, context)
  WARN = ""
  check("parser_record_anchor: a target-specific assignment keeps the plain name",
        ANCHORS[ANCHOR_COUNT, "name"], "t")
  check("parser_record_anchor: the record is marked as a target-specific assignment",
        ANCHORS[ANCHOR_COUNT, "assignment"], 1)
  check("parser_record_anchor: the number of rules of the double-colon target so far",
        context["before", ANCHOR_COUNT], 2)
  check("parser_record_anchor: and its file and line", context["where", ANCHOR_COUNT], "f:4")
  check("parser_record_anchor: no warning yet for a target-specific assignment", stderr_text(), "")
  init_globals()
}

# parser_resolve_assignments: the final names, and the warnings that involve a
# target-specific assignment
function test_parser_resolve_assignments(context, k, names) { #locals
  init_globals()
  context["dc" SUBSEP "t"] = 3
  context["dc" SUBSEP "g&"] = 1
  parser_add_anchor("target", "t", "", "##", 0, "", 0, 1)
  context["before", ANCHOR_COUNT] = 0
  parser_add_anchor("target", "t", "", "##", 0, "", 0, 1)
  context["before", ANCHOR_COUNT] = 1
  parser_add_anchor("target", "t", "", "##", 0, "", 0, 1)
  context["before", ANCHOR_COUNT] = 3
  parser_add_anchor("target", "u", "", "##", 0, "", 0, 1)
  context["before", ANCHOR_COUNT] = 0
  parser_add_anchor("target", "g" SUBSEP "&" SUBSEP "", "", "##", 0, "", 0, 1)
  context["before", ANCHOR_COUNT] = 0
  parser_add_anchor("target", "t" SUBSEP "" SUBSEP "2", "", "##", 0, "", 0, "")
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    context["where", k] = "f:" k
  }
  parser_resolve_assignments(context)
  names = ""
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    names = names (k == 1 ? "" : " ") anchor_display_name(ANCHORS[k, "name"])
  }
  check("parser_resolve_assignments: the next rule, the last rule, a target without double-colon " \
        "rules, grouped targets, a rule", names, "t~1 t~2 t~3 u g&~1 t~2")
  check("parser_resolve_assignments: the records stay marked with 1, as read from ANCHOR_RECORDS",
        ANCHORS[1, "assignment"] ANCHORS[3, "assignment"] ANCHORS[4, "assignment"], "111")

  init_globals()
  context["dc" SUBSEP "t"] = 1
  parser_add_anchor("target", "t" SUBSEP "" SUBSEP "1", "", "##", 0, "", 0, "")
  parser_add_anchor("target", "t", "", "##", 0, "", 0, 1)
  context["before", ANCHOR_COUNT] = 1
  parser_add_anchor("target", "t" SUBSEP "" SUBSEP "1", "", "##", 0, "", 0, "")
  parser_add_anchor("target", "v", "", "##", 0, "", 0, 1)
  context["before", ANCHOR_COUNT] = 0
  parser_add_anchor("target", "v", "", "##", 0, "", 0, "")
  parser_add_anchor("variable", "V", "", "##", 0, "", 0, "")
  parser_add_anchor("variable", "V", "", "##", 0, "", 0, "")
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    context["where", k] = "f:" k
  }
  WARN = 1
  parser_finish(context)
  WARN = ""
  check("parser_finish: a warning for each redefinition, after the final names, at the file " \
        "and line of the later record", stderr_text(),
        "makefile-doc:f:2: warning: redefined docs of target 't~1'\n" \
        "makefile-doc:f:3: warning: redefined docs of target 't~1'\n" \
        "makefile-doc:f:5: warning: redefined docs of target 'v'\n" \
        "makefile-doc:f:7: warning: redefined docs of variable 'V'\n")
  init_globals()
}

# records_read_anchor marks a target-specific assignment as parsing does, so that a round trip
# through ANCHOR_RECORDS keeps ANCHORS
function test_records_read_assignment() {
  init_globals()
  records_read_anchor("kind:target\nname:t\nrule:2\nassignment:1\ntag:default\ndoc:d")
  records_read_anchor("kind:target\nname:u\nassignment:0\ntag:default\ndoc:d")
  check("records_read_anchor: assignment:1 marks the record with 1",
        ANCHORS[1, "assignment"] " " anchor_display_name(ANCHORS[1, "name"]), "1 t~2")
  check("records_read_anchor: assignment:0 is the same as no key", (2, "assignment") in ANCHORS, 0)
  init_globals()
}

function test_parser_count_double_colon(context, obs) { #locals
  init_globals()
  obs["grouped"] = 0
  obs["double"] = 1
  obs["line_kind"] = "rule"
  parser_count_double_colon(obs, "rule", "t u", context)
  parser_count_double_colon(obs, "rule", "t u", context)
  check("parser_count_double_colon: an undocumented rule counts too",
        context["dc" SUBSEP "t u"], 2)
  parser_count_double_colon(obs, "recipe", "t u", context)
  parser_count_double_colon(obs, "special rule", "t u", context)
  check("parser_count_double_colon: a line that is not a rule does not count",
        context["dc" SUBSEP "t u"], 2)
  obs["line_kind"] = "assignment"
  parser_count_double_colon(obs, "assignment", "t u", context)
  check("parser_count_double_colon: a target-specific assignment does not count",
        context["dc" SUBSEP "t u"], 2)
  obs["line_kind"] = "rule"
  obs["grouped"] = 1
  parser_count_double_colon(obs, "rule", "t u", context)
  check("parser_count_double_colon: grouped targets have their own counter",
        context["dc" SUBSEP "t u&"] " " context["dc" SUBSEP "t u"], "1 2")
  obs["double"] = 0
  obs["grouped"] = 0
  parser_count_double_colon(obs, "rule", "t u", context)
  check("parser_count_double_colon: a single-colon rule does not count",
        context["dc" SUBSEP "t u"], 2)
}

# ---------------------------------------------------------------------------------------
# physical lines -> logical lines: the input of the model
# ---------------------------------------------------------------------------------------

# What parser_join gives for each physical line of text (lines separated by |): +[pending]
# while the logical line continues, start:[line] when it is complete
function joined(text,
                joiner, lines, n, k, out) { #locals
  parser_join_init(joiner)
  n = split(text, lines, "|")
  out = ""
  for (k = 1; k <= n; k++) {
    if (parser_join(lines[k], k, joiner)) {
      out = out " " joiner["start"] ":[" joiner["line"] "]"
    } else {
      out = out " +[" joiner["pending"] "]"
    }
  }
  return substr(out, 2)
}

function test_parser_join() {
  check("parser_join: the example of its comment",
        joined("SRCS := a.c   \\|          b.c \\|      \\|          c.c"),
        "+[SRCS := a.c] +[SRCS := a.c b.c] +[SRCS := a.c b.c] 1:[SRCS := a.c b.c c.c]")
  check("parser_join: a line that is not continued is unchanged (blanks included)",
        joined("  t: dep  "), "1:[  t: dep  ]")
  check("parser_join: an empty line", joined("a||b"), "1:[a] 2:[] 3:[b]")
  check("parser_join: the start is the first physical line of the logical line",
        joined("a|b \\|c|d"), "1:[a] +[b] 2:[b c] 4:[d]")
  check("parser_join: the leading blanks of the first line are kept",
        joined("  ## doc \\|more"), "+[  ## doc] 1:[  ## doc more]")
  check("parser_join: tabs around the backslash are blanks too",
        joined("a\t\\|\tb"), "+[a] 1:[a b]")
  check("parser_join: an even number of backslashes does not continue the line",
        joined("a \\\\|b"), "1:[a \\\\] 2:[b]")
  check("parser_join: an odd number does, the other backslashes are kept",
        joined("a \\\\\\|b"), "+[a \\\\] 1:[a \\\\ b]")
  check("parser_join: CRLF line endings", joined("a \\\r|b\r"), "+[a] 1:[a b]")
  check("parser_join: a recipe line of only its prefix keeps the prefix",
        joined("t:|\t\\|  echo"), "1:[t:] +[\t] 2:[\t echo]")
  check("parser_join: a continued last line stays pending", joined("a \\"), "+[a]")
}

# ---------------------------------------------------------------------------------------
# lines -> state, memory and records: the whole parser, from lines of text
# ---------------------------------------------------------------------------------------

# The states after each physical line of text (lines separated by |), as "rds" (1/0 for
# r, d, s), or "+" for a line that continues on the next one
function trace_lines(text, prefix,
                     state, memory, joiner, context, lines, n, k, obs, derived, out) { #locals
  parser_init(prefix, state, memory)
  parser_join_init(joiner)
  n = split(text, lines, "|")
  out = ""
  for (k = 1; k <= n; k++) {
    if (parser_join(lines[k], k, joiner)) {
      parser_process(joiner["line"], joiner["start"], state, memory, context, obs, derived)
      out = out " " state["r"] state["d"] state["s"]
    } else {
      out = out " +"
    }
  }
  return substr(out, 2)
}

function test_parser_states(state, memory, joiner, context, obs, derived) { #locals
  check("states: the example of the model",
        trace_lines("##@ Build|## Compile the app|build: main.c|\tcc -o app main.c||" \
                    "## The version|V := 1", "\t"), "001 011 100 100 100 110 000")
  check("states: an inline doc consumes the section", trace_lines("##@ s|t: ## doc", "\t"),
        "001 100")
  check("states: an undocumented target leaves the section", trace_lines("##@ s|t:", "\t"),
        "001 101")
  check("states: a special target opens a rule (#181)",
        trace_lines("A := 1|.DEFAULT:|\t## not a doc|next:", "\t"), "000 100 100 100")
  check("states: a directive closes the rule (#182)",
        trace_lines("t:|\techo|include x|\t## a doc|u:", "\t"), "100 100 000 010 100")
  check("states: a line with only the prefix is a recipe line (drops the doc)",
        trace_lines("t:|## doc|\t|u:", "\t"), "100 110 100 100")
  check("states: continued lines, recipe lines included",
        trace_lines("## doc|t1 \\|  t2:|\techo \\|still the recipe|V := 1", "\t"),
        "010 + 100 + 100 000")
  check("states: a recipe line of only its prefix, continued",
        trace_lines("t:|\t\\|BOGUS := 1 ## x|u:", "\t"), "100 + 100 100")
  check("states: an assignment to .RECIPEPREFIX changes the prefix",
        trace_lines(".RECIPEPREFIX := >|t:|> echo|\t## not a recipe line|u:", "\t"),
        "000 100 100 110 100")
  check("states: the RECIPEPREFIX option", trace_lines("t:|> echo|\t## doc|u:", ">"),
        "100 100 110 100")

  parser_observe("define NO_SPACE+=", obs)
  check("define: an operator without a blank is not part of the name", obs["anchor_name"],
        "NO_SPACE")

  parser_observe(".RECIPEPREFIX = $(P)", obs)
  check("prefix: = keeps the text of a reference", obs["prefix"], "$")
  parser_observe(".RECIPEPREFIX := $(P)", obs)
  check("prefix: an expanded reference at the start is not known", obs["prefix"], "")
  parser_observe(".RECIPEPREFIX :::= $P", obs)
  check("prefix: an expanded one-character reference at the start is not known", obs["prefix"],
        "")
  parser_observe(".RECIPEPREFIX := >$(P)", obs)
  check("prefix: an expanded reference after the first character does not change it",
        obs["prefix"], ">")
  parser_observe(".RECIPEPREFIX := $$", obs)
  check("prefix: an expanded $$ is a $", obs["prefix"], "$")
  parser_observe(".RECIPEPREFIX :=", obs)
  check("prefix: an empty value is a tab", obs["prefix"], "\t")
  parser_observe(".RECIPEPREFIX = \\#", obs)
  check("prefix: an escaped # is a #", obs["prefix"], "#")
  parser_observe(".RECIPEPREFIX = \\\\# comment", obs)
  check("prefix: an escaped backslash before a comment is a backslash", obs["prefix"], "\\")
  parser_observe("define .RECIPEPREFIX", obs)
  check("prefix: a define is not known (its value is on the next lines)", obs["prefix"], "")
  parser_observe(".RECIPEPREFIX ?= +", obs)
  check("prefix: ?= does not change it (.RECIPEPREFIX is always defined)", obs["prefix"], "")
  parser_observe("V := 1", obs)
  check("prefix: another line assigns none", obs["prefix"], "")
  check("prefix: a recipe line does not change it",
        trace_lines("t:|\t.RECIPEPREFIX = >|\t## still a recipe line|u:", "\t"), "100 100 100 100")

  split("", state)
  state["r"] = 1
  state["p"] = "\t"
  parser_observe("\techo", obs)
  check("parser_kind: a rule is open and the line starts with the prefix",
        parser_kind(state, obs), "recipe")
  parser_observe("V := 1", obs)
  check("parser_kind: otherwise the observed kind of the line", parser_kind(state, obs),
        "assignment")
  state["r"] = 0
  parser_observe("\tV := 1", obs)
  check("parser_kind: no rule is open", parser_kind(state, obs), "assignment")

  parser_init("\t", state, memory)
  parser_join_init(joiner)
  parser_join("##@ s", 1, joiner)
  parser_process(joiner["line"], joiner["start"], state, memory, context, obs, derived)
  parser_join("## d", 2, joiner)
  parser_process(joiner["line"], joiner["start"], state, memory, context, obs, derived)
  parser_join("t: \\", 3, joiner)
  parser_join_init(joiner)
  parser_file_start(state, memory)
  check("file start: the doc is dropped, with its text, the section carries over",
        state["d"] " " memory["dn"] " " state["s"] " " memory["sn"], "0 0 1 1")
  check("file start: a line continued at the end of a file is dropped", joiner["joining"], 0)
}

# the pending text (D and S) after each physical line of text (lines separated by |), as
# D/S with the lines of each joined by +
function trace_memory(text,
                      state, memory, joiner, context, lines, n, k, obs, derived, out) { #locals
  parser_init("\t", state, memory)
  parser_join_init(joiner)
  n = split(text, lines, "|")
  out = ""
  for (k = 1; k <= n; k++) {
    if (parser_join(lines[k], k, joiner)) {
      parser_process(joiner["line"], joiner["start"], state, memory, context, obs, derived)
      out = out " " parser_memory_lines(memory, "doc", memory["dn"]) "/" \
            parser_memory_lines(memory, "section", memory["sn"])
    }
  }
  gsub(/\n/, "+", out)
  return substr(out, 2)
}

function test_parser_memory() {
  check("memory: doc and section lines are added without their tags",
        trace_memory("##@ s1|## d1|##! d2|##@ s2"), "/s1 d1/s1 d1+d2/s1 d1+d2/s1+s2")
  check("memory: a directive drops the doc, an undocumented anchor keeps the section",
        trace_memory("##@ s|## d|include x|t:"), "/s d/s /s /s")
  check("memory: a special rule keeps the doc",
        trace_memory("## d|.PHONY: t"), "d/ d/")
  check("memory: a documented anchor takes the doc and the section",
        trace_memory("##@ s|## d|t:"), "/s d/s /")
  check("memory: an inline doc takes the section, not the text of the doc",
        trace_memory("##@ s|t: ## i"), "/s /")
  init_globals()
}

# the doc, tag and section (or <none>) of the last anchor recorded from the lines of text
# (separated by |)
function recorded(text,
                  state, memory, joiner, context, lines, n, k, obs, derived) { #locals
  init_globals()
  parser_init("\t", state, memory)
  parser_join_init(joiner)
  n = split(text, lines, "|")
  for (k = 1; k <= n; k++) {
    if (parser_join(lines[k], k, joiner)) {
      parser_process(joiner["line"], joiner["start"], state, memory, context, obs, derived)
    }
  }
  return last_record()
}

function test_parser_records() {
  check("record: the pending doc, with the tag of its first line, and the section",
        recorded("##@ s|##! d1|## d2|t:"), "d1\nd2|attention|s")
  check("record: the pending doc wins over the inline doc", recorded("## d|t: ##% i"),
        "d|default|<none>")
  check("record: the inline doc, without a pending doc", recorded("t: ##% i"),
        "i|deprecated|<none>")
  check("record: an empty section is a section", recorded("##@|t: ## i"), "i|default|")
  check("record: the one blank after the tag is removed, with or without it the same text",
        recorded("##d1|## d2|t: ##i") "/" recorded("##   d|t:"),
        "d1\nd2|default|<none>/  d|default|<none>")
  init_globals()
}

BEGIN {
  # line -> obs: the observations, the lexical layer
  test_parser_observe()
  test_parser_mask()
  test_parser_special_rules()
  test_parser_qualifiers()
  test_parser_variable_names()
  test_parser_inline_docs()
  test_parser_double_colon()
  test_parser_grouped()
  test_parser_load()
  test_parser_get_doc_tag()
  test_parser_tag_meaning()

  # (state, obs) -> state, memory and record: the equations of the note
  test_parser_step()
  test_parser_blank()
  test_parser_carry()
  test_parser_record_anchor()
  test_parser_form_target_name()
  test_parser_count_double_colon()
  test_parser_record_assignment()
  test_parser_resolve_assignments()
  test_records_read_assignment()

  # physical lines -> logical lines: the input of the model
  test_parser_join()

  # lines -> state, memory and records: the whole parser, from lines of text
  test_parser_states()
  test_parser_memory()
  test_parser_records()
  done()
}
