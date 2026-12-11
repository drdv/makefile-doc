# Check the section Rendering of the script: what is displayed (render_prepare), and
# its layout (render_documentation).

# ---------------------------------------------------------------------------------------
# interface -> DISPLAY: what is displayed (render_prepare)
# ---------------------------------------------------------------------------------------

# Start a check from the settings of a run without options and without colors: the
# defaults of opt_process and fmt_init. The options set by a previous check are cleared.
function default_settings() {
  init_globals()
  HIDE_VARS = HIDE_DEPRECATED = PADDING = OFFSET = DOC_COLUMN = WARN = ""
  OUTPUT_FORMAT = PALETTE = ""
  SUBST = RECIPEPREFIX = ""
  COLOR_DEFAULT = COLOR_ATTENTION = COLOR_DEPRECATED = COLOR_SECTION = COLOR_BACKTICKS = ""
  COLOR = 0
  opt_process()
  fmt_init()
}

# add a record to the interface, as the parser does (section "": none)
function add_anchor(kind, name, tag, doc, section) {
  parser_add_anchor(kind, name, doc, tag, section != "", section, 0, "")
}

# the displayed names, in order, separated by spaces
function displayed_names(k, names) { #locals
  for (k = 1; k <= DISPLAY_COUNT; k++) {
    names = k == 1 ? DISPLAY[k, "name"] : names " " DISPLAY[k, "name"]
  }
  return names
}

# a variable, a target documented twice, and a deprecated target in between
function add_anchors() {
  add_anchor("variable", "V", "##", " v", " S1")
  add_anchor("target", "t", "##", " first", "")
  add_anchor("target", "old", "##%", " deprecated", " S2")
  add_anchor("target", "t", "##!", " second", "")
}

function test_render_prepare() {
  default_settings()
  add_anchors()
  render_prepare()
  check("render_prepare: the targets, then the variables, each once, at their last definition",
        displayed_names(), "old t V")
  check("render_prepare: the last definition gives the doc and tag",
        DISPLAY[2, "doc"] " " DISPLAY[2, "tag"], " second ##!")
  check("render_prepare: a section goes to the next displayed anchor of each kind",
        DISPLAY[1, "section"] "|" (("2", "section") in DISPLAY) "|" DISPLAY[3, "section"],
        " S2|0| S1")
  check("render_prepare: the sections are numbered, the same for a target and a variable",
        DISPLAY[1, "section_id"] DISPLAY[3, "section_id"], "21")

  default_settings()
  HIDE_VARS = 1
  HIDE_DEPRECATED = 1
  add_anchors()
  render_prepare()
  check("render_prepare: hidden anchors are left out", displayed_names(), "t")
  check("render_prepare: a section skips hidden anchors",
        DISPLAY[1, "section"], " S2")

  default_settings()
  HIDE_VARS = 1
  add_anchor("variable", "V", "##", " v", " S")
  add_anchor("target", "t", "##", " doc", "")
  render_prepare()
  check("render_prepare: a section first given to a hidden variable still goes to a target",
        DISPLAY[1, "section"], " S")

  default_settings()
  HIDE_DEPRECATED = 1
  add_anchor("target", "old", "##%", " deprecated", " S1")
  add_anchor("target", "t1", "##", " one", " S2")
  add_anchor("target", "t2", "##", " two", "")
  render_prepare()
  check("render_prepare: a section with no displayed anchor before the next one is dropped",
        DISPLAY[1, "section"] "|" (("2", "section") in DISPLAY), " S2|0")

  default_settings()
  add_anchor("target", "build", "##", " one", " S1")
  add_anchor("target", "test", "##", " test", "")
  add_anchor("target", "build", "##", " two", " S2")
  render_prepare()
  check("render_prepare: a section skips the earlier definitions of an anchor",
        displayed_names() "|" DISPLAY[1, "section"] "|" DISPLAY[2, "section"],
        "test build| S1| S2")

  default_settings()
  opt_process_subst("$(T):T")
  add_anchor("target", "$(T)", "##", " doc", "")
  render_prepare()
  check("render_prepare: the label is the displayed name", DISPLAY[1, "label"], "T")

  default_settings()
  parser_add_anchor("variable", "V", " doc", "##", 0, "", 1, "")
  render_prepare()
  check("render_prepare: the label of a variable set with override",
        DISPLAY[1, "name"] "|" DISPLAY[1, "label"], "V|V (fixed)")
}

