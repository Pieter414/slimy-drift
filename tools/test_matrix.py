"""Ensure the fast path on GitHub exercises the same scripts as a local check."""
import contextlib
from pathlib import Path
import unittest
from unittest.mock import patch

from tools import project


class MatrixTest(unittest.TestCase):
    def test_server_instrumentation_stays_separate(self):
        # Combining race detection with atomic coverage counters made the
        # physics simulations exceed the nine-minute process timeout on CI.
        for race in (True, False):
            with self.subTest(race=race), patch.object(project, "run") as run:
                run.return_value.stdout = ""
                project.check_server(race)
                tests = [call.args for call in run.call_args_list if "test" in call.args]
                self.assertEqual(len(tests), 2 if race else 1)
                self.assertEqual("-race" in tests[0], race)
                self.assertEqual("-cover" in tests[0], not race)
                if race:
                    # Exactly the two pure simulation sweeps omitted from
                    # instrumentation must still run in this same job.
                    sweeps = "^Test(CircuitsAreDrivable|JumpsAfterCheckpointReset)$"
                    self.assertEqual(tests[0][tests[0].index("-skip") + 1], sweeps)
                    self.assertEqual(tests[1][tests[1].index("-run") + 1], sweeps)
                    self.assertNotIn("-race", tests[1])
                    self.assertNotIn("-cover", tests[1])
                else:
                    self.assertNotIn("-skip", tests[0])
                    self.assertNotIn("-run", tests[0])

    def test_every_godot_test_has_one_owner(self):
        # The parity fixture runs under the Go test harness.
        expected = {path.stem for path in (project.ROOT / "tests").glob("*.gd")} - {"drive_parity"}
        self.assertCountEqual((*project.OFFLINE, *project.ONLINE), expected)

    def test_matrix_and_local_coverage(self):
        def invoked(group):
            with (patch.object(project, "godot") as godot,
                  patch.object(project, "room_server", return_value=contextlib.nullcontext()) as rooms,
                  patch.object(project, "check_server") as server,
                  contextlib.redirect_stdout(None)):
                project.check(True, group)
            scripts, shards = [], []
            for invocation in godot.call_args_list:
                args = invocation.args
                if args[0] == "--script":
                    scripts.append(Path(args[1]).stem)
                    if "--" in args:
                        self.assertEqual(args[2:3], ("--",))
                        shards.append(tuple(map(int, args[3:])))
                        self.assertEqual(invocation.kwargs["timeout"], 1800 if group == "all" else 810)
                else:
                    self.assertEqual(args, ("--quit-after", "5"))
                    scripts.append("boot")
            if server.called:
                server.assert_called_once_with(True)
                scripts.append("server")
            self.assertEqual(rooms.called, bool(set(scripts).intersection(project.ONLINE)))
            if group == "all":
                self.assertEqual(rooms.call_count, len(project.ROOMS))
            return scripts, shards

        local, whole = invoked("all")
        self.assertCountEqual(whole, [(i, project.SOLO_SHARDS) for i in range(project.SOLO_SHARDS)])
        split, shards = [], []
        for row in project.matrix():
            calls, subset = invoked(row["suite"])
            self.assertTrue(calls)
            self.assertEqual(row["needs_go"], bool(set(calls).intersection((*project.ONLINE, "server"))))
            split.extend(calls)
            shards.extend(subset)
        count = project.SOLO_SHARDS
        self.assertCountEqual(shards, [(number, count) for number in range(count)])
        self.assertCountEqual(split, local)
