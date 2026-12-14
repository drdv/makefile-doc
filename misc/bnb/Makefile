# Branch and bound on a 0/1 knapsack, run by GNU Make and shown by makefile-doc.
#
# Each node of the search tree is a file in nodes/, named by its decisions (nodes/n-1-0: item 1
# taken, item 2 left), and a target whose prerequisite is its parent. So GNU Make walks the
# tree: a node is evaluated after its ancestors, and only once.
#
# After each command, the evaluated nodes are written as docs to trace.mk, and makefile-doc
# reads this Makefile and trace.mk in its DISPLAY format, which bnb.j2 renders.

MAKEFILE_DOC ?= ../../makefile-doc.awk
RENDER ?= uv run --quiet ../render/render.py -t bnb.j2

.DEFAULT_GOAL := show

##@ Problem

## Capacity of the knapsack: $(CAPACITY)
CAPACITY := 10
## Weights of the items: $(WEIGHTS)
WEIGHTS := 5 4 6 3
## Values of the items: $(VALUES)
VALUES := 1 4 3 5

ITEMS := $(wordlist 1,$(words $(WEIGHTS)),1 2 3 4 5 6 7 8 9)
N := $(words $(ITEMS))

#### Arithmetic
# GNU Make has no arithmetic: a number n is handled as a list of n words.

XS := $(foreach _,1 2 3 4 5 6 7 8 9 10,x x x x x x x x x x)
unary = $(wordlist 1,$1,$(XS))
sum = $(words $(foreach n,$1,$(call unary,$n)))
# $1 - $2, for $2 <= $1
minus = $(words $(wordlist $(call sum,$2 1),$1,$(XS)))
# non-empty if $1 <= $2
le = $(word $(call sum,$1 1),x $(call unary,$2))

# foldl(f,initial,list,env): f is an anonymous function of the accumulator ($2), the element
# ($3) and env ($4). $(call or,...) expands f a second time, in the scope of apply (the
# double-expansion trick).
apply = $(call or,$1)
foldl = $(if $3,$\
          $(call foldl,$\
            $1,$\
            $(call apply,$1,$2,$(firstword $3),$4),$\
            $(wordlist 2,$(words $3),$3),$\
            $4),$\
          $2)

#### Nodes
# A node is n followed by its decisions, e.g., n-1-0.

decisions = $(wordlist 2,$(words $(subst -, ,$1)),$(subst -, ,$1))
depth = $(words $(call decisions,$1))
parent = $(patsubst %-$(lastword $(subst -, ,$1)),%,$1)
children = $(if $(call le,$(call sum,$(call depth,$1) 1),$(N)),$1-1 $1-0)
# the nodes of the subtree of $1, depth first (an item taken before left)
tree = $1 $(foreach c,$(call children,$1),$(call tree,$c))
TREE := $(call tree,n)

taken = $(strip $(foreach i,$(wordlist 1,$(call depth,$1),$(ITEMS)),$\
          $(if $(filter 1,$(word $i,$(call decisions,$1))),$i)))
undecided = $(wordlist $(call sum,$(call depth,$1) 1),$(N),$(ITEMS))
node-weight = $(call sum,$(foreach i,$(call taken,$1),$(word $i,$(WEIGHTS))))
node-value = $(call sum,$(foreach i,$(call taken,$1),$(word $i,$(VALUES))))

# The bound adds to the value of the node the value of each undecided item that fits alone in
# the remaining capacity ($4).
fits = $$(if $$(call le,$$(word $$3,$$(WEIGHTS)),$$4),$\
          $$(call sum,$$2 $$(word $$3,$$(VALUES))),$\
          $$2)
bound = $(call foldl,$\
          $(fits),$\
          $(call node-value,$1),$\
          $(call undecided,$1),$\
          $(call minus,$(CAPACITY),$(call node-weight,$1)))

#### Search
# The file of a node holds its status, value, weight and bound, e.g., `branch 4 4 12`:
#   infeasible  over the capacity
#   leaf        all the items decided
#   pruned      its bound does not beat the best value
#   branch      its children are evaluated next
#   skipped     below an infeasible or pruned node
# nodes/best holds the best value and its node.

