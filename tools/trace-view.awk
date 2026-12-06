# Print how the parser reads each logical line of a Makefile, in the format of
# test/bin/make-trace (see test/containers/make-4.4.1-trace.patch), so that the two outputs can
# be compared with diff:
#
#   diff <(test/bin/make-trace -s -qrR -f Makefile SHELL=false 3>&1 >/dev/null 2>/dev/null) \
#        <(awk -f tools/trace-view.awk -f makefile-doc.awk Makefile)
#
# For each logical line, a block of `key: value` lines:
#
#   line:        the number of its first physical line
#   line_kind:   its kind k_i, in the words of make-trace: a doc, a section and a banner are
#                neutral (comments), and a special rule is a rule
#   anchor_kind: target or variable, and anchor_name: [NAME], if the line has an anchor (all
#                anchors, documented or not; the targets of a special rule too)
#   comment:     [TEXT], the comment of the line, if any: for a line without an anchor, the
#                text from the first # that is not escaped or in a reference (the parser has no
#                comment field for it); a recipe line has none
#   rule_open:   whether a rule is open before the line (r_{i-1})
#   prefix:      the recipe prefix before the line (p_{i-1}), a tab shown as \t
#   masked:      [TEXT], the line as the parser searches it (parser_mask), only with
#                -v TRACE_MASKED=1: make-trace has no such key
#
# The state is the one before the line, as in make-trace, where a rule line changes it while it
# is read. GNU Make labels some lines that the parser reads as ordinary lines: define body (the
# lines of a define) and ignored (the lines of a false branch of a conditional).
#
# trace-view.awk should be loaded before the script, so that its rule sees each physical line
# before the script parses it (its END runs first, and its exit skips the END of
# makefile-doc.awk). Give one Makefile: the line numbers start again in each file, with no header.

BEGIN {
  SPEC_PENDING = 0 # a logical line is waiting to be printed (when it is complete)
  SPEC_START = 0   # the number of its first physical line
  SPEC_R = 0       # the state before it
  SPEC_P = ""
  if (TRACE_MASKED == "") {
    TRACE_MASKED = 0
  }
}

# Print the block of the logical line that the script has just parsed (text is its text).
function spec_print(text,
                    k, kind, anchor_kind, anchor_name, comment, scan, c) { #locals
  k = PARSER_DERIVED["k"]
  kind = k
  anchor_kind = PARSER_OBS["anchor_kind"]
  anchor_name = PARSER_OBS["anchor_name"]
  comment = PARSER_OBS["comment"]
  if (k == "recipe") {
    anchor_kind = ""
    comment = ""
  } else if (k == "doc" || k == "section" || k == "banner") {
    kind = "neutral"
  } else if (k == "special rule") {
    kind = "rule"
    parser_scan(text, scan)
    anchor_name = array_get(scan, "anchor_name")
    anchor_kind = anchor_name == "" ? "" : "target" # a rule without targets has none
    comment = array_get(scan, "comment")
  }
  if (anchor_kind == "" && k != "recipe") {
    c = index(parser_mask(text), "#")
    comment = c ? substr(text, c) : ""
  }

  printf("line:        %d\n", SPEC_START)
  printf("line_kind:   %s\n", kind)
  if (anchor_kind != "") {
    printf("anchor_kind: %s\n", anchor_kind)
    printf("anchor_name: [%s]\n", anchor_name)
  }
  if (comment != "") {
    printf("comment:     [%s]\n", comment)
  }
  printf("rule_open:   %d\n", SPEC_R)
  printf("prefix:      %s\n", SPEC_P == "\t" ? "\\t" : SPEC_P)
  if (TRACE_MASKED) {
    printf("masked:      [%s]\n", parser_mask(text))
  }
  printf("\n")
  SPEC_PENDING = 0
}

{
  # the previous physical line ended a logical line, or ended the file with a backslash
  if (SPEC_PENDING && FNR == 1 && PARSER_JOINER["joining"]) {
    parser_file_end()
    spec_print(PARSER_JOINER["pending"])
  } else if (SPEC_PENDING && !PARSER_JOINER["joining"]) {
    spec_print(PARSER_JOINER["line"])
  }

  # this physical line starts a logical line: keep the state before it (at the first line of a
  # file, the script resets r after this rule)
  if (!SPEC_PENDING) {
    SPEC_START = FNR
    SPEC_R = FNR == 1 ? 0 : PARSER_STATE["r"]
    SPEC_P = PARSER_STATE["p"]
    SPEC_PENDING = 1
  }
}

END {
  if (SPEC_PENDING) {
    if (PARSER_JOINER["joining"]) {
      parser_file_end() # a line continued at the end of the file
      spec_print(PARSER_JOINER["pending"])
    } else {
      spec_print(PARSER_JOINER["line"])
    }
  }
  exit
}
