# Check the sections Rules resolution, Rendering and Layout of the script: what is displayed
# (resolve_prepare), the display records, and the default layout (layout_default_document).

# ---------------------------------------------------------------------------------------
# interface -> DISPLAY: what is displayed (resolve_prepare)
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

# add a record to ANCHORS, as the parser does (section "": none, grouped and rule: optional)
function add_anchor(kind, name, tag, doc, section, grouped, rule) {
  parser_add_anchor(kind, name, grouped ? 1 : 0, rule "", doc, tag, section != "", section, 0, 0)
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
  add_anchor("variable", "V", "default", " v", " S1")
  add_anchor("target", "t", "default", " first", "")
  add_anchor("target", "old", "deprecated", " deprecated", " S2")
  add_anchor("target", "t", "attention", " second", "")
}

function test_resolve_prepare() {
  default_settings()
  add_anchors()
  resolve_prepare()
  check("resolve_prepare: each anchor once, in the order of their last definition",
        displayed_names(), "V old t")
  check("resolve_prepare: the last definition gives the doc and tag",
        DISPLAY[3, "doc"] " " DISPLAY[3, "tag"], " second attention")
  check("resolve_prepare: a section goes to the next displayed anchor of each kind",
        DISPLAY[1, "section"] "|" DISPLAY[2, "section"] "|" (("3", "section") in DISPLAY),
        " S1| S2|0")
  check("resolve_prepare: the sections are numbered, the same for a target and a variable",
        DISPLAY[1, "section_id"] DISPLAY[2, "section_id"], "12")
  check("resolve_prepare: an anchor without a section has the section_id of the one above it",
        DISPLAY[3, "section_id"], "2")

  default_settings()
  HIDE_VARS = 1
  HIDE_DEPRECATED = 1
  add_anchors()
  resolve_prepare()
  check("resolve_prepare: hidden anchors are left out", displayed_names(), "t")
  check("resolve_prepare: a section skips hidden anchors",
        DISPLAY[1, "section"], " S2")

  default_settings()
  HIDE_VARS = 1
  add_anchor("variable", "V", "default", " v", " S")
  add_anchor("target", "t", "default", " doc", "")
  resolve_prepare()
  check("resolve_prepare: a section first given to a hidden variable still goes to a target",
        DISPLAY[1, "section"], " S")

  default_settings()
  HIDE_DEPRECATED = 1
  add_anchor("target", "old", "deprecated", " deprecated", " S1")
  add_anchor("target", "t1", "default", " one", " S2")
  add_anchor("target", "t2", "default", " two", "")
  resolve_prepare()
  check("resolve_prepare: a section with no displayed anchors before the next one is dropped",
        DISPLAY[1, "section"] "|" (("2", "section") in DISPLAY), " S2|0")

  default_settings()
  add_anchor("target", "build", "default", " one", " S1")
  add_anchor("target", "test", "default", " test", "")
  add_anchor("target", "build", "default", " two", " S2")
  resolve_prepare()
  check("resolve_prepare: a section skips the earlier definitions of an anchor",
        displayed_names() "|" DISPLAY[1, "section"] "|" DISPLAY[2, "section"],
        "test build| S1| S2")

  default_settings()
  opt_process_subst("$(T):T")
  add_anchor("target", "$(T)", "default", " doc", "")
  resolve_prepare()
  check("resolve_prepare: the label is the displayed name", DISPLAY[1, "label"], "T")

  default_settings()
  parser_add_anchor("variable", "V", 0, "", " doc", "default", 0, "", 1, 0)
  resolve_prepare()
  check("resolve_prepare: the label of a variable set with override",
        DISPLAY[1, "name"] "|" DISPLAY[1, "label"], "V|V (fixed)")

  default_settings()
  opt_process_subst("$(T):T")
  add_anchor("target", "$(T) b", "default", " doc", "", 1, 2)
  resolve_prepare()
  check("resolve_prepare: the name and the label of grouped double-colon targets, after SUBST",
        DISPLAY[1, "name"] "|" DISPLAY[1, "label"] "|" DISPLAY[1, "grouped"] "|" \
        DISPLAY[1, "rule"], "T b|T b&~2|1|2")
}