status = $(word 1,$(file <nodes/$1))
BEST = $(file <nodes/best)
BEST_VALUE = $(or $(word 1,$(BEST)),0)
BEST_NODE = $(word 2,$(BEST))

node-line = $(if $(call le,$(call node-weight,$1),$(CAPACITY)),$\
              $(call classify,$1,$(call node-value,$1),$(call node-weight,$1),$(call bound,$1)),$\
              infeasible $(call node-value,$1) $(call node-weight,$1) -)
# pruned: the bound is not above the best value, or the node is the best of its subtree
classify = $(if $(call children,$1),$\
             $(if $(or $(call le,$4,$(BEST_VALUE)),$(call le,$4,$2)),pruned,branch),$\
             leaf) $2 $3 $4

# write the file of node $1 (and nodes/best, and the files of a skipped subtree)
evaluate = $(call record,$1,$(call node-line,$1))
# non-empty if the node line $1 is feasible and beats the best value
better = $(and $(filter-out infeasible,$(word 1,$1)),$(if $(call le,$(word 2,$1),$(BEST_VALUE)),,1))
record = $(if $(call better,$2),$(file >nodes/best,$(word 2,$2) $1))$\
         $(file >nodes/$1,$2)$\
         $(if $(filter infeasible pruned,$(word 1,$2)),$\
           $(foreach d,$(filter-out $1,$(call tree,$1)),$(file >nodes/$d,skipped)))

# the order of the evaluations matters (the best value changes)
.NOTPARALLEL:
.SECONDEXPANSION:
nodes/n: | nodes
	@$(call evaluate,n)
nodes/n-%: $$(call parent,$$@)
	@$(call evaluate,$(@F))
nodes:
	@mkdir -p $@

NEXT := $(firstword $(filter-out $(wildcard nodes/*),$(addprefix nodes/,$(TREE))))

#### Display
# The evaluated nodes become docs in trace.mk: one target per node, depth first.

HASH := \#
node-tag = $(HASH)$(HASH)$\
           $(if $(filter $1,$(BEST_NODE)),!,$(if $(filter infeasible pruned,$(call status,$1)),%))
field = $(word $2,$(file <nodes/$1))
node-doc = $(call status,$1): value $(call field,$1,2), weight $(call field,$1,3), $\
           bound $(call field,$1,4)
trace-node = $(if $(filter-out skipped,$(call status,$1)),$\
               $(file >>trace.mk,$(call node-tag,$1) $(call node-doc,$1))$\
               $(file >>trace.mk,$1:))
best-doc = $(if $(BEST_NODE),value $(BEST_VALUE) with the items $(call taken,$(BEST_NODE)),none yet)
trace-best = $(file >>trace.mk,$(HASH)$(HASH)@ Best solution)$\
             $(file >>trace.mk,$(HASH)$(HASH) $(best-doc))$\
             $(file >>trace.mk,BEST := $(BEST_VALUE))

SUBST := $$(CAPACITY):$(CAPACITY);$$(WEIGHTS):$(WEIGHTS);$$(VALUES):$(VALUES)

define show
@$(file >trace.mk)$(trace-best)$(file >>trace.mk,$(HASH)$(HASH)@ Search tree)$\
  $(foreach n,$(TREE),$(if $(wildcard nodes/$n),$(call trace-node,$n)))
@awk -v OUTPUT_FORMAT=display_records -v SUBST='$(SUBST)' -f $(MAKEFILE_DOC) Makefile trace.mk | $(RENDER)
endef

##@ Commands

## Show the problem and the search tree
show:
	$(show)

## Evaluate the next node (depth first)
step: $(NEXT)
	$(show)

## Evaluate all the nodes
solve: $(addprefix nodes/,$(TREE))
	$(show)

## Remove the search state (nodes/ and trace.mk)
clean:
	@rm -rf nodes trace.mk

.PHONY: show step solve reset
