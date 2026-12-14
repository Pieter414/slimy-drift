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
    ramps: list[tuple[float, int]]  # lip distance in meters and missing road segments


PLANS = [
    Plan(
        "tide", "Tidepool Bay", 5.5,
        [
            (0, -130, 30), (60, -166, 28), (121, -128, 35), (189, -208, 25),
            (236, -175, 20), (194, -114, 23), (329, -100, 31), (327, 53, 26),
            (371, 92, 23), (275, 149, 31), (205, 60, 32), (146, 128, 36),
            (71, 78, 28), (96, 28, 19), (181, 24, 23), (159, -34, 27),
            (44, -65, 21), (43, 76, 20), (0, 92, 17),
        ],
        [
            (0, 0), (108, 0), (253, 34), (355, 21), (478, -2),
            (620, 24), (718, 24), (869, 53), (1070, 5), (1247, 41),
            (1412, 9), (1503, 18), (1616, 0),
        ],
        [(54, 5), (663, 6)],
    ),
    Plan(
        "mesa", "Soda Mesa", 5.2,
        [
            (0, -136, 32), (-84, -155, 23), (-66, -217, 24), (-155, -240, 38),
            (-215, -168, 25), (-282, -210, 33), (-343, -130, 34), (-308, -64, 29),
            (-258, -76, 36), (-173, -151, 24), (-66, -63, 26), (-222, -8, 26),
            (-245, 53, 26), (-329, 78, 23), (-265, 165, 35), (-183, 127, 31),
            (-126, 178, 33), (0, 92, 33),
        ],
        [
            (0, 0), (32, 0), (202, 38), (352, 4), (559, 49),
            (732, 16), (811, 16), (884, 4), (980, 22), (1062, 22),
            (1210, 51), (1392, 8), (1516, 14), (1599, 14), (1675, 0),
        ],
        [(755, 5), (1008, 6), (1544, 6)],
    ),
    Plan(
        "grove", "Moonlight Pines", 5.0,
        [
            (0, -91, 25), (41, -134, 29), (57, -180, 26), (218, -213, 23),
            (227, -165, 18), (153, -158, 33), (73, -109, 20), (72, -72, 15),
            (251, -130, 23), (271, -83, 18), (232, -80, 24), (169, -37, 31),
            (127, -37, 18), (149, 12, 20), (215, -29, 36), (274, -38, 22),
            (329, 3, 35), (258, 65, 31), (320, 139, 32), (195, 177, 34),
            (152, 105, 31), (82, 166, 26), (0, 87, 33),
        ],
        [
            (0, 0), (34, 0), (183, 34), (245, 42), (329, 42),
            (478, 8), (677, 56), (765, 56), (947, 13), (1097, 43),
            (1292, 0), (1455, 40), (1594, 11), (1677, 11), (1738, 0),
        ],
        [(282, 7), (702, 6), (1620, 6)],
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
    ramps = [round(d / spacing) for d, _ in plan.ramps]
    landings = [lip + gap for lip, (_, gap) in zip(ramps, plan.ramps)]
    for lip, landing in zip(ramps, landings):
        if min(abs(lip - i * count // 8) * spacing for i in range(9)) < 38:
            raise ValueError(f"Ramp too close to a gate in {plan.id}")
        start = lip - 6
        end = lip + math.ceil(45 / spacing)
        if any(y != heights[start] for y in heights[start:end]):
            raise ValueError(f"Ramp needs a level landing in {plan.id}")
        if abs(horizontal[end] - horizontal[start]) < (end - start) * spacing - .12:
            raise ValueError(f"Ramp needs a straight approach in {plan.id}")
        # Only the approach is raised. The hidden centerline in the gap
        # continues at the landing height for progress and camera tracking.
        for i in range(start, lip + 1):
            heights[i] += (i - start) * spacing * .28
        if not (lip + 4 <= landing <= end):
            raise ValueError(f"Bad landing at {landing} on {plan.id}")

    points = [
        [round(p.real, 3), round(y, 3), round(p.imag, 3)]
        for p, y in zip(horizontal, heights)
    ]
    for i, p in enumerate(horizontal):
        if i - 1 not in ramps and abs(heights[i] - heights[i - 1]) > spacing * .34:
            raise ValueError(f"Grade exceeds 34% near {i} in {plan.id}")
        for j in range(i + 10, min(count, i + count - 9)):
            if abs(p - horizontal[j]) < 2 * (plan.half_width + 2.6) + 3:
                raise ValueError(f"Insufficient road clearance at {i}, {j} in {plan.id}")
    print(f"{plan.name}: {count} points, {length:.0f} m, {spacing:.2f} m apart, ramps {ramps}")
    return dict(id=plan.id, name=plan.name, half_width=plan.half_width, ramps=ramps, landings=landings, points=points)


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
