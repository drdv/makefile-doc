# Convert the DISPLAY_RECORDS output of makefile-doc to JSON:
#
#   awk -v OUTPUT_FORMAT=display_records -f makefile-doc.awk Makefile |
#     jq -Rs -f misc/render/json.jq
#
# The result is {"files": ..., "anchors": [...]}: each anchor has kind, name, label, tag,
# section_id (a number), doc (a list of lines) and section (a list of lines, or null), and
# grouped, rule and fixed when they are set.

# a block as a list of {k, v}, one per key:value line
def fields:
  split("\n")
  | map(select(. != "") | capture("^(?<k>[^:]*):(?<v>.*)$"));

# an anchor from its fields: doc and section collect their lines
def anchor:
  reduce .[] as $f ({doc: [], section: null};
  if $f.k == "doc" or $f.k == "section" then
    .[$f.k] += [$f.v]
  elif $f.k == "section_id" then
    .section_id = ($f.v | tonumber)
  else
    .[$f.k] = $f.v
  end);

split("\n\n")
  | map(select(test("\\S")) | fields)
  | {files: (.[0][] | select(.k == "files") | .v),
     anchors: [.[1:][] | anchor]}
