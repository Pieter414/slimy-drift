"""Regenerate the five original UI glyphs with Python and fontTools.

Godot Web cannot rely on the system fonts used by native builds. The
result is checked in so that normal builds need no font tools. Match
the ascender and descender of Nunito without modifying that font.
"""
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

GLYPHS = {"→": "right", "↑": "up", "←": "left", "↓": "down", "●": "disc"}
ARROW = [(-412, 75), (116, 75), (-80, 271), (25, 380),
         (417, 0), (25, -380), (-80, -271), (116, -75), (-412, -75)]


def glyph(name):
    pen = TTGlyphPen(None)
    if name == "disc":
        pen.moveTo((500, 660))
        for corner, end in [((810, 660), (810, 350)), ((810, 40), (500, 40)),
                            ((190, 40), (190, 350)), ((190, 660), (500, 660))]:
            pen.qCurveTo(corner, end)
        pen.closePath()
    elif name != ".notdef":
        points = ARROW
        for _ in range(list(GLYPHS.values()).index(name)):
            points = [(-y, x) for x, y in points]
        vertices = [(x + 500, y + 350) for x, y in points]
        for i, (x, y) in enumerate(vertices):
            def offset(other):
                return (round(x + (other[0] - x) * .12), round(y + (other[1] - y) * .12))

            (pen.lineTo if i else pen.moveTo)(offset(vertices[i - 1]))
            pen.qCurveTo((x, y), offset(vertices[(i + 1) % len(vertices)]))
        pen.closePath()
    return pen.glyph()


def build():
    font = FontBuilder(1000, isTTF=True)
    order = [".notdef", *GLYPHS.values()]
    font.setupGlyphOrder(order)
    font.setupCharacterMap({ord(char): name for char, name in GLYPHS.items()})
    outlines = {name: glyph(name) for name in order}
    font.setupGlyf(outlines)
    font.setupHorizontalMetrics({name: (1000, getattr(shape, "xMin", 0))
                                 for name, shape in outlines.items()})
    font.setupHorizontalHeader(ascent=1011, descent=-353)
    font.setupNameTable({"familyName": "Slimmy Signs", "styleName": "Regular",
                         "fullName": "Slimmy Signs", "psName": "SlimmySigns-Regular"})
    font.setupOS2(sTypoAscender=1011, sTypoDescender=-353, usWinAscent=1011, usWinDescent=353)
    font.setupPost()
    font.font.recalcTimestamp = False
    font.font["head"].created = font.font["head"].modified = 3800000000
    font.save(Path(__file__).resolve().parents[1] / "client/ui/fonts/SlimmySigns.ttf")


if __name__ == "__main__":
    build()
