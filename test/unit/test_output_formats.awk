# Check the section Output formats of the script: colors, palette, escapes, and the
# functions fmt_* that the layouts call.

# text with the escapes of output_format (see setup_colors)
function escaped(output_format, text) {
  setup_colors(output_format, "")
  return fmt_escape(text)
}

function test_fmt_escape() {
  check("fmt_escape (HTML): <, > and &", escaped("HTML", "AWK=<variant> & co"),
        "AWK=&lt;variant&gt; &amp; co")
  check("fmt_escape (HTML): & is escaped only once", escaped("HTML", "&lt;"), "&amp;lt;")
  check("fmt_escape (LATEX): braces", escaped("LATEX", "this is {a test} string"),
        "this is \\{a test\\} string")
  check("fmt_escape (LATEX): backslash", escaped("LATEX", "a \\n b"),
        "a \\textbackslash{}n b")
  check("fmt_escape (LATEX): backslash next to braces", escaped("LATEX", "\\{x}"),
        "\\textbackslash{}\\{x\\}")
  check("fmt_escape (ANSI): unchanged", escaped("ANSI", "<a> & {b} \\"), "<a> & {b} \\")
  check("fmt_escape (HTML): the HTML escapes only", escaped("HTML", "<a> & {b} \\"),
        "&lt;a&gt; &amp; {b} \\")
  check("fmt_escape (LATEX): the LaTeX escapes only", escaped("LATEX", "<a> & {b} \\"),
        "<a> & \\{b\\} \\textbackslash{}")
  setup_colors("", "")
}

function test_fmt_color() {
  FMT_RESTORE_AFTER_RESET = 0
  COLOR_RESET_CODE = "</>"
  check("fmt_color: each line on its own, not the empty ones", fmt_color("a\n\nb", "<c>"),
        "<c>a</>\n\n<c>b</>")
  check("fmt_color: no color code, no change", fmt_color("a\nb", ""), "a\nb")
  check("fmt_color: a reset inside is kept as is", fmt_color("x<y>z</>w", "<c>"),
        "<c>x<y>z</>w</>")
  FMT_RESTORE_AFTER_RESET = 1
  COLOR_RESET_CODE = "\033[0m"
  check("fmt_color: with FMT_RESTORE_AFTER_RESET, the color is restored after a reset inside",
        fmt_color("x\033[33mz\033[0mw", "\033[32m"),
        "\033[32mx\033[33mz\033[0m\033[32mw\033[0m")
  FMT_RESTORE_AFTER_RESET = 0
  COLOR_RESET_CODE = ""
}

function test_fmt_document() {
  init_globals()
  OUTPUT_HEADER = "<h>\n"
  OUTPUT_FOOTER = "</h>\n"
  check("fmt_document: the body between the header and the footer", fmt_document("a\n"),
        "<h>\na\n</h>\n")
  COLOR_RESET_CODE = "}"
  FMT_LINE_COLOR = "\\textcolor{fg}{"
  check("fmt_document: FMT_LINE_COLOR on each line", fmt_document("a\n"),
        "<h>\n\\textcolor{fg}{a}\n</h>\n")
  init_globals()
}

# initialize the colors as BEGIN does (with the default color options)
function setup_colors(output_format, palette) {
  OUTPUT_FORMAT = output_format
  PALETTE = palette
  COLOR_DEFAULT = COLOR_ATTENTION = COLOR_DEPRECATED = ""
  COLOR_SECTION = COLOR_BACKTICKS = ""
  COLOR = 1
  opt_colors()
  fmt_init()
}

function test_opt_default_color() {
  if ("NO_COLOR" in ENVIRON) {
    delete ENVIRON["NO_COLOR"] # the tests run without it in their environment
  }
  check("opt_default_color: colors without NO_COLOR", opt_default_color(), 1)
  ENVIRON["NO_COLOR"] = ""
  check("opt_default_color: colors with an empty NO_COLOR", opt_default_color(), 1)
  ENVIRON["NO_COLOR"] = "1"
  check("opt_default_color: no colors with NO_COLOR=1", opt_default_color(), 0)
  delete ENVIRON["NO_COLOR"]
}

