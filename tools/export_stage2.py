"""Export one numeric Bot Lab driver from a completed, verified Stage 2 study."""

import argparse
import hashlib
import io
import json
import tempfile
from pathlib import Path

MODES = {"clone": "speed", "ppo-speed": "speed", "ppo-line": "line", "direct": "direct"}
FEATURES = (
    "speed lateral heading yaw_rate offset half_width grade air fall protection progress best "
    "gate_distance jump_distance grip accel top_speed caution clock limit turn_10 limit_10 "
    "turn_30 limit_30 turn_60 limit_60 curvature slope slope_10 slope_30 slope_60 lane "
    "steering corner_open"
)
ACTIONS = {"speed": ("speed",), "line": ("speed", "line"), "direct": ("steer", "throttle", "handbrake")}


def pack(metadata: dict, payload: bytes) -> bytes:
    header = json.dumps(metadata, separators=(",", ":"), allow_nan=False).encode("ascii")
    body = header + b"\n" + payload
    if len(header) > 2048 or len(body) + 36 > 32768:
        raise ValueError("Policy exceeds SDB1 limits")
    return b"SDB1" + hashlib.sha256(body).digest() + body


def actor(cfg, mode: str, data: bytes) -> tuple[bytes, list[float]]:
    import numpy as np
    from driftbots.stage2.learning import predictor

    outputs = len(ACTIONS[mode])
    shapes = {
        "0.weight": (64, 34), "0.bias": (64,),
        "2.weight": (64, 64), "2.bias": (64,),
        "4.weight": (outputs, 64), "4.bias": (outputs,),
    }
    payload = bytearray()
    with np.load(io.BytesIO(data), allow_pickle=False) as state:
        if sorted(state.files) != sorted(shapes):
            raise ValueError("Unexpected actor tensors")
        for key, shape in shapes.items():
            value = state[key]
            if (value.shape != shape or value.dtype != np.float32
                    or not np.isfinite(value).all() or np.any(np.abs(value) > 128)):
                raise ValueError(f"Invalid actor tensor: {key}")
            payload.extend(value.astype("<f4", copy=False).tobytes())
    predict = predictor(cfg, mode, io.BytesIO(data))
    probe = predict(np.arange(34, dtype=np.float32) / 17.0 - 1.0)
    if probe.shape != (outputs,) or not np.isfinite(probe).all():
        raise ValueError("Invalid actor probe")
    return bytes(payload), probe.tolist()


