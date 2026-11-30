# Print the observations of each input line, in the format of test/parser.spec: a block of
# the keys that make-trace prints (line_kind, anchor_kind, anchor_name, comment), with the
# values in brackets, and the masked line that the searches run on (masked).
#
# It is loaded after the script, with LIBRARY=1 so that the script neither checks the
# options nor parses or renders anything:
#
#   awk -v LIBRARY=1 -f makefile-doc.awk -f tools/observe.awk lines.txt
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
  printf("masked:      [%s]\n", parser_mask($0))
  printf("\n")
}
