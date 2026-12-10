#!/usr/bin/awk -f
# Render the DISPLAY output of makefile-doc as a tree:
#
#   awk -v OUTPUT_FORMAT=display -f makefile-doc.awk Makefile | awk -f misc/render/tree.awk
#
# Targets and Variables are the roots, their sections the branches, and the anchors the leaves
# (the anchors before the first section hang from the root). The docs are aligned.

BEGIN {
  RS = "" # a record is a block
  FS = "\n"
  OFFSET = 3
  BRANCH = "├── "
  LAST_BRANCH = "└── "
  PIPE = "│   "
  BLANK = "    "
}

NR == 1 { next } # the header

{
  read_anchor(++ANCHOR_COUNT)
}

END {
  add_root("target", "Targets")
  add_root("variable", "Variables")
  print_tree()
}

# Read the block of anchor k into
#
#   ANCHORS[k, key]:     the value of kind and name
#   DOC[k, i]:           line i of its doc, i = 1..DOC_COUNT[k]
#   SECTION[k, i]:       line i of its section, i = 1..SECTION_COUNT[k] (0: no section)
function read_anchor(k,
                     i, colon, key, value) { #locals
  DOC_COUNT[k] = SECTION_COUNT[k] = 0
  for (i = 1; i <= NF; i++) {
    colon = index($i, ":")
    key = substr($i, 1, colon - 1)
    value = substr($i, colon + 1)
    if (key == "doc") {
      DOC[k, ++DOC_COUNT[k]] = value
    } else if (key == "section") {
      SECTION[k, ++SECTION_COUNT[k]] = value
    } else {
      ANCHORS[k, key] = value
    }
  }
}

# Add the root of the anchors of kind, if there are any, and widen WIDTH for their names.
#
# A node is a section with the anchors up to the next section, or a single anchor (a leaf).
#
# Update:
#   ROOT_HEADING[r], NODE_COUNT[r]:       root r = 1..ROOT_COUNT
#   LABEL[r, j, i], LABEL_COUNT[r, j]:    the non-empty section lines of node j (0: a leaf)
#   NODE[r, j, i], NODE_ANCHORS[r, j]:    the anchors of node j
function add_root(kind, heading,
                  r, j, k, i, n) { #locals
  r = ROOT_COUNT + 1
  j = 0
  for (k = 1; k <= ANCHOR_COUNT; k++) {
    if (ANCHORS[k, "kind"] != kind) {
      continue
    }
    n = 0
    for (i = 1; i <= SECTION_COUNT[k]; i++) {
      if (SECTION[k, i] != "") {
        LABEL[r, j + 1, ++n] = SECTION[k, i]
      }
    }
    if (n > 0 || j == 0 || LABEL_COUNT[r, j] == 0 || SECTION_COUNT[k] > 0) {
      j++
      LABEL_COUNT[r, j] = n
      NODE_ANCHORS[r, j] = 0
    }
    NODE[r, j, ++NODE_ANCHORS[r, j]] = k
    if ((LABEL_COUNT[r, j] ? 8 : 4) + length(ANCHORS[k, "name"]) > WIDTH) {
      WIDTH = (LABEL_COUNT[r, j] ? 8 : 4) + length(ANCHORS[k, "name"])
    }
  }
  if (j > 0) {
    ROOT_COUNT = r
    ROOT_HEADING[r] = heading
    NODE_COUNT[r] = j
  }
}

function print_tree(r, j, i, head, tail, last) { #locals
  for (r = 1; r <= ROOT_COUNT; r++) {
    print ROOT_HEADING[r]
    for (j = 1; j <= NODE_COUNT[r]; j++) {
      head = j == NODE_COUNT[r] ? LAST_BRANCH : BRANCH
      tail = j == NODE_COUNT[r] ? BLANK : PIPE
      if (!LABEL_COUNT[r, j]) {
        print_leaf(NODE[r, j, 1], head, tail, 4)
        continue
      }
      for (i = 1; i <= LABEL_COUNT[r, j]; i++) {
        print (i == 1 ? head : tail) LABEL[r, j, i]
      }
      for (i = 1; i <= NODE_ANCHORS[r, j]; i++) {
        last = i == NODE_ANCHORS[r, j]
        print_leaf(NODE[r, j, i], tail (last ? LAST_BRANCH : BRANCH),
                   tail (last ? BLANK : PIPE), 8)
      }
    }
  }
}

# Print anchor k: its name after prefix, then its doc, its next lines after continuation.
#
# indent is the width of prefix and continuation (their box characters take one column each).
function print_leaf(k, prefix, continuation, indent,
                    line, i) { #locals
  line = prefix ANCHORS[k, "name"] spaces(WIDTH + OFFSET - indent - length(ANCHORS[k, "name"])) \
         DOC[k, 1]
  sub(/ +$/, "", line)
  print line
  for (i = 2; i <= DOC_COUNT[k]; i++) {
    print continuation spaces(WIDTH + OFFSET - indent) DOC[k, i]
  }
}

function spaces(n,
                s) { #locals
  s = ""
  while (n-- > 0) {
    s = s " "
  }
  return s
}