function test_render_apply_subst() {
  default_settings()
  opt_process_subst("t$(D):out;d$(D):doc;$(A):$(B);$(B):b")
  check("render_apply_subst: every occurrence", render_apply_subst("$(D)/a $(D)/b", "t"),
        "out/a out/b")
  check("render_apply_subst: the value of the scope", render_apply_subst("$(D)/a", "d"), "doc/a")
  check("render_apply_subst: not in the scope", render_apply_subst("$(D)/a", "v"), "$(D)/a")
  check("render_apply_subst: a value is not substituted again",
        render_apply_subst("$(A) $(B)", "v"), "$(B) b")
  check("render_apply_subst: a reference inside a longer one",
        render_apply_subst("$(X_$(B))", "v"), "$(X_b)")
  check("render_apply_subst: $$ is an escaped $",
        render_apply_subst("$$(D) $$$(D) $$", "t"), "$$(D) $$out $$")
  check("render_apply_subst: a $ at the end", render_apply_subst("a$", "t"), "a$")
}

function test_render_warn_unmatched_subst() {
  default_settings()
  HIDE_VARS = 1
  add_anchor("target", "$(T)", "##", " doc", "")
  add_anchor("variable", "V", "##", " uses $(D)", " section $(S)")
  opt_process_subst("t$(T):t;v$(T):x;d$(D):d;t$(D):x;d$(S):s;$(N):n")
  render_warn_unmatched_subst()
  check("render_warn_unmatched_subst: a reference outside its scope or nowhere (also if hidden)",
        stderr_text(),
        "makefile-doc: warning: SUBST: $(T) matches nothing in the scope v\n" \
        "makefile-doc: warning: SUBST: $(D) matches nothing in the scope t\n" \
        "makefile-doc: warning: SUBST: $(N) matches nothing in the scope tvd\n")

  default_settings()
  add_anchor("target", "t", "##", " uses $(A), $$(E) and $(P_$(Q))", "")
  opt_process_subst("$(A):$(B);$(B):b;$(E):e;$(P_$(Q)):p;$(Q):q")
  render_warn_unmatched_subst()
  check("render_warn_unmatched_subst: only the references that are replaced match",
        stderr_text(),
        "makefile-doc: warning: SUBST: $(B) matches nothing in the scope tvd\n" \
        "makefile-doc: warning: SUBST: $(E) matches nothing in the scope tvd\n" \
        "makefile-doc: warning: SUBST: $(Q) matches nothing in the scope tvd\n")
}

# ---------------------------------------------------------------------------------------
# DISPLAY -> text: the layout (render_documentation)
# ---------------------------------------------------------------------------------------

function test_render_substitute_backticks() {
  default_settings()
  COLOR_BACKTICKS_CODE = ">>>"
  COLOR_RESET_CODE = "<<<"

  check("render_substitute_backticks: two regions",
        render_substitute_backticks("this `is` a test `x` and", ">>>"),
        "this >>>is<<< a test >>>x<<< and")
  check("render_substitute_backticks: regions are paired from the left",
        render_substitute_backticks("`this `is` a test `x` and`", ">>>"),
        ">>>this <<<is>>> a test <<<x>>> and<<<")
  check("render_substitute_backticks: inside braces",
        render_substitute_backticks("{`1`, `2`, `3`}", ">>>"),
        "{>>>1<<<, >>>2<<<, >>>3<<<}")
  check("render_substitute_backticks: region with a space",
        render_substitute_backticks("empty ` ` region", ">>>"),
        "empty >>> <<< region")
  check("render_substitute_backticks: empty region is left as is",
        render_substitute_backticks("empty `` region", ">>>"),
        "empty `` region")
}

