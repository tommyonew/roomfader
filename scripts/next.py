"""Prints the slices that can be built now, the one on the longest chain first.

The graph is the first table of PLAN.md with the columns Slice, Builds, Needs and Owns.
The states come from the table of PROGRESS.md.
"""

from __future__ import annotations  # the Python of macOS is 3.9

import re
import sys
from pathlib import Path
from typing import NamedTuple

STATES = {"todo", "doing", "done", "blocked"}


class GraphError(Exception):
    pass


class Slice(NamedTuple):
    builds: str
    needs: list[str]
    owns: list[str]


def rows(text: str, header: list[str]) -> list[list[str]]:
    """The rows of the first table that starts with exactly these columns."""
    found: list[list[str]] = []
    inside = False
    for line in map(str.strip, text.splitlines()):
        cells = [cell.strip() for cell in line.strip("|").split("|")]
        if not line.startswith("|"):
            if inside:
                break
        elif inside:
            found.append(cells)
        elif cells == header:
            inside = True
    return found[1:]


def read_slice(row: list[str]) -> Slice:
    """Refuses what it can't read. A need that is overlooked would start a slice too early."""
    if len(row) != 4:
        raise GraphError(f"the row of {row[0]} must have 4 cells")
    name, builds, needs, owns = row
    if needs != "-" and not re.fullmatch(r"S\d+(, S\d+)*", needs):
        raise GraphError(f"{name}: Needs must be a list like S01, S02 or -, not {needs!r}")
    if not re.fullmatch(r"`[^`]+`(, `[^`]+`)*", owns):
        raise GraphError(f"{name}: Owns must be a list of paths in backticks, not {owns!r}")
    return Slice(builds, re.findall(r"S\d+", needs), re.findall(r"`([^`]+)`", owns))


def read_graph(plan: str) -> dict[str, Slice]:
    graph: dict[str, Slice] = {}
    for row in rows(plan, ["Slice", "Builds", "Needs", "Owns"]):
        if row[0] in graph:
            raise GraphError(f"{row[0]} is there twice")
        graph[row[0]] = read_slice(row)
    if not graph:
        raise GraphError("PLAN.md has no table with the columns Slice, Builds, Needs and Owns")
    for name, node in graph.items():
        for need in node.needs:
            if need not in graph:
                raise GraphError(f"{name} needs {need}, which is not in the graph")
    return graph


def read_states(progress: str, graph: dict[str, Slice]) -> dict[str, str]:
    states: dict[str, str] = {}
    for row in rows(progress, ["Slice", "State", "Merged", "Review", "Notes"]):
        if len(row) != 5:
            raise GraphError(f"the row of {row[0]} must have 5 cells")
        if row[0] in states:
            raise GraphError(f"{row[0]} is there twice in PROGRESS.md")
        if row[0] not in graph:
            raise GraphError(f"{row[0]} is in PROGRESS.md, but not in the graph. Is a line of its table broken?")
        states[row[0]] = row[1]
    for name in graph:
        if name not in states:
            raise GraphError(f"{name} has no state in PROGRESS.md")
        if states[name] not in STATES:
            raise GraphError(f"{name} has the state {states[name]}, which is not one of {sorted(STATES)}")
    for name, node in graph.items():
        for need in node.needs:
            if states[name] in {"doing", "done"} and states[need] != "done":
                raise GraphError(f"{name} is {states[name]}, but {need} is {states[need]}")
    return states


def chain_lengths(graph: dict[str, Slice]) -> dict[str, int]:
    """For each slice, how many slices wait in a row from it to the end."""
    behind = {name: [other for other in graph if name in graph[other].needs] for name in graph}
    lengths: dict[str, int] = {}

    def length(name: str, path: tuple[str, ...]) -> int:
        if name in path:
            raise GraphError("there is a circle: " + " -> ".join([*path[path.index(name) :], name]))
        if name not in lengths:
            lengths[name] = 1 + max((length(other, (*path, name)) for other in behind[name]), default=0)
        return lengths[name]

    for name in graph:
        length(name, ())
    return lengths


def shared_path(one: Slice, other: Slice) -> str | None:
    """The wider of two paths when one of them holds the other."""
    for a in (path.rstrip("/") for path in one.owns):
        for b in (path.rstrip("/") for path in other.owns):
            if a == b or a.startswith(b + "/"):
                return b
            if b.startswith(a + "/"):
                return a
    return None


def ready(plan: str, progress: str) -> list[str]:
    graph = read_graph(plan)
    lengths = chain_lengths(graph)
    states = read_states(progress, graph)
    free = [
        name
        for name, node in graph.items()
        if states[name] == "todo" and all(states[need] == "done" for need in node.needs)
    ]
    free.sort(key=lambda name: (-lengths[name], name))
    at_once = free + [name for name in graph if states[name] == "doing"]
    for index, name in enumerate(at_once):
        for other in at_once[index + 1 :]:
            if path := shared_path(graph[name], graph[other]):
                raise GraphError(f"{name} and {other} both own {path}")
    return free


def main(paths: list[str]) -> int:
    if len(paths) != 2:
        print("usage: next.py PLAN.md PROGRESS.md", file=sys.stderr)
        return 2
    try:
        plan, progress = (Path(path).read_text(encoding="utf-8") for path in paths)
        names = ready(plan, progress)
    except FileNotFoundError as error:
        print(f"{error.filename} is missing. It is not in git, so run this in the main folder.", file=sys.stderr)
        return 1
    except GraphError as error:
        print(f"The graph is wrong: {error}", file=sys.stderr)
        return 1
    graph = read_graph(plan)
    for name in names:
        print(f"{name}  {graph[name].builds}  (owns {', '.join(graph[name].owns)})")
    if not names:
        print("No slice is ready.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