function test_resolve_apply_subst() {
  default_settings()
  opt_process_subst("t$(D):out;d$(D):doc;$(A):$(B);$(B):b")
  check("resolve_apply_subst: every occurrence", resolve_apply_subst("$(D)/a $(D)/b", "t"),
        "out/a out/b")
  check("resolve_apply_subst: the value of the scope", resolve_apply_subst("$(D)/a", "d"), "doc/a")
  check("resolve_apply_subst: not in the scope", resolve_apply_subst("$(D)/a", "v"), "$(D)/a")
  check("resolve_apply_subst: a value is not substituted again",
        resolve_apply_subst("$(A) $(B)", "v"), "$(B) b")
  check("resolve_apply_subst: a reference inside a longer one",
        resolve_apply_subst("$(X_$(B))", "v"), "$(X_b)")
  check("resolve_apply_subst: $$ is an escaped $",
        resolve_apply_subst("$$(D) $$$(D) $$", "t"), "$$(D) $$out $$")
  check("resolve_apply_subst: a $ at the end", resolve_apply_subst("a$", "t"), "a$")
}

function test_resolve_warn_unmatched_subst() {
  default_settings()
  HIDE_VARS = 1
  add_anchor("target", "$(T)", "default", " doc", "")
  add_anchor("variable", "V", "default", " uses $(D)", " section $(S)")
  opt_process_subst("t$(T):t;v$(T):x;d$(D):d;t$(D):x;d$(S):s;$(N):n")
  resolve_warn_unmatched_subst()
  check("resolve_warn_unmatched_subst: a reference outside its scope or nowhere (also if hidden)",
        stderr_text(),
        "makefile-doc: warning: SUBST: $(T) matches nothing in the scope v\n" \
        "makefile-doc: warning: SUBST: $(D) matches nothing in the scope t\n" \
        "makefile-doc: warning: SUBST: $(N) matches nothing in the scope tvd\n")

  default_settings()
  add_anchor("target", "t", "default", " uses $(A), $$(E) and $(P_$(Q))", "")
  opt_process_subst("$(A):$(B);$(B):b;$(E):e;$(P_$(Q)):p;$(Q):q")
  resolve_warn_unmatched_subst()
  check("resolve_warn_unmatched_subst: only the references that are replaced match",
        stderr_text(),
        "makefile-doc: warning: SUBST: $(B) matches nothing in the scope tvd\n" \
        "makefile-doc: warning: SUBST: $(E) matches nothing in the scope tvd\n" \
        "makefile-doc: warning: SUBST: $(Q) matches nothing in the scope tvd\n")
}

# ---------------------------------------------------------------------------------------
# DISPLAY -> display records (render_display_record)
# ---------------------------------------------------------------------------------------

# render_display_record: the blocks of the display records
function test_render_display_record() {
  default_settings()
  OUTPUT_FORMAT = "DISPLAY_RECORDS"
  fmt_init()
  add_anchor("target", "t", "attention", "x <y>", " S ")
  resolve_prepare()
  check("render_display_record: kind, name, label, tag, the doc, the section",
        render_display_record(1),
        "kind:target\nname:t\nlabel:t\ntag:attention\nsection_id:1\ndoc:x <y>\nsection: S\n")

  default_settings()
  add_anchor("variable", "V", "default", "", "")
  resolve_prepare()
  check("render_display_record: an empty doc, no section", render_display_record(1),
        "kind:variable\nname:V\nlabel:V\ntag:default\nsection_id:0\ndoc:\n")

  default_settings()
  add_anchor("target", "a b", "default", "", "", 1, 2)
  parser_add_anchor("variable", "V", 0, "", "", "default", 0, "", 1, 0)
  resolve_prepare()
  check("render_display_record: grouped and rule", render_display_record(1),
        "kind:target\nname:a b\nlabel:a b&~2\ngrouped:1\nrule:2\ntag:default\n" \
        "section_id:0\ndoc:\n")
  check("render_display_record: fixed", render_display_record(2),
        "kind:variable\nname:V\nlabel:V (fixed)\ntag:default\nfixed:1\nsection_id:0\ndoc:\n")
}

# ---------------------------------------------------------------------------------------
# DISPLAY -> text: the default layout (layout_default_document)
# ---------------------------------------------------------------------------------------

function test_layout_substitute_backticks() {
  default_settings()
  COLOR_BACKTICKS_CODE = ">>>"
  COLOR_RESET_CODE = "<<<"

  check("layout_substitute_backticks: two regions",
        layout_substitute_backticks("this `is` a test `x` and", ">>>"),
        "this >>>is<<< a test >>>x<<< and")
  check("layout_substitute_backticks: regions are paired from the left",
        layout_substitute_backticks("`this `is` a test `x` and`", ">>>"),
        ">>>this <<<is>>> a test <<<x>>> and<<<")
  check("layout_substitute_backticks: inside braces",
        layout_substitute_backticks("{`1`, `2`, `3`}", ">>>"),
        "{>>>1<<<, >>>2<<<, >>>3<<<}")
  check("layout_substitute_backticks: region with a space",
        layout_substitute_backticks("empty ` ` region", ">>>"),
        "empty >>> <<< region")
  check("layout_substitute_backticks: empty region is left as is",
        layout_substitute_backticks("empty `` region", ">>>"),
        "empty `` region")
}

