import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from next import GraphError, main, ready

PLAN = """
| Slice | Builds | Needs | Owns |
| --- | --- | --- | --- |
| S01 | Base | - | `Base` |
| S02 | Side | S01 | `Side` |
| S03 | Chain | S01 | `Chain/Queue` |
| S04 | End | S03 | `Chain/End`, `App` |

| Slice | Builds | Needs |
| --- | --- | --- |
| S11 | Later | S04 |
"""


def progress(**states: str) -> str:
    rows = "\n".join(f"| {name} | {state} | | | |" for name, state in states.items())
    return f"| Slice | State | Merged | Review | Notes |\n| --- | --- | --- | --- | --- |\n{rows}\n"


class ReadyTest(unittest.TestCase):
    def test_starts_with_the_slice_that_needs_nothing(self) -> None:
        self.assertEqual(ready(PLAN, progress(S01="todo", S02="todo", S03="todo", S04="todo")), ["S01"])

    def test_prints_what_is_ready_longest_chain_first(self) -> None:
        self.assertEqual(ready(PLAN, progress(S01="done", S02="todo", S03="todo", S04="todo")), ["S03", "S02"])

    def test_a_slice_under_way_is_not_offered_again(self) -> None:
        self.assertEqual(ready(PLAN, progress(S01="done", S02="doing", S03="todo", S04="todo")), ["S03"])

    def test_a_blocked_slice_stops_only_what_is_behind_it(self) -> None:
        self.assertEqual(ready(PLAN, progress(S01="done", S02="todo", S03="blocked", S04="todo")), ["S02"])

    def test_a_slice_waits_for_all_its_needs(self) -> None:
        plan = PLAN.replace("| End | S03 |", "| End | S02, S03 |")
        for s02, s03, expected in (("done", "todo", ["S03"]), ("todo", "done", ["S02"]), ("done", "done", ["S04"])):
            with self.subTest(S02=s02, S03=s03):
                self.assertEqual(ready(plan, progress(S01="done", S02=s02, S03=s03, S04="todo")), expected)

    def test_refuses_a_circle(self) -> None:
        circle = PLAN.replace("| S01 | Base | - |", "| S01 | Base | S04 |")
        with self.assertRaisesRegex(GraphError, "circle.*S01"):
            ready(circle, progress(S01="todo", S02="todo", S03="todo", S04="todo"))

    def test_refuses_an_unknown_slice(self) -> None:
        with self.assertRaisesRegex(GraphError, "S04 needs S09"):
            ready(PLAN.replace("| End | S03 |", "| End | S09 |"), progress(S01="todo", S02="todo", S03="todo", S04="todo"))

    def test_refuses_two_ready_slices_with_the_same_files(self) -> None:
        same = PLAN.replace("`Side`", "`Chain`")
        with self.assertRaisesRegex(GraphError, "S03 and S02 both own Chain"):
            ready(same, progress(S01="done", S02="todo", S03="todo", S04="todo"))

    def test_compares_every_path_of_every_pair(self) -> None:
        far_apart = PLAN.replace("| End | S03 |", "| End | S01 |").replace("`App`", "`Side`")
        with self.assertRaisesRegex(GraphError, "S02 and S04 both own Side"):
            ready(far_apart, progress(S01="done", S02="todo", S03="todo", S04="todo"))

    def test_also_checks_the_files_of_a_slice_under_way(self) -> None:
        same = PLAN.replace("`Side`", "`Chain`")
        with self.assertRaisesRegex(GraphError, "S03 and S02 both own Chain"):
            ready(same, progress(S01="done", S02="doing", S03="todo", S04="todo"))

    def test_refuses_a_slice_without_a_state(self) -> None:
        with self.assertRaisesRegex(GraphError, "S04 has no state"):
            ready(PLAN, progress(S01="done", S02="todo", S03="todo"))

    def test_refuses_a_state_that_it_does_not_know(self) -> None:
        with self.assertRaisesRegex(GraphError, "S02.*finished"):
            ready(PLAN, progress(S01="done", S02="finished", S03="todo", S04="todo"))

    def test_a_need_under_way_is_not_done(self) -> None:
        self.assertEqual(ready(PLAN, progress(S01="doing", S02="todo", S03="todo", S04="todo")), [])

    def test_a_name_that_only_begins_the_same_is_another_folder(self) -> None:
        for path in ("Chain/QueueTools", "Chain/Que"):
            with self.subTest(path):
                plan = PLAN.replace("`Side`", f"`{path}`")
                self.assertEqual(ready(plan, progress(S01="done", S02="todo", S03="todo", S04="todo")), ["S03", "S02"])

    def test_the_wider_folder_can_be_in_either_slice(self) -> None:
        plan = PLAN.replace("`Side`", "`Chain/Queue/Lists`")
        with self.assertRaisesRegex(GraphError, "S03 and S02 both own Chain/Queue$"):
            ready(plan, progress(S01="done", S02="todo", S03="todo", S04="todo"))

    def test_a_slash_at_the_end_changes_nothing(self) -> None:
        for one, other in (("Chain/", "Chain/Queue"), ("Chain/Queue/", "Chain/Queue"), ("Chain/Queue", "Chain/Queue/")):
            plan = PLAN.replace("`Side`", f"`{one}`").replace("`Chain/Queue`", f"`{other}`")
            with self.subTest(one=one, other=other), self.assertRaisesRegex(GraphError, "both own"):
                ready(plan, progress(S01="done", S02="todo", S03="todo", S04="todo"))

    def test_an_indented_row_counts(self) -> None:
        plan = PLAN.replace("| S02 | Side", "  | S02 | Side")
        self.assertEqual(ready(plan, progress(S01="done", S02="todo", S03="todo", S04="todo")), ["S03", "S02"])


