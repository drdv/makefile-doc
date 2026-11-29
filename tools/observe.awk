# Print the observations of each input line, in the format of test/parser.spec: a block of
# the keys that make-trace prints (line_kind, anchor_kind, anchor_name, comment), with the
# values in brackets.
#
# It is loaded after the script, with UNIT_TEST=1 so that the script neither checks the
# options nor parses or renders anything:
#
#   awk -v UNIT_TEST=1 -f makefile-doc.awk -f tools/observe.awk lines.txt
#
# Each input line is a logical line (no continuation).

{
  parser_observe($0, OBS)
  printf("line_kind:   %s\n", OBS["line_kind"])
  if (OBS["anchor_kind"] != "") {
    printf("anchor_kind: %s\n", OBS["anchor_kind"])
    printf("anchor_name: [%s]\n", OBS["anchor_name"])
  }
  if (OBS["comment"] != "") {
    printf("comment:     [%s]\n", OBS["comment"])
  }
  printf("\n")
}