function test_opt_ansi_param(message) { #locals
  init_globals()
  setup_colors("ANSI", "")
  check("opt_ansi_param: color", opt_ansi_param("COLOR_X", 34), 34)
  check("opt_ansi_param: attribute", opt_ansi_param("COLOR_X", 9), 9)
  check("opt_ansi_param: bright background", opt_ansi_param("COLOR_X", 107), 107)
  check("opt_ansi_param: 0 (no color)", opt_ansi_param("COLOR_X", 0), 0)
  check("opt_ansi_param: valid parameters are not errors", OPTION_ERRORS, 0)

  message = "makefile-doc: error: COLOR_X should be one of 0, 1, 3, 4, 9, 30-37, 40-47, 90-97, 100-107\n"
  check("opt_ansi_param: unsupported attribute", opt_ansi_param("COLOR_X", 2), 0)
  check("opt_ansi_param: unsupported attribute is an error", stderr_text(), message)
  check("opt_ansi_param: out of range", opt_ansi_param("COLOR_X", 108), 0)
  check("opt_ansi_param: not a number", opt_ansi_param("COLOR_X", "abc"), 0)
  check("opt_ansi_param: compound parameter", opt_ansi_param("COLOR_X", "1;34"), 0)
  check("opt_ansi_param: FG is not a color parameter",
        opt_ansi_param("COLOR_X", "FG"), 0)
  check("opt_ansi_param: the other errors", stderr_text(), message message message message)
  check("opt_ansi_param: every error is counted", OPTION_ERRORS, 5)
}

function test_fmt_color_codes() {
  setup_colors("ANSI", "")
  check("fmt_ansi_code: color", fmt_ansi_code(34), "\033[34m")
  check("fmt_ansi_code: no color", fmt_ansi_code(0), "")
  check("fmt_init_ansi: reset", COLOR_RESET_CODE, "\033[0m")

  setup_colors("HTML", "")
  check("fmt_html_code: color", fmt_html_code(34, "DEFAULT"),
        "<span class=\"makefile-doc-default\">")
  check("fmt_html_code: no color", fmt_html_code(0, "DEFAULT"), "")
  check("fmt_init_html: reset", COLOR_RESET_CODE, "</span>")

  setup_colors("LATEX", "")
  check("fmt_latex_code: color", fmt_latex_code(34, "DEFAULT"),
        "\\textcolor{makefile-doc-default}{")
  check("fmt_latex_code: background", fmt_latex_code(44, "BACKTICKS"),
        "\\bgcolor{makefile-doc-backticks}{")
  check("fmt_latex_code: attribute", fmt_latex_code(1, "BACKTICKS"), "\\textbf{")
  check("fmt_latex_code: no color", fmt_latex_code(0, "BACKTICKS"), "")
  check("fmt_init_latex: reset", COLOR_RESET_CODE, "}")

  setup_colors("", "")
}

