# The tree layout of makefile-doc.awk: the documentation as a tree.
#
#   awk [-v LAYOUT_TREE_GROUP=kind|section] -f makefile-doc.awk -f misc/layouts/tree_layout.awk \
#       Makefile ...
#
# With LAYOUT_TREE_GROUP=kind (the default), Targets and Variables are the roots, their sections
# the branches and the anchors the leaves. With section, the sections are the roots, each with a
# Targets and a Variables branch. The anchors before the first section are not in a section.
#
# The file must come after makefile-doc.awk: its BEGIN sets LAYOUT after init_globals, and its
# END prints DISPLAY after the END of the script has filled it (see the section Layout of the
# script). It follows the conventions of the script: its functions are layout_tree_* and its
# globals LAYOUT_TREE_*. PADDING and DOC_COLUMN are ignored.

# Set LAYOUT and check LAYOUT_TREE_GROUP and OUTPUT_FORMAT, as opt_process checks the options.
BEGIN {
  LAYOUT = "tree"
  LAYOUT_TREE_GROUP = LAYOUT_TREE_GROUP == "" ? "KIND" : toupper(LAYOUT_TREE_GROUP)
  if (!is_one_of(LAYOUT_TREE_GROUP, "KIND SECTION")) {
    opt_error("LAYOUT_TREE_GROUP should be " or_list("KIND SECTION"))
  }
  if (!is_one_of(OUTPUT_FORMAT, "ANSI HTML LATEX")) {
    opt_error("OUTPUT_FORMAT should be " or_list("ANSI HTML LATEX") " with the tree layout")
  }
  if (OPTION_ERRORS > 0) {
    ABORT = 1 # the END of the script exits without printing, and this END does not run
    exit 1
  }

  if (OUTPUT_FORMAT == "LATEX") {
    layout_tree_latex_packages()
  }

  LAYOUT_TREE_BRANCH = "├── "
  LAYOUT_TREE_LAST_BRANCH = "└── "
  LAYOUT_TREE_PIPE = "│   "
  LAYOUT_TREE_BLANK = "    "
  LAYOUT_TREE_NODE_COUNT = 0 # (see layout_tree_add_node)
}

END {
  printf("%s", layout_tree_document())
}

# Add to the LaTeX preamble the packages that draw the branches.
#
# The fonts have no box-drawing characters: pmboxdraw draws them. \ifPDFTeX comes from the
# iftex that the script loads.
function layout_tree_latex_packages(i) { #locals
  i = index(OUTPUT_HEADER, "\\begin{document}")
  OUTPUT_HEADER = substr(OUTPUT_HEADER, 1, i - 1) \
                  "\\usepackage{pmboxdraw}\n" \
                  "\\ifPDFTeX\\else\n" \
                  "  \\usepackage{newunicodechar}\n" \
                  "  \\newunicodechar{├}{\\textSFviii}\n" \
                  "  \\newunicodechar{└}{\\textSFii}\n" \
                  "  \\newunicodechar{│}{\\textSFxi}\n" \
                  "  \\newunicodechar{─}{\\textSFx}\n" \
                  "\\fi\n" \
                  substr(OUTPUT_HEADER, i)
}

# Return the documentation of the DISPLAY records as a tree, in the output format.
#
# The docs start OFFSET spaces after the widest of the branches and names.
function layout_tree_document(column) { #locals
  layout_tree_add_node(-1, "", 0) # node 0: the root, which is not printed
  if (LAYOUT_TREE_GROUP == "KIND") {
    layout_tree_group_by_kind("target")
    layout_tree_group_by_kind("variable")
  } else {
    layout_tree_group_by_section()
  }
  column = layout_tree_width(0, 0) + OFFSET
  return fmt_document(layout_tree_children(0, "", column))
}

# Add a node under the node parent, and return its number.
#
# text is the text of a root or a branch in the output format, and k the record of DISPLAY of a
# leaf (0 for a root or a branch).
#
# Update:
#   LAYOUT_TREE_TEXT[n]         the text of node n, n = 0..LAYOUT_TREE_NODE_COUNT - 1
#   LAYOUT_TREE_ANCHOR[n]       its record of DISPLAY (0 if it is not a leaf)
#   LAYOUT_TREE_CHILD[n, i]     its children, i = 1..LAYOUT_TREE_CHILD_COUNT[n], in order
function layout_tree_add_node(parent, text, k,
                              n) { #locals
  n = LAYOUT_TREE_NODE_COUNT++
  LAYOUT_TREE_TEXT[n] = text
  LAYOUT_TREE_ANCHOR[n] = k
  LAYOUT_TREE_CHILD_COUNT[n] = 0
  if (parent >= 0) {
    LAYOUT_TREE_CHILD[parent, ++LAYOUT_TREE_CHILD_COUNT[parent]] = n
  }
  return n
}

# Add the root of the anchors of kind, if there are any: their sections are its branches.
#
# An anchor goes under the last section above it, or under the root before the first section.
function layout_tree_group_by_kind(kind,
                                   k, root, parent, title) { #locals
  root = -1
  for (k = 1; k <= DISPLAY_COUNT; k++) {
    if (DISPLAY[k, "kind"] != kind) {
      continue
    }
    if (root < 0) {
      root = parent = layout_tree_add_node(0, layout_tree_heading(kind), 0)
    }
    if ((k, "section") in DISPLAY) {
      title = layout_tree_title(DISPLAY[k, "section"])
      parent = title == "" ? root : layout_tree_add_node(root, title, 0)
    }
    layout_tree_add_node(parent, "", k)
  }
}

