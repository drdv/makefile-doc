# The lexical layer of the parser (misc/docs/parser-model.tex): example lines, with what the
# model predicts for each.
#
# test/test_make_spec.py checks line_kind, anchor_kind, anchor_name and comment against GNU Make
# 4.4.1, patched to print how it reads each line (see test/containers/make.Containerfile).
# GNU Make has no special rules: for a special rule, it reads a rule whose targets are the
# special targets, so only line_kind (as rule) and comment are checked.
#
# Format: blocks of `key: value` lines, separated by blank lines; a line that starts with #
# is a comment. A value in brackets keeps its spaces (the first [ and the last ] of the line
# delimit it, so brackets inside are part of the value); a tab is written as it is (the note
# of an example that contains one says so). Keys:
#   id           a short name for the example
#   line         the logical line
#   line_kind    the kind of the line: assignment, rule, special rule, neutral, other
#   anchor_kind  the kind of the anchor (what the line documents): target or variable
#   anchor_name  the name of the anchor, as written in the line, e.g., $(subst :,_,a), unexpanded
#   comment      the comment, from its # to the end of the line (absent: no comment)
#   make         rejects: GNU Make stops with an error on the line (absent: it reads it)
#                differs: GNU Make reads the line differently, a limit of the model
#                (see the section Limitations below); test/test_make_spec.py checks that it differs
#   note         why the example matters
# anchor_kind and anchor_name are present only for assignment and rule.

