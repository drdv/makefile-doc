"""Depth-first branch and bound for the 0/1 knapsack problem."""

from __future__ import annotations

from collections.abc import Iterator
from dataclasses import dataclass, field
from enum import Enum


@dataclass(frozen=True)
class Item:
    weight: int
    value: int


@dataclass(frozen=True)
class Knapsack:
    capacity: int
    items: tuple[Item, ...]


class Status(Enum):
    INFEASIBLE = "infeasible"  # over the capacity
    LEAF = "leaf"  # all the items decided
    PRUNED = "pruned"  # its bound cannot beat the best value
    BRANCH = "branch"  # its children are evaluated


@dataclass(frozen=True)
class Node:
    """A node at depth k of the search tree.

    The decisions for the first k items (1: taken, 0: left).
    """

    problem: Knapsack
    decisions: tuple[int, ...] = ()

    @property
    def depth(self) -> int:
        return len(self.decisions)

    @property
    def taken(self) -> list[Item]:
        return [item for item, x in zip(self.problem.items, self.decisions) if x]

    @property
    def undecided(self) -> tuple[Item, ...]:
        return self.problem.items[self.depth :]

    @property
    def weight(self) -> int:
        return sum(item.weight for item in self.taken)

    @property
    def value(self) -> int:
        return sum(item.value for item in self.taken)

    @property
    def is_feasible(self) -> bool:
        return self.weight <= self.problem.capacity

    @property
    def is_leaf(self) -> bool:
        return not self.undecided

    @property
    def bound(self) -> int:
        """The value plus the value of each undecided item that fits alone in the remaining
        capacity: an upper bound on the value of any feasible node below."""
        remaining = self.problem.capacity - self.weight
        return self.value + sum(item.value for item in self.undecided if item.weight <= remaining)

    def children(self) -> tuple[Node, Node]:
        """The next item taken, then left."""
        taken = Node(self.problem, self.decisions + (1,))
        left = Node(self.problem, self.decisions + (0,))
        return taken, left


@dataclass(frozen=True)
class Evaluation:
    node: Node
    status: Status
    bound: int | None  # None for an infeasible node


@dataclass
class BranchAndBound:
    problem: Knapsack
    best: Node | None = None
    evaluations: list[Evaluation] = field(default_factory=list)

    @property
    def best_value(self) -> int:
        return self.best.value if self.best else 0

    def solve(self) -> Node | None:
        for _ in self.steps():
            pass
        return self.best

    def steps(self) -> Iterator[Evaluation]:
        """Evaluate the nodes depth first, one per step."""
        stack = [Node(self.problem)]
        while stack:
            node = stack.pop()
            evaluation = self.evaluate(node)
            self.evaluations.append(evaluation)
            yield evaluation
            if evaluation.status is Status.BRANCH:
                taken, left = node.children()
                stack += [left, taken]  # the taken child is evaluated first

    def evaluate(self, node: Node) -> Evaluation:
        if not node.is_feasible:
            return Evaluation(node, Status.INFEASIBLE, None)
        if node.value > self.best_value:
            self.best = node
        if node.is_leaf:
            return Evaluation(node, Status.LEAF, node.value)
        bound = node.bound
        if bound <= self.best_value or bound <= node.value:
            return Evaluation(node, Status.PRUNED, bound)
        return Evaluation(node, Status.BRANCH, bound)


def label(node: Node) -> str:
    """root, or the last decision: +3 (item 3 taken) or -3 (item 3 left)."""
    if node.depth == 0:
        return "root"
    return ("+" if node.decisions[-1] else "-") + str(node.depth)


def show(evaluation: Evaluation) -> str:
    node = evaluation.node
    bound = "-" if evaluation.bound is None else evaluation.bound
    text = f"{evaluation.status.value}: value {node.value}, weight {node.weight}, bound {bound}"
    return f"  {'  ' * node.depth + label(node):<14}{text}"


if __name__ == "__main__":
    problem = Knapsack(
        capacity=10,
        items=(Item(5, 1), Item(4, 4), Item(6, 3), Item(3, 5)),
    )
    solver = BranchAndBound(problem)
    for evaluation in solver.steps():
        print(show(evaluation))
    best = solver.best
    if best:
        items = [str(i + 1) for i, x in enumerate(best.decisions) if x]
        print(f"best: value {best.value} with the items {' '.join(items)}")
