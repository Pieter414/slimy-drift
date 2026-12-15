"""Rebuild server/data/tracks.json and reverse.json from the circuit plans.

Run from the project root, then run tools/bake_tracks.gd before export.
All dimensions are metres. Start at (0, 0, 0) facing -Z, or +Z in reverse.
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
    Plan(
        "neon", "Midnight Bayshore", 4.55,
        [
            (0, -143, 18), (54, -143, 14), (53, -198, 12), (185, -179, 13),
            (179, -131, 12), (104, -138, 15), (91, -100, 12), (205, -101, 17),
            (268, -164, 14), (300, -122, 15), (236, -63, 12), (298, -41, 14),
            (278, 13, 14), (306, 72, 15), (250, 130, 16), (168, 130, 12),
            (175, 84, 13), (234, 90, 13), (248, 37, 15), (194, 18, 14),
            (204, -49, 12), (44, -52, 15), (28, -8, 12), (137, 33, 16),
            (106, 95, 12), (53, 61, 14), (42, 133, 12), (0, 119, 12),
        ],
        [
            (0, 0), (113, 0), (298, 48), (411, 23), (535, 0), (618, 0),
            (784, 43), (904, 17), (1106, 72), (1307, 15), (1457, 51), (1540, 51),
            (1735, 0), (1855, 26), (1962, 0),
        ],
        [(58, 7), (560, 6), (1486, 7), (1986, 7)],
    ),
    Plan(
        "sakura", "Sakura Ridge", 4.45,
        [
            (0, -86, 16), (-55, -66, 13), (-46, -106, 12), (71, -147, 12),
            (81, -106, 12), (22, -89, 12), (39, -45, 12), (120, -82, 17),
            (114, -179, 13), (160, -184, 12), (160, -52, 15), (60, -18, 12),
            (59, 13, 12), (183, -10, 12), (207, -117, 15), (274, -102, 17),
            (256, -35, 12), (287, 11, 13), (238, 91, 15), (173, 34, 12),
            (143, 60, 12), (221, 133, 13), (180, 168, 16), (128, 113, 14),
            (76, 165, 16), (96, 61, 12), (55, 48, 12), (38, 142, 12),
            (0, 145, 12),
        ],
        [
            (0, 0), (19, 0), (173, 37), (259, 37), (391, 6), (654, 79),
            (739, 79), (906, 36), (994, 36), (1139, 69), (1321, 23), (1432, 47),
            (1604, 2), (1776, 45), (1977, 0),
        ],
        [(203, 7), (681, 7), (934, 6), (2051, 7)],
    ),
    Plan(
        "paris", "Seine Sprint", 4.4,
        [
            (0, -114, 14), (29, -169, 12), (194, -170, 14), (201, -100, 12),
            (142, -111, 13), (154, -63, 14), (223, -77, 12), (260, -29, 14),
            (184, -36, 13), (204, 30, 14), (150, 14, 12), (118, 57, 16),
            (174, 79, 12), (208, 62, 14), (245, 118, 16), (192, 149, 12),
            (149, 113, 13), (3, 115, 15), (-52, 149, 15), (-97, 99, 12),
            (-64, 37, 13), (-140, 16, 12), (-130, -122, 12), (-69, -64, 12),
            (-35, -107, 13), (-27, 59, 12), (0, 76, 12),
        ],
        [
            (0, 0), (109, 0), (263, 36), (413, 0), (659, 66), (806, 30),
            (915, 51), (1080, 10), (1178, 10), (1328, 42), (1485, 4), (1574, 4),
            (1636, 16), (1738, 0),
        ],
        [(53, 7), (1116, 7), (1517, 6), (1764, 7)],
    ),
    Plan(
        "fuji", "Fuji Frost", 4.25,
        [
            (0, -116, 15), (-81, -77, 12), (-99, -159, 12), (-146, -150, 12),
            (-114, -18, 14), (-50, -37, 14), (-33, 55, 12), (-80, 43, 12),
            (-119, 102, 15), (-157, 65, 18), (-141, 13, 15), (-166, -89, 12),
            (-211, -58, 14), (-174, 30, 14), (-221, 115, 14), (-258, 84, 12),
            (-247, -34, 15), (-278, -144, 16), (-326, -99, 12), (-286, -5, 12),
            (-347, 20, 12), (-299, 127, 14), (-254, 168, 15), (-198, 141, 13),
            (-147, 181, 14), (-77, 136, 14), (-48, 183, 12), (0, 159, 16),
        ],
        [
            (0, 0), (96, 0), (333, 63), (421, 63), (574, 25), (761, 73),
            (939, 29), (1180, 97), (1269, 97), (1493, 37), (1602, 59), (1827, 3),
            (1966, 37), (2110, 0),
        ],
        [(42, 6), (364, 7), (1212, 7), (2147, 7)],
    ),
    Plan(
        "bali", "Bali Breakers", 4.35,
        [
            (0, -133, 14), (-37, -108, 12), (-54, -150, 12), (58, -184, 14),
            (57, -128, 12), (123, -134, 15), (147, -176, 12), (216, -147, 14),
            (179, -93, 12), (254, -72, 16), (248, -17, 12), (157, -63, 12),
            (113, -33, 14), (211, 29, 13), (240, 99, 14), (180, 132, 13),
            (171, 84, 12), (138, 42, 12), (82, 102, 12), (150, 163, 13),
            (54, 169, 14), (42, 91, 12), (90, -54, 12), (58, -76, 12),
            (25, 31, 12), (22, 115, 12), (-52, 131, 14), (-48, 41, 13),
            (0, 68, 12),
        ],
        [
            (0, 0), (109, 0), (278, 39), (423, 4), (670, 72), (853, 24),
            (950, 24), (1136, 64), (1275, 32), (1366, 51), (1498, 19), (1579, 19),
            (1630, 28), (1684, 19), (1770, 19), (1857, 35), (2010, 0),
        ],
        [(53, 7), (887, 6), (1523, 7), (1709, 6)],
    ),
    Plan(
        "monaco", "Monaco Rush", 4.3,
        [
            (0, -146, 20), (50, -139, 14), (91, -194, 18), (156, -161, 15),
            (140, -106, 16), (71, -94, 15), (59, -24, 13), (100, -28, 14),
            (108, -73, 12), (191, -82, 17), (222, -182, 15), (281, -157, 14),
            (246, -34, 16), (162, -35, 12), (157, 3, 14), (302, 31, 20),
            (282, 111, 14), (229, 99, 15), (146, 131, 17), (206, 185, 16),
            (74, 189, 17), (101, 52, 16), (54, 33, 13), (40, 124, 16),
            (-62, 106, 13), (-63, 45, 15), (0, 64, 13),
        ],
        [
            (0, 0), (112, 0), (317, 53), (438, 26), (602, 67), (846, 0),
            (933, 0), (988, 9), (1095, 33), (1179, 33), (1302, 5), (1453, 36),
            (1590, 2), (1675, 2), (1788, 29), (1875, 10), (1948, 20), (2040, 0),
        ],
        [(57, 7), (875, 7), (1122, 7), (1616, 6)],
    ),
    Plan(
        "amalfi", "Amalfi Dive", 4.15,
        [
            (0, -115, 12), (-63, -139, 13), (-32, -163, 12), (63, -105, 13),
            (81, -153, 12), (133, -173, 15), (169, -120, 12), (118, -141, 14),
            (99, -82, 17), (227, -82, 13), (237, -151, 12), (280, -138, 13),
            (254, -13, 15), (183, -40, 12), (111, -20, 14), (185, 6, 12),
            (251, 56, 13), (201, 114, 12), (132, 47, 12), (66, 29, 12),
            (67, -46, 12), (23, -56, 12), (38, 68, 12), (153, 118, 13),
            (145, 168, 12), (85, 126, 12), (41, 154, 12), (-28, 123, 12),
            (-56, 45, 12), (0, 59, 13),
        ],
        [
            (0, 0), (106, 0), (330, 62), (549, 4), (634, 4), (796, 44),
            (969, 1), (1150, 43), (1233, 27), (1482, 95), (1566, 95), (1606, 90),
            (1692, 90), (1856, 51), (2060, 0),
        ],
        [(51, 7), (580, 6), (1511, 7), (1628, 7)],
    ),
    Plan(
        "aurora", "Aurora Fjord", 4.25,
        [
            (0, -147, 16), (81, -204, 16), (88, -155, 12), (33, -118, 14),
            (39, -66, 13), (133, -126, 16), (127, -203, 13), (182, -195, 14),
            (212, -89, 20), (167, -36, 12), (125, -64, 12), (75, -25, 16),
            (145, 2, 15), (207, -16, 16), (224, 70, 12), (157, 46, 13),
            (111, 134, 16), (71, 114, 12), (117, 35, 12), (33, 5, 15),
            (48, 147, 14), (-56, 180, 15), (-103, 110, 16), (-65, 57, 14),
            (-71, -16, 12), (-130, 62, 17), (-172, 15, 13), (-96, -57, 13),
            (-171, -136, 12), (-124, -168, 15), (-36, -93, 13), (-34, 106, 12),
            (0, 116, 12),
        ],
        [
            (0, 0), (120, 0), (397, 75), (479, 75), (691, 18), (809, 36),
            (950, 4), (1124, 42), (1239, 42), (1463, 101), (1557, 101),
            (1804, 47), (1920, 61), (2105, 14), (2221, 14), (2414, 48),
            (2494, 48), (2674, 0),
        ],
        [(65, 7), (430, 5), (1491, 7), (2144, 5), (2447, 7)],
    ),
    Plan(
        "caldera", "Caldera Run", 4.1,
        [
            (0, -150, 17), (59, -124, 17), (87, -190, 12), (164, -137, 13),
            (201, -185, 14), (252, -159, 13), (218, -86, 13), (289, -115, 12),
            (300, -52, 14), (227, -28, 15), (270, 38, 12), (214, 87, 14),
            (201, -48, 14), (155, -92, 13), (98, -64, 14), (75, -94, 12),
            (38, -59, 13), (54, 69, 13), (157, 43, 13), (159, 105, 14),
            (63, 105, 14), (84, 166, 12), (203, 139, 13), (180, 193, 12),
            (34, 205, 16), (3, 144, 13), (-61, 185, 14), (-94, 115, 17),
            (-63, 68, 12), (-98, -42, 14), (-34, -79, 14), (-30, 102, 12), (0, 100, 12),
        ],
        [
            (0, 0), (118, 0), (335, 55), (501, 20), (656, 60), (848, 10),
            (934, 10), (1097, 35), (1254, 21), (1455, 64), (1578, 55),
            (1745, 96), (1847, 96), (1960, 117), (2146, 65), (2224, 65),
            (2340, 40), (2412, 40), (2569, 0),
        ],
        [(56, 7), (880, 6), (1781, 7), (2172, 7), (2360, 6)],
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


@dataclass(frozen=True)
class Challenge:
    width: float
    gaps: int
    relief: float
    climb: float
    turns: int
    tight: int

    @classmethod
    def measure(cls, plan: Plan) -> Challenge:
        # Measure the planned hills only. A raised lip shouldn't make a
        # flat course count as hilly, or a wide arc count as many turns.
        heights = [y for _, y in plan.hills]
        climb = sum(max(0, b - a) for a, b in zip(heights, heights[1:]))
        tight = sum(abs(run.angle) > math.pi / 2 for run in sections(plan))
        return cls(2 * plan.half_width, len(plan.ramps), max(heights) - min(heights),
                   climb, len(plan.corners), tight)

    def harder_than(self, other: Challenge) -> bool:
        return (self.width < other.width and self.gaps > other.gaps
                and self.relief > other.relief and self.climb > other.climb
                and self.turns > other.turns and self.tight > other.tight)


def validate_difficulty(plans: list[Plan]) -> None:
    reference = ("tide", "mesa", "grove")
    stats = {plan.id: Challenge.measure(plan) for plan in plans}
    if len(stats) != len(plans) or not all(key in stats for key in reference):
        raise ValueError("Expected unique circuit IDs and all three original circuits")
    print("Circuit  Width  Gaps  Relief  Climb  Turns  Turns >90 deg")
    for key, score in stats.items():
        print(f"{key:7}  {score.width:4.1f}m  {score.gaps:4}  {score.relief:5.0f}m"
              f"  {score.climb:4.0f}m  {score.turns:5}  {score.tight:10}")
        if key not in reference:
            for previous in reference:
                if not score.harder_than(stats[previous]):
                    raise ValueError(f"{key} must exceed {previous} on every difficulty measure")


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


def coordinate(value: float) -> float:
    # At the start line, tiny differences between math libraries can round
    # to either sign of zero. Write one representation on every host.
    rounded = round(value, 3)
    return abs(rounded) if rounded == 0 else rounded


def reverse_lip(xz: list[complex], heights: list[float], gap: int,
                suggested: int, spacing: float) -> int:
    # Swap the approach and landing. A gap needs room to accelerate from
    # a recovered checkpoint and the last grid row needs 29 m of pavement.
    # In reverse an old landing often starts right after a hairpin. Put
    # the lip farther down that straight to give heavy cars time to launch.
    n = len(xz)
    choices = []
    for lip in range(suggested + 12, suggested - 13, -1):
        start = lip - 6
        end = lip + math.ceil(45 / spacing)
        if end >= n or start < 0 or lip + gap > n - 12:
            continue
        if abs(lip - round(lip / (n // 8)) * (n // 8)) * spacing < 38:
            continue
        if abs(xz[end] - xz[start]) < (end - start) * spacing - .12:
            continue
        if all(y == heights[start] for y in heights[start:lip + math.ceil(30 / spacing)]):
            choices.append(lip)
    if not choices:
        raise ValueError(f"Reverse jump needs a new approach near {suggested}")
    # The fastest tested launch covers just under 21 samples. On the
    # final straight, land before the line. Elsewhere keep a few extra
    # segments to catch a slide before turning into the next bend.
    if n - 21 in choices:
        return n - 21
    return choices[min(len(choices) - 1, gap // 2)]


def build(plan: Plan, reverse: bool = False) -> dict:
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
    gaps = [gap for _, gap in plan.ramps]
    if reverse:
        # Reverse the bare road first. Reversing raised lips directly would
        # require the car to scale a five-metre wall after each gap.
        horizontal[1:] = reversed(horizontal[1:])
        heights[1:] = reversed(heights[1:])
        gaps.reverse()
        if plan.id == "bali":
            # The second approach is hemmed in by two tight turns. The
            # span must fit a standing start from the previous ring.
            gaps[1] = 6
        ramps = [
            reverse_lip(horizontal, heights, gap, count - lip - 10, spacing)
            for lip, gap in zip(reversed(ramps), gaps)
        ]
    ramp_starts = [lip - 6 for lip in ramps]
    landings = [lip + gap for lip, gap in zip(ramps, gaps)]
    for start, lip, landing in zip(ramp_starts, ramps, landings):
        if min(abs(lip - i * count // 8) * spacing for i in range(9)) < 38:
            raise ValueError(f"Ramp too close to a gate in {plan.id}")
        end = lip + math.ceil(45 / spacing)
        flat_end = lip + math.ceil(30 / spacing) if reverse else end
        if any(y != heights[start] for y in heights[start:flat_end]):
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
        [coordinate(p.real), coordinate(y), coordinate(p.imag)]
        for p, y in zip(horizontal, heights)
    ]
    for i, p in enumerate(horizontal):
        if i - 1 not in ramps and abs(heights[i] - heights[i - 1]) > spacing * .34:
            raise ValueError(f"Grade exceeds 34% near {i} in {plan.id}")
        for j in range(i + 10, min(count, i + count - 9)):
            if abs(p - horizontal[j]) < 2 * (plan.half_width + 2.6) + 3:
                raise ValueError(f"Insufficient road clearance at {i}, {j} in {plan.id}")
    print(f"{plan.name}: {count} points, {length:.0f} m, {spacing:.2f} m apart, ramps {ramps}")
    return dict(id=plan.id, name=plan.name, half_width=plan.half_width,
                ramp_starts=ramp_starts, ramps=ramps, landings=landings, points=points)


def write_catalog(output: Path, reverse: bool) -> None:
    tracks = [build(plan, reverse) for plan in PLANS]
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


def main() -> None:
    validate_difficulty(PLANS)
    data = Path(__file__).resolve().parents[1] / "server/data"
    write_catalog(data / "tracks.json", False)
    write_catalog(data / "reverse.json", True)


if __name__ == "__main__":
    main()
