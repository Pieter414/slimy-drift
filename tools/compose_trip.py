"""Bloop's postcard variations. Run with python tools/compose.py --story-only."""
from functools import partial

import numpy as np


# Title, tempo, root, melody, reply, syncopation and hand percussion.
CHAPTERS = (
    ("Two Beach Towels", 120, 60, "pan", "drop", .17, 214),
    ("Wrong Side of the Pacific", 134, 62, "koto", "neon", .03, 155),
    ("Garage Six", 116, 58, "reed", "guitar", .28, 198),
    ("Exact Change", 128, 60, "mallet", "bronze", .11, 256),
    ("Please Recalculate", 108, 57, "fiddle", "ice", .05, 171),
    ("Jurassic Traffic", 112, 60, "bone", "brass", .22, 105),
    ("No Signal in Orbit", 138, 63, "orbit", "arcade", .01, 317),
    ("Late Checkout", 120, 60, "bronze", "pan", .15, 184),
)
TITLES = {f"trip{i}": row[0] for i, row in enumerate(CHAPTERS, 1)}

# Phrases in major scale degrees. The little drop from 6 to 5 in the first
# two beats reappears in each of Bloop's increasingly unlikely destinations.
THEME = (
    ((0, 4), (3, 5), (4, 4), (6, 2), (10, 0), (12, 1), (14, 2)),
    ((0, 3), (4, 2), (7, 0), (10, 5), (14, 3)),
    ((0, 2), (3, 4), (6, 5), (8, 7), (12, 6), (14, 4)),
    ((0, 1), (4, 4), (6, 1), (10, -1), (12, 1)),
    ((0, 4), (3, 5), (4, 4), (6, 2), (10, 7), (14, 6)),
    ((0, 5), (6, 3), (8, 2), (11, 1), (14, 0)),
    ((0, -2), (3, 0), (6, 1), (8, 3), (11, 2), (14, 1)),
    ((0, 0), (6, 2), (8, 0), (14, -1)),
)
BRIDGE = (
    ((0, 5), (4, 7), (10, 6), (12, 5)),
    ((0, 4), (6, 2), (11, 0)),
    ((0, 3), (3, 5), (8, 7), (12, 8)),
    ((0, 6), (7, 5), (8, 4), (12, 1)),
)


def render(rate, drums, drum_skin, note, solo, place, finish_song):
    for number, (_, bpm, root, lead, answer, swing, skin) in enumerate(CHAPTERS, 1):
        def pitch(degree):
            octaves, index = divmod(degree, 7)
            return root + 12 * octaves + (0, 2, 4, 5, 7, 9, 11)[index]

        tick = 15 / bpm
        play = partial(place, tick, swing)
        kick, snare, hat, wash = drums(np.random.default_rng(9600 + number))
        beat, backing, tune = np.zeros((3, round(16 * 16 * tick * rate), 2))
        for bar, chord in enumerate((0, 3, 5, 4, 0, 3, 1, 0, 5, 2, 3, 4, 0, 3, 4, 0)):
            at = bar * 16
            bridge = 8 <= bar < 12
            for start in ((0, 10) if bridge else (0, 6, 8)):
                play(beat, at + start, kick, .41)
            for start in (4, 12):
                play(beat, at + start, snare, .13, -.14)
            for start in range(0, 16, 2):
                play(beat, at + start, wash if start == 14 else hat, .05 if start % 4 else .025, .31)
            if bar % 4 == 3:
                for start, offset in ((10, 60), (12, 25), (15, 0)):
                    play(beat, at + start, drum_skin(skin + offset), .115, (12 - start) * .18)
            for start, tone in ((0, 0), (6, 4), (10, 0), (14, 2)):
                low = pitch(chord + tone)
                play(backing, at + start, note(35 + (low - 35) % 12, 4 * tick, "bass"), .19)
            for start in ((2, 10) if bridge else (2, 7, 10, 14)):
                for tone, pan in ((0, -.42), (2, .12), (4, .48)):
                    key = pitch(chord + tone)
                    play(backing, at + start, note(55 + (key - 55) % 12, 2.7 * tick, "chord"), .092, pan)
            phrase = BRIDGE[bar - 8] if bridge else THEME[bar % 8]
            response = bridge or bar % 4 == 3
            for i, (start, degree) in enumerate(phrase):
                length = phrase[i + 1][0] - start if i + 1 < len(phrase) else 16 - start
                clip = solo(pitch(degree + 7), tick * min(4.8, length + .45), answer if response else lead)
                play(tune, at + start, clip, .24, .16 if response else -.12)
                if bar >= 12 and i % 2 == 0:
                    play(tune, at + start, solo(pitch(degree), tick * 3, "drop"), .16, .42)
        finish_song(f"trip{number}", tick, beat, backing, tune)
