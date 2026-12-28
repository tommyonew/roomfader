import unittest

from next import GraphError, ready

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


if __name__ == "__main__":
    unittest.main()
