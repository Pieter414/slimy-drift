import hashlib
import importlib.util
import json
import os
import subprocess
import tempfile
import unittest
from contextlib import nullcontext
from pathlib import Path
from unittest.mock import patch

from tools import export_stage2


class PackTests(unittest.TestCase):
    def test_framing(self):
        body = b'{"ticks":6}\n\x00\n\xff'
        self.assertEqual(export_stage2.pack({"ticks": 6}, body[-3:]),
                         b"SDB1" + hashlib.sha256(body).digest() + body)

    def test_pack_limits(self):
        for metadata, payload in [({"a": float("nan")}, b""), ({"a": "x" * 2048}, b""), ({}, bytes(32730))]:
            with self.assertRaises(ValueError):
                export_stage2.pack(metadata, payload)


@unittest.skipUnless(
    Path("configs/stage2.toml").is_file() and importlib.util.find_spec("driftbots")
    and importlib.util.find_spec("torch"), "run from driftbots with the cpu or train extra",
)
class StudyTests(unittest.TestCase):
    def study(self, winner="candidate", name="ppo-line", *, tensor=None, direct=True, mismatch=None, teacher=False):
        import numpy as np
        from driftbots.stage2.archive import Study, digest, write
        from driftbots.stage2.protocol import Protocol

        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        study = object.__new__(Study)
        study.root = Path(temp.name)
        study.cfg = Protocol.load(Path("configs/stage2.toml"))
        study.identity = "synthetic-registration"
        study.completed = {}
        seed = study.cfg.seeds[0]
        stock = {"name": "stock-pro", "profile": "pro", "mode": "speed", "action": [0.0]}
        rules = dict(stock, name="rule-line-3", mode="line", action=[0.25, 0.5])
        if teacher:
            rules = dict(stock, name="teacher", action=[0.25])
        driver = dict(stock, name=name, mode=export_stage2.MODES[name], action=[])
        unit = f"train-{name}-{seed}"
        outputs = {"speed": 1, "line": 2, "direct": 3}[driver["mode"]]

        def train(folder):
            arrays = {
                "4.bias": np.arange(outputs, dtype="f"),
                "4.weight": np.eye(outputs, 64, dtype="f"),
                "2.bias": np.zeros(64, "f"), "2.weight": np.eye(64, dtype="f"),
                "0.bias": np.zeros(64, "f"), "0.weight": np.eye(64, 34, dtype="f"),
            }
            if tensor is not None:
                arrays["0.bias"] = tensor
            np.savez(folder / "actor.npz", **arrays)
            return {"driver": driver, "seed": seed + (mismatch == "training")}

        study.unit(unit, train)
        path = study.folder(unit) / "actor.npz"
        checksum = digest(path)
        study.unit(f"validation-{name}-{seed}", lambda _: {
            "driver": driver, "seed": seed, "checkpoint_bytes": path.stat().st_size,
            "checkpoint_sha256": "wrong" if mismatch == "validation" else checksum,
        })
        for rule in (stock, rules):
            study.unit("validation-" + rule["name"], lambda _, r=rule: {"driver": r, "seed": None})
        study.unit("EXP-006", lambda _: {"admitted": direct, "launches_passed": direct})
        study.unit("direct-launches", lambda _: {"passed": direct})
        lock = study.freeze({
            "stock": stock, "rules": rules, "candidate": driver, "eligible": True, "representative_seed": seed,
            "selection": {name: {"qualified": True}}, "direct_admitted": direct, "direct_launches_passed": direct,
        })
        frozen = study.completed["frozen"]
        write(study.folder("opened.json"), frozen)
        evidence = {
            "stock": {"candidate": {"clean": winner != "blocked"}},
            "rules_vs_stock": {"verdict": "faster" if winner == "rules" else "slower"},
            **{key: {"verdict": "faster" if winner == "candidate" else "slower"}
               for key in ("candidate_vs_rules", "candidate_vs_stock",
                           "representative_vs_rules", "representative_vs_stock")},
        }
        traffic = lock.get(winner)
        if winner == "candidate":
            traffic = dict(driver, seed=seed, weights=f"{unit}/actor.npz", sha256=checksum)
            if mismatch in traffic:
                traffic[mismatch] = "wrong"
        study.unit("decision", lambda _: {
            "selection": winner, "traffic_driver": traffic, "eligible": True, "representative_seed": seed,
            "evidence": {"test": evidence, "unseen": evidence}, "registration": study.identity,
            "drivers": {k: lock[k]["name"] for k in ("stock", "rules", "candidate")},
            "frozen": "wrong" if mismatch == "frozen" else frozen, "inputs": {},
        })
        study.completed.clear()
        return study

    def read(self, study, inspect=None):
        with patch("driftbots.stage2.archive.open_study", return_value=nullcontext(study)):
            path = export_stage2.export(study.root, None, inspect)
        self.assertEqual(path.parent, study.root)
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        blob = path.read_bytes()
        self.assertEqual(blob[:36], b"SDB1" + hashlib.sha256(blob[36:]).digest())
        header, payload = blob[36:].split(b"\n", 1)
        meta = json.loads(header)
        fields = "game handling schema ticks features mode profile kind action seed diagnostic probe"
        self.assertEqual(set(meta), set(fields.split()))
        return meta, payload

    def test_selected_and_diagnostic(self):
        import numpy as np

        meta, payload = self.read(self.study("rules", teacher=True))
        self.assertEqual((meta["kind"], meta["action"], payload), ("teacher", [0.25], b""))
        for winner, kind, action in [("stock", "stock", [0.0]), ("rules", "fixed", [0.25, 0.5])]:
            study = self.study(winner)
            meta, payload = self.read(study)
            self.assertEqual((meta["kind"], meta["action"], meta["seed"], meta["probe"], payload),
                             (kind, action, -1, [], b""))
            self.assertFalse(meta["diagnostic"])
            meta, payload = self.read(study, "ppo-line")
            self.assertTrue(meta["diagnostic"])
            self.assertEqual(meta["seed"], 414)
            self.assertEqual(len(list(study.root.glob("*.sdbot"))), 2)
        for name, count in (("ppo-line", 2), ("clone", 1), ("ppo-speed", 1), ("direct", 3)):
            meta, payload = self.read(self.study(name=name))
            self.assertEqual(meta["kind"], name)
            self.assertFalse(meta["diagnostic"])
            weights = np.frombuffer(payload, "<f4")
            self.assertEqual(weights.size, 64 * 35 + 64 * 65 + count * 65)
            np.testing.assert_array_equal(weights[:64 * 34], np.eye(64, 34).ravel())
            inputs = np.arange(count) / 17.0 - 1.0
            expected = np.tanh(np.tanh(np.tanh(inputs)) + np.arange(count))
            np.testing.assert_allclose(meta["probe"], expected, atol=1e-6)

    @unittest.skipUnless(os.environ.get("GODOT_BIN"), "set GODOT_BIN for the engine test")
    def test_engine_imports_exported_drivers(self):
        paths = []
        for study in [self.study("stock"), self.study("rules"), self.study("rules", teacher=True),
                      *(self.study(name=name) for name in export_stage2.MODES)]:
            self.read(study)
            paths.append(study.root / "selected.sdbot")
        self.read(study, "direct")
        paths.append(study.root / "diagnostic-direct.sdbot")
        game = Path(__file__).resolve().parents[1]
        run = subprocess.run(
            [os.environ["GODOT_BIN"], "--headless", "--path", game,
             "--script", "res://tests/stage2_policy.gd", "--", *paths],
            check=False, capture_output=True, text=True, timeout=45,
        )
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertNotIn("ERROR:", run.stdout + run.stderr)
        self.assertIn("8 external packs", run.stdout)

    def test_refuse_unverified_or_blocked(self):
        for key in ("training", "validation", "name", "weights", "sha256", "seed", "frozen"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.read(self.study(mismatch=key))
        with self.assertRaises(ValueError):
            self.read(self.study("blocked"), "ppo-line")
        with self.assertRaises(ValueError):
            self.read(self.study("stock", name="direct", direct=False), "direct")
        study = self.study()
        next(study.root.glob("train-*/actor.npz")).write_bytes(b"changed")
        with self.assertRaises(ValueError):
            self.read(study)
        self.assertFalse(list(study.root.glob("*.sdbot")))

    def test_reject_bad_tensors(self):
        import numpy as np

        for tensor in (np.zeros(63, "f"), np.zeros(64, "d"), np.full(64, np.inf, "f"), np.full(64, 129, "f")):
            with self.assertRaises(ValueError):
                self.read(self.study(tensor=tensor))