# layout_section: the section in the output format
function test_layout_section() {
  default_settings()
  COLOR_SECTION_CODE = "<s>"
  COLOR_RESET_CODE = "</s>"
  check("layout_section: without its trailing blanks, in the section color",
        layout_section("S  "), "<s>S</s>")
  check("layout_section: an empty line is not colored", layout_section(""), "")
}

# layout_doc: the doc in the output format, its lines kept
function test_layout_doc() {
  default_settings()
  OUTPUT_FORMAT = "HTML"
  fmt_init()
  COLOR_BACKTICKS_CODE = "<b>"
  COLOR_RESET_CODE = "</b>"
  check("layout_doc: escaped, then the text in backticks colored",
        layout_doc("a < `b`\nc"), "a &lt; <b>b</b>\nc")
}

# layout_default_doc: the doc after the name, its lines aligned
function test_layout_default_doc() {
  default_settings()
  check("layout_default_doc: the lines aligned with the first one (width 1)",
        layout_default_doc("a\nb", 1), "   a\n    b")
  COLOR_BACKTICKS_CODE = "<b>"
  COLOR_RESET_CODE = "</b>"
  check("layout_default_doc: a span in backticks across lines does not color the indentation",
        layout_default_doc("see `foo\nbar` here", 1), "   see <b>foo</b>\n    <b>bar</b> here")
}

# one DISPLAY record (no section)
function display_record(label, tag, doc) {
  DISPLAY_COUNT = 1
  DISPLAY[1, "label"] = label
  DISPLAY[1, "tag"] = tag
  DISPLAY[1, "doc"] = doc
}

# layout_default_anchor: one DISPLAY record in, its text out (no colors)
function test_layout_default_anchor() {
  default_settings()
  PADDING = "."
  display_record("t", "default", "doc")
  check("layout_default_anchor: the label padded to the width, then the doc",
        layout_default_anchor(1, 3), "t..   doc\n")
  DISPLAY[1, "doc"] = "line 1\nline 2"
  check("layout_default_anchor: the next lines of the doc are aligned with the first one",
        layout_default_anchor(1, 3), "t..   line 1\n      line 2\n")
  DISPLAY[1, "section"] = "S"
  DISPLAY[1, "doc"] = "doc"
  check("layout_default_anchor: the section above", layout_default_anchor(1, 3), "S\nt..   doc\n")
  DISPLAY[1, "section"] = ""
  check("layout_default_anchor: an empty section is a blank line", layout_default_anchor(1, 3),
        "\nt..   doc\n")
  delete DISPLAY[1, "section"]
  display_record("long", "default", "line 1\nline 2")
  check("layout_default_anchor: a label wider than the column, its doc on the next line",
        layout_default_anchor(1, 2), "long\n     line 1\n     line 2\n")
}

function test_layout_default_document() {
  default_settings()
  PADDING = "."
  add_anchor("variable", "VAR", "default", "v", "S")
  add_anchor("target", "t", "default", "doc", "")
  resolve_prepare()
  check("layout_default_document: the targets, then the variables (no colors)",
        layout_default_document(),
        "----------\n" \
        "Targets:\n" \
        "----------\n" \
        "S\n" \
        "t..   doc\n" \
        "\n" \
        "----------\n" \
        "Variables:\n" \
        "----------\n" \
        "S\n" \
        "VAR   v\n" \
        "----------\n")

  default_settings()
  check("layout_default_document: nothing displayed", layout_default_document(), "")
}

BEGIN {
  # interface -> DISPLAY: what is displayed (resolve_prepare)
  test_resolve_prepare()
  test_resolve_apply_subst()
  test_resolve_warn_unmatched_subst()

  # DISPLAY -> display records
  test_render_display_record()

  # DISPLAY -> text: the default layout (layout_default_document)
  test_layout_substitute_backticks()
  test_layout_section()
  test_layout_doc()
  test_layout_default_doc()
  test_layout_default_anchor()
  test_layout_default_document()
  done()
}