def convert(study, inspect: str | None = None) -> bytes:
    from driftbots.env import (
        ACTION_NAMES,
        DECISION_TICKS,
        SOLO_OBSERVATIONS,
        SOLO_SCHEMA,
    )
    from driftbots.experiment import PROFILES
    from driftbots.stage2.study import decide

    cfg = study.cfg
    if (cfg.game_revision != "cfa4703b98996246e85bc15616f3db9444558109"
            or cfg.handling != "rear-lock-1" or cfg.hidden != 64 or SOLO_SCHEMA != "circuit-v2"
            or SOLO_OBSERVATIONS != tuple(FEATURES.split()) or DECISION_TICKS != 6
            or ACTION_NAMES != ACTIONS):
        raise ValueError("Unsupported Stage 2 game, observation or actor schema")

    lock = study.verified_report("frozen")
    frozen = study.completed["frozen"]
    decision = study.verified_report("decision")
    winner = decision["selection"]
    first = cfg.seeds[0]
    if (winner not in ("stock", "rules", "candidate") or winner != decide(lock, decision["evidence"])
            or decision["registration"] != study.identity or decision["frozen"] != frozen
            or json.loads(study.folder("opened.json").read_text()) != frozen
            or decision["eligible"] is not lock["eligible"] or type(lock["eligible"]) is not bool
            or decision["drivers"] != {k: lock[k]["name"] for k in ("stock", "rules", "candidate")}
            or any(type(r["representative_seed"]) is not int or r["representative_seed"] != first
                   for r in (lock, decision))):
        raise ValueError("Blocked or inconsistent final decision")

    def report(unit):
        if unit not in lock["inputs"] or lock["inputs"][unit] != study.completed[unit]:
            raise ValueError(f"Missing frozen input: {unit}")
        return json.loads(study.folder(unit).joinpath("report.json").read_text())

    profile = lock["stock"]["profile"]
    stock = {"name": f"stock-{profile}", "profile": profile, "mode": "speed", "action": [0.0]}
    if profile not in PROFILES or lock["stock"] != stock:
        raise ValueError("Invalid stock profile")

    def learned(name):
        if name not in MODES or name not in lock["selection"]:
            raise ValueError("Unknown learned driver")
        if name == "direct":
            gate = report("EXP-006")
            if not (lock["direct_admitted"] is True and lock["direct_launches_passed"] is True
                    and gate["admitted"] is True and gate["launches_passed"] is True
                    and report("direct-launches")["passed"] is True):
                raise ValueError("Direct driver did not pass launch checks")
        driver = {"name": name, "profile": profile, "mode": MODES[name], "action": []}
        unit = f"train-{name}-{first}"
        training = report(unit)
        validation = report(f"validation-{name}-{first}")
        if any(r["driver"] != driver or type(r["seed"]) is not int or r["seed"] != first
               for r in (training, validation)):
            raise ValueError("Training or validation identity mismatch")
        path = f"{unit}/actor.npz"
        data = study.folder(path).read_bytes()
        checksum = hashlib.sha256(data).hexdigest()
        if validation["checkpoint_sha256"] != checksum or validation["checkpoint_bytes"] != len(data):
            raise ValueError("Validation used a different actor")
        return dict(driver, seed=first, weights=path, sha256=checksum), data

    selected = lock[winner]
    name = selected["name"]
    data = None
    if winner == "candidate":
        expected, data = learned(name)
        if (not lock["eligible"] or lock["selection"][name]["qualified"] is not True
                or type(decision["traffic_driver"]["seed"]) is not int
                or selected != {k: expected[k] for k in stock}):
            raise ValueError("Ineligible or mismatched candidate")
    else:
        expected = selected
        action, mode = selected["action"], selected["mode"]
        if (selected.keys() != stock.keys() or selected["profile"] != profile or mode not in ("speed", "line")
                or not isinstance(action, list) or len(action) != len(ACTIONS[mode])
                or not all(type(x) is float and -1 <= x <= 1 for x in action)
                or action[0] not in cfg.speed_grid):
            raise ValueError("Invalid rule action")
        if selected == stock:
            name = "stock"
        elif name != "teacher" or mode != "speed":
            grid = cfg.speed_grid if mode == "speed" else cfg.line_grid
            if not action[-1] or action[-1] not in grid or name != f"rule-{mode}-{grid.index(action[-1])}":
                raise ValueError("Invalid rule name")
            name = "fixed"
        validation = report(f"validation-{selected['name']}")
        if validation["driver"] != selected or validation["seed"] is not None:
            raise ValueError("Rule does not match validation")
    if decision["traffic_driver"] != expected:
        raise ValueError("Final driver does not match the frozen selection")
    if inspect is not None:
        name = inspect
        selected, data = learned(name)
    mode = selected["mode"]
    payload, probe = actor(cfg, mode, data) if data is not None else (b"", [])
    return pack({
        "game": cfg.game_revision, "handling": cfg.handling, "schema": SOLO_SCHEMA, "ticks": DECISION_TICKS,
        "features": FEATURES, "mode": mode, "profile": profile, "kind": name, "action": selected["action"],
        "seed": first if data is not None else -1, "diagnostic": inspect is not None, "probe": probe,
    }, payload)


def export(run: Path, game: Path, inspect: str | None = None) -> Path:
    from driftbots.stage2.archive import open_study

    with open_study(run, game) as study:
        blob = convert(study, inspect)
        path = study.root / (f"diagnostic-{inspect}.sdbot" if inspect else "selected.sdbot")
        with tempfile.TemporaryDirectory(dir=study.root) as work:
            temp = Path(work) / path.name
            temp.touch(mode=0o600)
            temp.write_bytes(blob)
            temp.replace(path)
        return path


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", type=Path, required=True)
    parser.add_argument("--game", type=Path, required=True)
    parser.add_argument("--inspect", choices=MODES, help="Export a diagnostic actor instead of the selection")
    args = parser.parse_args()
    try:
        path = export(args.run, args.game, args.inspect)
        print(f"Exported {path.name} in the private run directory.")
    except (OSError, ValueError, TypeError, KeyError, RuntimeError, ImportError) as exc:
        parser.error(str(exc))