class RefusedTableTest(unittest.TestCase):
    """A table that can't be read must stop the loop, not look like a graph without arrows."""

    def refuses(self, old: str, new: str, message: str, **states: str) -> None:
        self.assertIn(old, PLAN)
        full = {"S01": "todo", "S02": "todo", "S03": "todo", "S04": "todo", **states}
        with self.assertRaisesRegex(GraphError, message):
            ready(PLAN.replace(old, new), progress(**full))

    def test_a_need_that_is_not_a_slice_name(self) -> None:
        for wrong in ("s03", "SO3", "S01–S03", "the queue", "", "S01 S03"):
            with self.subTest(wrong):
                self.refuses("| End | S03 |", f"| End | {wrong} |", "S04.*Needs")

    def test_owns_without_backticks(self) -> None:
        self.refuses("`Side`", "Side", "S02.*Owns")
        self.refuses("`Side`", "", "S02.*Owns")
        self.refuses("`Side`", "`Side`, Other", "S02.*Owns")

    def test_a_slice_listed_twice(self) -> None:
        self.refuses("| S03 | Chain |", "| S02 | Chain |", "S02 is there twice")

    def test_a_row_with_too_few_cells(self) -> None:
        self.refuses("| S02 | Side | S01 | `Side` |", "| S02 | Side | S01 |", "S02.*4 cells")

    def test_a_row_with_too_many_cells(self) -> None:
        self.refuses("| S02 | Side | S01 | `Side` |", "| S02 | Side | S01 | `Side` | more |", "S02.*4 cells")

    def test_rows_that_vanish_behind_a_broken_line(self) -> None:
        self.refuses("| S02 | Side", "\n| S02 | Side", "S02 is in PROGRESS.md, but not in the graph", S01="done")
        self.refuses("| S02 | Side", "S02 | Side", "S02 is in PROGRESS.md, but not in the graph", S01="done")

    def test_a_state_listed_twice(self) -> None:
        twice = progress(S01="done", S02="doing", S03="todo", S04="todo") + "| S02 | todo | | | |\n"
        with self.assertRaisesRegex(GraphError, "S02 is there twice"):
            ready(PLAN, twice)

    def test_a_state_row_with_too_few_cells(self) -> None:
        with self.assertRaisesRegex(GraphError, "S04.*5 cells"):
            ready(PLAN, progress(S01="done", S02="todo", S03="todo") + "| S04 |\n")

    def test_a_state_that_cannot_be_right(self) -> None:
        self.refuses("Base", "Base", "S04 is done, but S03 is todo", S01="done", S04="done")
        self.refuses("Base", "Base", "S02 is doing, but S01 is todo", S02="doing")


class MainTest(unittest.TestCase):
    def run_main(self, plan: str, states: str) -> "tuple[int, str, str]":
        out, err = io.StringIO(), io.StringIO()
        with tempfile.TemporaryDirectory() as folder:
            paths = [Path(folder, "PLAN.md"), Path(folder, "PROGRESS.md")]
            for path, text in zip(paths, (plan, states)):
                path.write_text(text, encoding="utf-8")
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                code = main([str(path) for path in paths])
        return code, out.getvalue(), err.getvalue()

    def test_prints_what_is_ready(self) -> None:
        states = progress(S01="done", S02="todo", S03="todo", S04="todo")
        lines = "S03  Chain  (owns Chain/Queue)\nS02  Side  (owns Side)\n"
        self.assertEqual(self.run_main(PLAN, states), (0, lines, ""))

    def test_says_when_nothing_is_ready(self) -> None:
        states = progress(S01="doing", S02="todo", S03="todo", S04="todo")
        self.assertEqual(self.run_main(PLAN, states), (0, "No slice is ready.\n", ""))

    def test_a_wrong_graph_is_an_error(self) -> None:
        code, out, err = self.run_main(PLAN, progress(S01="done"))
        self.assertEqual((code, out), (1, ""))
        self.assertIn("S02 has no state", err)

    def test_says_how_it_is_called(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(main([]), 2)
        self.assertIn("PLAN.md PROGRESS.md", err.getvalue())

    def test_a_missing_file_is_an_error_with_a_hint(self) -> None:
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(main(["/nowhere/PLAN.md", "/nowhere/PROGRESS.md"]), 1)
        self.assertIn("not in git", err.getvalue())


if __name__ == "__main__":
    unittest.main()