# Add a root for each section, with a branch for its targets and one for its variables.
#
# The anchors before the first section, and those of a section with a blank title, have their
# branches at the top. The sections are in the order of their section_id.
function layout_tree_group_by_section(k, kind, ids, titles, current, last, s, title, root) { #locals
  # ids[k]: the section of the record k, which DISPLAY gives only on the first anchor of each
  # kind in a section
  current["target"] = current["variable"] = 0
  last = 0
  for (k = 1; k <= DISPLAY_COUNT; k++) {
    kind = DISPLAY[k, "kind"]
    if ((k, "section_id") in DISPLAY) {
      current[kind] = DISPLAY[k, "section_id"]
      titles[current[kind]] = DISPLAY[k, "section"]
    }
    ids[k] = current[kind]
    last = max(last, ids[k])
  }

  for (s = 0; s <= last; s++) {
    title = (s in titles) ? layout_tree_title(titles[s]) : ""
    root = title == "" ? 0 : layout_tree_add_node(0, title, 0)
    layout_tree_add_kind_branch(root, "target", s, ids)
    layout_tree_add_kind_branch(root, "variable", s, ids)
  }
}

# Add under parent a branch with the anchors of kind in the section s, if there are any.
function layout_tree_add_kind_branch(parent, kind, s, ids,
                                     k, branch) { #locals
  branch = -1
  for (k = 1; k <= DISPLAY_COUNT; k++) {
    if (DISPLAY[k, "kind"] == kind && ids[k] == s) {
      if (branch < 0) {
        branch = layout_tree_add_node(parent, layout_tree_heading(kind), 0)
      }
      layout_tree_add_node(branch, "", k)
    }
  }
}

# Return the heading of the anchors of kind.
function layout_tree_heading(kind) {
  return kind == "target" ? "Targets" : "Variables"
}

# Return the title of a section in the output format, without its blank lines ("" if all are).
#
# The blank lines that separate a section from the anchors in the default layout would break the
# lines of the tree.
function layout_tree_title(section,
                           n, lines, k, title) { #locals
  title = ""
  n = split(strip_trailing_blanks(section), lines, "\n")
  for (k = 1; k <= n; k++) {
    if (lines[k] != "") {
      title = title (title == "" ? "" : "\n") lines[k]
    }
  }
  return title == "" ? "" : layout_section(title)
}

# Return the width of the widest leaf under node n: its branches and its name.
#
# indent is the width of the branches before the children of n (0 for the root, whose children
# are not on a branch).
function layout_tree_width(n, indent,
                           i, child, width) { #locals
  width = 0
  for (i = 1; i <= LAYOUT_TREE_CHILD_COUNT[n]; i++) {
    child = LAYOUT_TREE_CHILD[n, i]
    if (LAYOUT_TREE_ANCHOR[child]) {
      width = max(width, indent + text_length(DISPLAY[LAYOUT_TREE_ANCHOR[child], "label"]))
    } else {
      width = max(width, layout_tree_width(child, indent + 4))
    }
  }
  return width
}

# Return the lines of the children of node n and of their descendants, after prefix.
#
# The children of the root are not on a branch. column is where the docs start.
function layout_tree_children(n, prefix, column,
                              i, child, last, head, tail, text) { #locals
  text = ""
  for (i = 1; i <= LAYOUT_TREE_CHILD_COUNT[n]; i++) {
    child = LAYOUT_TREE_CHILD[n, i]
    last = i == LAYOUT_TREE_CHILD_COUNT[n]
    head = tail = prefix
    if (n != 0) {
      head = prefix (last ? LAYOUT_TREE_LAST_BRANCH : LAYOUT_TREE_BRANCH)
      tail = prefix (last ? LAYOUT_TREE_BLANK : LAYOUT_TREE_PIPE)
    }
    text = text layout_tree_node(child, head, tail, column)
    text = text layout_tree_children(child, tail, column)
  }
  return text
}

# Return the lines of node n: its first line after head, the next ones after tail.
#
# A leaf is the name of its anchor, then its doc from column on.
function layout_tree_node(n, head, tail, column,
                          k, label, lines, count, i, text) { #locals
  k = LAYOUT_TREE_ANCHOR[n]
  if (!k) {
    count = split(LAYOUT_TREE_TEXT[n], lines, "\n")
    text = ""
    for (i = 1; i <= count; i++) {
      text = text (i == 1 ? head : tail) lines[i] "\n"
    }
    return text
  }

  label = DISPLAY[k, "label"]
  # colored before the lines are put after the branches, as in layout_default_doc
  count = split(layout_doc(DISPLAY[k, "doc"]), lines, "\n")
  text = head fmt_color(fmt_escape(label), layout_anchor_color(DISPLAY[k, "tag"])) \
         spaces(column - text_length(head) - text_length(label)) lines[1] "\n"
  for (i = 2; i <= count; i++) {
    text = text tail spaces(column - text_length(tail)) lines[i] "\n"
  }
  return strip_trailing_blanks(text)
}