id:          hash-in-reference
line:        [V := $(shell echo x#y) # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        a # inside a reference is not a comment

id:          dollar-dollar
line:        [V := $$(echo #x)]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [#x)]
note:        $$ is a literal $, so $$( does not start a reference

id:          escaped-hash
line:        [V := a\#b # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        \# is an escaped #

id:          escaped-backslash-before-hash
line:        [V := a\\# c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        \\ is an escaped backslash: the # after it starts a comment

id:          colon-in-value
line:        [V := a:b]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
note:        the operator comes before the colon

id:          conditional-with-equals
line:        [ifeq ($(A),a=b)]
line_kind:   neutral
note:        more than one word before the =: not an assignment (a conditional)

id:          colon-in-reference-target
line:        [$(subst :,_,a): dep]
line_kind:   rule
anchor_kind: target
anchor_name: [$(subst :,_,a)]
note:        a colon inside a reference does not separate the targets

id:          escaped-colon-target
line:        [foo\:bar: dep]
line_kind:   rule
anchor_kind: target
anchor_name: [foo\:bar]
note:        \: is an escaped colon

id:          target-specific-prerequisite-form
line:        [t: dep=1]
line_kind:   assignment
anchor_kind: target
anchor_name: [t]
note:        an operator after the separating colon: a target-specific assignment

id:          semicolon-in-target-specific
line:        [t: V = a;b # c]
line_kind:   assignment
anchor_kind: target
anchor_name: [t]
note:        after the ;, the rest is the value: # does not start a comment

id:          comment-before-semicolon
line:        [t: V = a # c;b]
line_kind:   assignment
anchor_kind: target
anchor_name: [t]
comment:     [# c;b]
note:        the # comes before the ;

id:          semicolon-in-assignment
line:        [V := a;b # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        in an assignment without a separating colon, ; is not special

id:          inline-recipe
line:        [t: dep ; x # c]
line_kind:   rule
anchor_kind: target
anchor_name: [t]
note:        after the ;, the rest is the recipe: # does not start a comment

id:          escaped-semicolon
line:        [t: dep \; x # c]
line_kind:   rule
anchor_kind: target
anchor_name: [t]
comment:     [# c]
note:        an escaped ; does not hide the comment that follows

# ---------------------------------------------------------------------------------------
# Masking: what hides a #
# ---------------------------------------------------------------------------------------

id:          hash-in-brace-reference
line:        [V := ${shell echo x#y} # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        ${...} is a reference too

id:          hash-in-nested-reference
line:        [V := $(a $(b #)) # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        a reference ends at its matching bracket, past the nested one

id:          hash-in-braces-inside-parentheses
line:        [V = $(a {#}) # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        braces do not nest inside $(...), which still hides the #

id:          dollar-dollar-then-reference
line:        [V = $$$(x #) # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        $$ then $(...): the first # is inside the reference

id:          three-backslashes-before-hash
line:        [V := a\\\# c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
note:        \\ then \#: the # is escaped, so there is no comment

id:          four-backslashes-before-hash
line:        [V := a\\\\# c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        two \\ pairs: the # starts a comment

id:          hash-in-reference-in-prerequisites
line:        [t: $(shell echo '#') ## doc]
line_kind:   rule
anchor_kind: target
anchor_name: [t]
comment:     [## doc]
note:        the # inside the reference is hidden, the ## after it starts a comment

# ---------------------------------------------------------------------------------------
# Masking: what hides a colon or an =
# ---------------------------------------------------------------------------------------

id:          colon-in-brace-reference-target
line:        [${subst :,_,a}: dep]
line_kind:   rule
anchor_kind: target
anchor_name: [${subst :,_,a}]
note:        a colon inside ${...} does not separate the targets

id:          equals-in-reference-target
line:        [$(subst a,b,x=y): dep]
line_kind:   rule
anchor_kind: target
anchor_name: [$(subst a,b,x=y)]
note:        an = inside a reference is not an operator

id:          reference-with-equals-in-prerequisites
line:        [x: $(a:b=c)]
line_kind:   rule
anchor_kind: target
anchor_name: [x]
note:        the = of a substitution reference is not an operator: a rule

id:          escaped-equals-is-not-an-escape
line:        [t: x\=y]
line_kind:   assignment
anchor_kind: target
anchor_name: [t]
note:        \= is not an escape: the = is an operator (a target-specific assignment)

id:          escaped-space-in-target
line:        [t\ x: dep]
line_kind:   rule
anchor_kind: target
anchor_name: [t\ x]
note:        the name is cut from the line, as written

# ---------------------------------------------------------------------------------------
# Masking: what hides a semicolon
# ---------------------------------------------------------------------------------------

id:          semicolon-in-reference
line:        [t: $(x ;) dep ; r # c]
line_kind:   rule
anchor_kind: target
anchor_name: [t]
note:        the ; inside the reference is hidden; the second ; starts the recipe

id:          two-backslashes-before-semicolon
line:        [t: dep \\; r # c]
line_kind:   rule
anchor_kind: target
anchor_name: [t]
note:        \\ is a pair: the ; starts the recipe, so # does not start a comment

id:          three-backslashes-before-semicolon
line:        [t: dep \\\; r # c]
line_kind:   rule
anchor_kind: target
anchor_name: [t]
comment:     [# c]
note:        \\ then \;: the ; is escaped, so the # starts a comment

# ---------------------------------------------------------------------------------------
# Operators and qualifiers
# ---------------------------------------------------------------------------------------

id:          operator-equals
line:        [V = 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          operator-question
line:        [V ?= 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          operator-plus
line:        [V += 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          operator-bang
line:        [V != echo 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          operator-double-colon
line:        [V ::= 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
note:        ::= is an operator, not a double-colon rule

id:          operator-without-spaces
line:        [V::=1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          operator-triple-colon
line:        [V :::= a:b # c]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [# c]
note:        :::= is an operator (GNU Make 4.4), not a double-colon rule

id:          operator-triple-colon-without-spaces
line:        [V:::=1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          target-specific-triple-colon
line:        [t: V :::= 1]
line_kind:   assignment
anchor_kind: target
anchor_name: [t]
note:        the first colon separates the target, :::= is the operator

id:          four-colons
line:        [V ::::= 1]
line_kind:   assignment
anchor_kind: target
anchor_name: [V]
make:        rejects
note:        no operator has four colons: GNU Make reads the rule V:: with the assignment := 1

id:          qualifiers
line:        [export override V := 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
note:        the qualifiers are not part of the name

id:          qualifier-private
line:        [private V := 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          qualifier-unexport
line:        [unexport V := 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
note:        unexport is a qualifier too; without an operator, `unexport V` is the directive

id:          export-define
line:        [export define V]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
note:        define after export: a define, not the export directive

id:          define-inline-doc
line:        [define V ## doc]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [## doc]
note:        the comment of a define line is an inline doc, as for an assignment

id:          define-operator-inline-doc
line:        [define V :=  ## doc]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]
comment:     [## doc]
note:        the blanks before the comment are not part of the name or of the value

id:          export-override-define
line:        [export override define V :=]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V]

id:          keyword-as-variable
line:        [include := x]
line_kind:   assignment
anchor_kind: variable
anchor_name: [include]
note:        a single word before the operator, even a keyword

id:          conditional-keyword-as-variable
line:        [ifeq := 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [ifeq]

id:          export-without-assignment
line:        [export V]
line_kind:   other
note:        a directive (no operator)

id:          two-words-before-operator
line:        [a b = 1]
line_kind:   other
make:        rejects
note:        not an assignment (GNU Make rejects the line: missing separator)

id:          two-words-before-operator-then-colon
line:        [a b = c: d]
line_kind:   rule
anchor_kind: target
anchor_name: [a b = c]
note:        not an assignment, so the colon separates the targets (a, b, = and c)

# ---------------------------------------------------------------------------------------
# Rules
# ---------------------------------------------------------------------------------------

id:          rule-without-prerequisites
line:        [t:]
line_kind:   rule
anchor_kind: target
anchor_name: [t]

id:          double-colon-rule
line:        [t:: dep]
line_kind:   rule
anchor_kind: target
anchor_name: [t]
note:        the name does not include the second colon

id:          grouped-targets
line:        [g1 g2 &: dep ; true]
line_kind:   rule
anchor_kind: target
anchor_name: [g1 g2]
note:        the name does not include the &

id:          grouped-targets-blank-before-colon
line:        [a b & : c]
line_kind:   rule
anchor_kind: target
anchor_name: [a b &]
note:        not grouped: & must touch the colon, so & is a third target

id:          order-only-prerequisites
line:        [t: | oo]
line_kind:   rule
anchor_kind: target
anchor_name: [t]

id:          static-pattern-rule
line:        [a.o: %.o: %.c]
line_kind:   rule
anchor_kind: target
anchor_name: [a.o]
note:        the first separating colon ends the targets

id:          special-target
line:        [.SUFFIXES: .c]
line_kind:   special rule
note:        special targets are not documented

id:          special-target-wait
line:        [.WAIT:]
line_kind:   special rule
note:        special since GNU Make 4.4 (it orders prerequisites): the line documents nothing

id:          special-targets
line:        [.PHONY .SILENT: t]
line_kind:   special rule
note:        all the targets are special: the line documents nothing

id:          rule-without-targets
line:        [: dep]
line_kind:   special rule
note:        GNU Make ignores the rule and its recipe lines: a rule that documents nothing

id:          grouped-rule-without-targets
line:        [&: dep]
line_kind:   special rule
note:        GNU Make ignores the rule and its recipe lines: a rule that documents nothing

id:          special-and-ordinary-target
line:        [.PHONY t: dep]
line_kind:   rule
anchor_kind: target
anchor_name: [.PHONY t]
note:        an ordinary target among them: the rule is documented

id:          endef-colon
line:        [endef: ]
line_kind:   rule
anchor_kind: target
anchor_name: [endef]
note:        the first word is endef:, not a keyword: a rule with the target endef

id:          endef-blank-colon
line:        [endef : ]
line_kind:   rule
anchor_kind: target
anchor_name: [endef]
note:        outside a define, endef is not a keyword for GNU Make: a rule with the target endef

id:          endif-colon
line:        [endif: ]
line_kind:   rule
anchor_kind: target
anchor_name: [endif]
note:        the first word is endif:, not a keyword: a rule with the target endif

id:          endif-blank-colon
line:        [endif : ]
line_kind:   neutral
make:        rejects
note:        endif is a keyword: a conditional, which GNU Make rejects outside a conditional

id:          endif-comment
line:        [endif# c]
line_kind:   neutral
make:        rejects
note:        comments go before keywords: endif, which GNU Make rejects outside a conditional

id:          else-comment
line:        [else# c]
line_kind:   neutral
make:        rejects
note:        comments go before keywords: else, which GNU Make rejects outside a conditional

id:          ifeq-without-blank
line:        [ifeq(a,b)]
line_kind:   other
make:        rejects
note:        not a keyword: ifeq must be followed by whitespace

# ---------------------------------------------------------------------------------------
# Limitations: lines that GNU Make reads differently (real Makefiles simply don't contain them).
# ---------------------------------------------------------------------------------------

id:          limit-define-name
line:        [define t: V := 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [t:]
make:        differs
note:        GNU Make: without a single word before an operator, the name is the whole text

id:          limit-escaped-colon-in-variable-name
line:        [x\:= 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [x\:]
make:        differs
note:        GNU Make: \: is not an escape in a variable definition, so the variable is x\

id:          limit-escaped-colon-before-operator
line:        [x\: = a : b]
line_kind:   assignment
anchor_kind: variable
anchor_name: [x\:]
make:        differs
note:        GNU Make: the : of \: ends the variable name, so a rule with the target x\: = a

id:          limit-escaped-hash-in-target-specific
line:        [t: a\#b = 1]
line_kind:   assignment
anchor_kind: target
anchor_name: [t]
make:        differs
note:        GNU Make: the # of \# ends the variable name, so a rule with prerequisites a#b, = and 1

id:          limit-escaped-semicolon-in-target
line:        [\;t: dep]
line_kind:   rule
anchor_kind: target
anchor_name: [\;t]
make:        differs
note:        GNU Make: \; is not an escape in a target name, and the line is not a rule

id:          limit-escaped-semicolon-in-target-rejected
line:        [a\;b: dep]
line_kind:   rule
anchor_kind: target
anchor_name: [a\;b]
make:        rejects
note:        GNU Make: \; is not an escape in a target name (missing separator)

id:          limit-escaped-hash-in-variable-name
line:        [V\#x = 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V\#x]
make:        rejects
note:        GNU Make: \# is not an escape in a variable definition (missing separator)

id:          limit-escaped-hash-in-variable-name-export
line:        [export V\#x := 1]
line_kind:   assignment
anchor_kind: variable
anchor_name: [V\#x]
make:        differs
note:        GNU Make: \# is not an escape in a variable definition, so this is the export directive

id:          limit-target-specific-two-words
line:        [t: a b = c]
line_kind:   assignment
anchor_kind: target
anchor_name: [t]
make:        differs
note:        GNU Make: two words before the operator, so a rule with the prerequisites a, b, = and c

id:          limit-unclosed-reference
line:        [x $(a lib(a.o) : b]
line_kind:   other
make:        differs
note:        GNU Make: the reference ends at the first ), so a rule with the target x

id:          limit-dollar-escape
line:        [t $\# : b]
line_kind:   other
make:        differs
note:        GNU Make: \# is read before $, so $# is a reference, and a rule with the target t $#