# render_display_block and render_display_tag: the blocks of the DISPLAY format
function test_render_display() {
  check("render_display_tag: ##", render_display_tag("##"), "default")
  check("render_display_tag: ##!", render_display_tag("##!"), "attention")
  check("render_display_tag: ##%", render_display_tag("##%"), "deprecated")

  default_settings()
  OUTPUT_FORMAT = "DISPLAY"
  fmt_init()
  add_anchor("target", "t", "##!", "x <y>", " S ")
  render_prepare()
  check("render_display_block: kind, name, tag, the doc, the section",
        render_display_block(1, 1),
        "kind:target\nname:t\ntag:attention\nsection_id:1\ndoc:x <y>\nsection: S\n")

  default_settings()
  add_anchor("variable", "V", "##", "", "")
  render_prepare()
  check("render_display_block: an empty doc, no section", render_display_block(1, 0),
        "kind:variable\nname:V\ntag:default\nsection_id:0\ndoc:\n")
}

# render_doc: the doc after the name, its lines aligned
function test_render_doc() {
  default_settings()
  check("render_doc: the lines aligned with the first one (width 1)",
        render_doc("a\nb", 1), "   a\n    b")
  COLOR_BACKTICKS_CODE = "<b>"
  COLOR_RESET_CODE = "</b>"
  check("render_doc: a span in backticks across lines does not color the indentation",
        render_doc("see `foo\nbar` here", 1), "   see <b>foo</b>\n    <b>bar</b> here")
}

# one DISPLAY record (no section)
function display_record(label, tag, doc) {
  DISPLAY_COUNT = 1
  DISPLAY[1, "label"] = label
  DISPLAY[1, "tag"] = tag
  DISPLAY[1, "doc"] = doc
}

# render_anchor: one DISPLAY record in, its text out (no colors)
function test_render_anchor() {
  default_settings()
  PADDING = "."
  display_record("t", "##", "doc")
  check("render_anchor: the label padded to the width, then the doc", render_anchor(1, 3),
        "t..   doc\n")
  DISPLAY[1, "doc"] = "line 1\nline 2"
  check("render_anchor: the next lines of the doc are aligned with the first one",
        render_anchor(1, 3), "t..   line 1\n      line 2\n")
  DISPLAY[1, "section"] = "S"
  DISPLAY[1, "doc"] = "doc"
  check("render_anchor: the section above", render_anchor(1, 3), "S\nt..   doc\n")
  DISPLAY[1, "section"] = ""
  check("render_anchor: an empty section is a blank line", render_anchor(1, 3),
        "\nt..   doc\n")
  delete DISPLAY[1, "section"]
  display_record("long", "##", "line 1\nline 2")
  check("render_anchor: a label wider than the column, its doc on the next line",
        render_anchor(1, 2), "long\n     line 1\n     line 2\n")
}

function test_render_documentation() {
  default_settings()
  PADDING = "."
  add_anchor("variable", "VAR", "##", "v", "S")
  add_anchor("target", "t", "##", "doc", "")
  render_prepare()
  check("render_documentation: the targets, then the variables (no colors)",
        render_documentation(),
        "------------------\n" \
        "Available targets:\n" \
        "------------------\n" \
        "S\n" \
        "t..   doc\n" \
        "\n" \
        "------------------\n" \
        "Variables:\n" \
        "------------------\n" \
        "S\n" \
        "VAR   v\n" \
        "------------------\n")

  default_settings()
  check("render_documentation: nothing displayed", render_documentation(), "")
}

BEGIN {
  # interface -> DISPLAY: what is displayed (render_prepare)
  test_render_prepare()
  test_render_apply_subst()
  test_render_warn_unmatched_subst()

  # DISPLAY -> text: the layout (render_documentation)
  test_render_substitute_backticks()
  test_render_doc()
  test_render_display()
  test_render_anchor()
  test_render_documentation()
  done()
}
