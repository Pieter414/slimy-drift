"""Rebuild server/data/tracks.json from the corner and elevation plans below.

Run from the project root, then run tools/bake_tracks.gd before export.
All dimensions are metres, and every lap starts at (0, 0, 0) facing -Z.
"""
from __future__ import annotations

import cmath
import json
import math
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class Plan:
    id: str
    name: str
    half_width: float
    corners: list[tuple[float, float, float]]  # X, Z and tangent arc radius
    hills: list[tuple[float, float]]  # distance along the lap and elevation
    ramps: list[float]  # approximate distances to launch lips on flat straights


PLANS = [
    Plan(
        "tide", "Tidepool Bay", 5.5,
        [
            (0, -171, 40), (84, -171, 40), (84, 7, 43), (171, 7, 40),
            (171, -89, 39), (252, -89, 39), (252, 118, 61), (0, 118, 60),
        ],
        [(0, 0), (115, 0), (273, 40), (445, -3), (579, 24),
         (704, 2), (861, 28), (951, 28), (1068, 0)],
        [64, 898],
    ),
    Plan(
        "mesa", "Soda Mesa", 5.2,
        [
            (0, -219, 52), (-268, -219, 48), (-274, -128, 42),
            (-92, -41, 38), (-184, 51, 39), (-130, 144, 55), (0, 95, 55),
        ],
        [(0, 0), (38, 0), (176, 30), (309, -2), (393, -2), (566, 40),
         (672, 40), (824, 3), (945, 25), (1089, 0)],
        [341, 619],
    ),
    Plan(
        "grove", "Moonlight Pines", 5.0,
        [
            (0, -145, 50), (123, -213, 42), (238, -170, 37), (84, -63, 36),
            (84, 23, 36), (248, 3, 37), (235, 111, 49), (0, 135, 62),
        ],
        [(0, 0), (42, 0), (160, 28), (249, 28), (385, -5), (588, 48),
         (699, 48), (888, 1), (983, 1), (1048, 13), (1116, 0)],
        [197, 647, 932],
    ),
]


@dataclass(frozen=True)
class Section:
    length: float
    start: complex
    end: complex
    angle: float = 0
    center: complex = 0j

    def sample(self, t: float) -> complex:
        if not self.angle:
            return self.start + (self.end - self.start) * t
        return self.center + (self.start - self.center) * cmath.exp(1j * self.angle * t)


def sections(plan: Plan) -> list[Section]:
    # A complex number represents X + Z*i in the horizontal plane.
    runs = []
    previous = 0j
    vertices = [complex(x, z) for x, z, _ in plan.corners]
    for i, point in enumerate(vertices):
        incoming = point - vertices[i - 1]
        incoming /= abs(incoming)
        outgoing = vertices[(i + 1) % len(vertices)] - point
        outgoing /= abs(outgoing)
        radius = plan.corners[i][2]
        angle = cmath.phase(outgoing / incoming)
        tangent = math.tan(abs(angle) / 2) * radius
        a = point - incoming * tangent
        b = point + outgoing * tangent
        center = a + 1j * math.copysign(radius, angle) * incoming
        if ((a - previous) / incoming).real < 0:
            raise ValueError(f"Overlapping turns before corner {i} of {plan.id}")
        runs.append(Section(abs(a - previous), previous, a))
        runs.append(Section(abs(angle) * radius, a, b, angle, center))
        previous = b
    runs.append(Section(abs(previous), previous, 0j))
    return runs


def elevation(plan: Plan, distance: float) -> float:
    # Ease the grade into and out of a hill without a sudden pitch change.
    for (a, y), (b, target) in zip(plan.hills, plan.hills[1:]):
        if distance > b:
            continue
        span = b - a
        ease = min(28, span * .4)
        x = distance - a
        if x < ease:
            rise = x * x / (2 * ease)
        elif span - x < ease:
            rise = span - ease - (span - x) ** 2 / (2 * ease)
        else:
            rise = x - ease / 2
        return y + (target - y) * rise / (span - ease)
    return plan.hills[-1][1]


def build(plan: Plan) -> dict:
    runs = sections(plan)
    length = sum(run.length for run in runs)
    count = round(length / (8 * 2.8)) * 8  # Eight gates on exact point indices.
    spacing = length / count
    horizontal = []
    heights = []
    for i in range(count):
        distance = i * spacing
        heights.append(elevation(plan, distance))
        for run in runs:
            if distance < run.length:
                horizontal.append(run.sample(distance / run.length))
                break
            distance -= run.length

    # Round the straight-to-arc transitions while retaining uniform spacing.
    for _ in range(2):
        horizontal = [
            (horizontal[i - 1] + 2 * p + horizontal[(i + 1) % count]) / 4
            for i, p in enumerate(horizontal)
        ]
    ramps = [round(d / spacing) for d in plan.ramps]
    for lip in ramps:
        if min(abs(lip - i * count // 8) * spacing for i in range(9)) < 48:
            raise ValueError(f"Ramp too close to a gate in {plan.id}")
        start = lip - 6
        end = lip + math.ceil(50 / spacing)
        if any(y != heights[start] for y in heights[start:end]):
            raise ValueError(f"Ramp needs a level landing in {plan.id}")
        if abs(horizontal[end] - horizontal[start]) < (end - start) * spacing - .05:
            raise ValueError(f"Ramp needs a straight approach in {plan.id}")
        # A six-segment takeoff reaches the same pitch as the launch velocity.
        # Keep a continuous surface below for slow and reversing drivers.
        for i in range(start, lip + 1):
            heights[i] += (i - start) * spacing * .28
        for i in range(1, 9):
            heights[lip + i] += 6 * spacing * .28 * math.cos(i * math.pi / 16) ** 2

    points = [
        [round(p.real, 3), round(y, 3), round(p.imag, 3)]
        for p, y in zip(horizontal, heights)
    ]
    for i, p in enumerate(horizontal):
        if abs(heights[i] - heights[i - 1]) > spacing * .34:
            raise ValueError(f"Grade exceeds 34% near {i} in {plan.id}")
        for j in range(i + 10, min(count, i + count - 9)):
            if abs(p - horizontal[j]) < 2 * (plan.half_width + 2.6) + 3:
                raise ValueError(f"Insufficient road clearance at {i}, {j} in {plan.id}")
    print(f"{plan.name}: {count} points, {length:.0f} m, {spacing:.2f} m apart, ramps {ramps}")
    return dict(id=plan.id, name=plan.name, half_width=plan.half_width, ramps=ramps, points=points)


def main() -> None:
    tracks = [build(plan) for plan in PLANS]
    output = Path(__file__).resolve().parents[1] / "server/data/tracks.json"
    # One point per line keeps coordinate diffs easy to review.
    lines = ["["]
    for i, track in enumerate(tracks):
        points = track.pop("points")
        lines.append("  {")
        for key, value in track.items():
            lines.append(f'    "{key}": {json.dumps(value)},')
        lines.append('    "points": [')
        lines.append(",\n".join("      " + json.dumps(p) for p in points))
        lines.extend(["    ]", "  }," if i + 1 < len(tracks) else "  }"])
    output.write_text("\n".join(lines + ["]", ""]), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