function test_palette() {
  init_globals()
  setup_colors("HTML", "")
  check("palette: no FG by default", HEX_COLORS["FG"], "")
  check("palette: no BG by default", HEX_COLORS["BG"], "")
  check("palette: default (solarized) blue", HEX_COLORS[34], "268bd2")

  setup_colors("HTML", "32:d33682,,FG:000000,BG:AAAAAA")
  check("palette: color", HEX_COLORS[32], "d33682")
  check("palette: FG", HEX_COLORS["FG"], "000000")
  check("palette: BG", HEX_COLORS["BG"], "AAAAAA")
  check("palette: the background of a color is set separately",
        HEX_COLORS[42], "859900")
  check("palette: valid and empty entries are not errors", OPTION_ERRORS, 0)

  setup_colors("HTML", "3:ffffff,5:123456,34:fff")
  check("palette: invalid entries are errors",
        stderr_text(),
        "makefile-doc: error: PALETTE: '3:ffffff' should start with FG, BG or one of " \
        "30-37, 40-47, 90-97, 100-107\n" \
        "makefile-doc: error: PALETTE: '5:123456' should start with FG, BG or one of " \
        "30-37, 40-47, 90-97, 100-107\n" \
        "makefile-doc: error: PALETTE: '34:fff' should end with a color of 6 hex digits " \
        "(without #)\n")
  check("palette: attributes (0-9) cannot be changed", ANSI_TO_HTML_VALUE[3], "italic")
  check_true("palette: unsupported parameters are not added", !(5 in HEX_COLORS))
  check("palette: an invalid entry keeps the default", HEX_COLORS[34], "268bd2")

  init_globals()
  setup_colors("HTML", " 31 : 00ff00 ,\t32:aabbcc")
  check("palette: blanks around the key and the color are ignored",
        HEX_COLORS[31] " " HEX_COLORS[32], "00ff00 aabbcc")
  check("palette: blanks around the key and the color are not errors", OPTION_ERRORS, 0)

  setup_colors("HTML", "34:ff0000:extra")
  check("palette: a second colon is an error",
        stderr_text(),
        "makefile-doc: error: PALETTE: '34:ff0000:extra' should end with a color of 6 hex " \
        "digits (without #)\n")
  check("palette: an entry with a second colon keeps the default", HEX_COLORS[34], "268bd2")

  setup_colors("", "")
}

function test_fmt_html_style() {
  setup_colors("HTML", "")
  check("fmt_html_style: color",
        fmt_html_style(34, "DEFAULT"),
        "  .makefile-doc-default { color: #268bd2; }\n")
  check("fmt_html_style: attribute",
        fmt_html_style(1, "BACKTICKS"),
        "  .makefile-doc-backticks { font-weight: bold; }\n")
  check("fmt_html_style: no rule without a color",
        fmt_html_style(0, "SECTION"), "")
  check("fmt_html_box_style: without FG and BG",
        fmt_html_box_style(), "  .makefile-doc { display: inline-block; }\n")

  setup_colors("HTML", "BG:000000")
  check("fmt_html_box_style: BG",
        fmt_html_box_style(),
        "  .makefile-doc { display: inline-block; background-color: #000000; }\n")

  setup_colors("HTML", "FG:ffffff,BG:000000")
  check("fmt_html_box_style: FG and BG",
        fmt_html_box_style(),
        "  .makefile-doc { display: inline-block; color: #ffffff; background-color: #000000; }\n")

  setup_colors("", "")
}

function test_fmt_init() {
  init_globals()
  setup_colors("ANSI", "")
  check("fmt_init (ANSI): no header, colors restored after a reset",
        OUTPUT_HEADER OUTPUT_FOOTER "|" FMT_RESTORE_AFTER_RESET "|" FMT_LINE_COLOR, "|1|")
  setup_colors("HTML", "")
  check("fmt_init (HTML): the styles first, no restore",
        substr(OUTPUT_HEADER, 1, 8) "|" OUTPUT_FOOTER "|" FMT_RESTORE_AFTER_RESET,
        "<style>\n|</pre>\n</div>\n|0")
  setup_colors("LATEX", "")
  check("fmt_init (LATEX): no line color without FG", FMT_LINE_COLOR, "")
  setup_colors("LATEX", "FG:111111")
  check("fmt_init (LATEX): FG on each line", FMT_LINE_COLOR, "\\textcolor{makefile-doc-fg}{")
  setup_colors("", "")
  init_globals()
}

BEGIN {
  test_fmt_escape()
  test_fmt_color()
  test_fmt_document()
  test_opt_default_color()
  test_opt_ansi_param()
  test_fmt_color_codes()
  test_fmt_init()
  test_palette()
  test_fmt_html_style()
  done()
}
