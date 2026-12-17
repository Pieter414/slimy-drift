"""Render the original Slimmy Drift sound bank. Requires NumPy, SciPy and ffmpeg."""
import argparse
from dataclasses import dataclass
from functools import lru_cache, partial
from pathlib import Path
from subprocess import run
import wave

import numpy as np
from scipy.signal import butter, sosfilt

if __package__:
    from . import compose_routes7, compose_routes8, compose_trip
else:
    import compose_routes7, compose_routes8, compose_trip

OUT = Path(__file__).resolve().parents[1] / "client/audio"
SR = 32000
TAU = 2 * np.pi
RNG = np.random.default_rng(4186)
TITLES = {
    "tide": "Saltwater Spin", "mesa": "Cactus Kick", "grove": "Afterglow",
    "neon": "Bayside Voltage", "sakura": "Petal Rush", "paris": "Minuit sur la Seine",
    "fuji": "Snow Lanterns", "bali": "Sunlit Bronze", "monaco": "Pole Position", "amalfi": "Limone",
    "aurora": "Northern Lights", "caldera": "Lava Rush",
    "swiss": "Fondue Rally", "jakarta": "Lampu Hijau", "dragon": "Cloud Pavilion",
    "kitchen": "Whisk Taker", "port": "Heavy Freight", "junction": "Unlimited Loops",
    **compose_routes7.TITLES,
    **compose_routes8.TITLES,
    **compose_trip.TITLES,
}


def time(seconds):
    return np.arange(round(seconds * SR)) / SR


def noise(t, low, high, rng=RNG):
    filt = butter(3, [low, high], fs=SR, btype="bandpass", output="sos")
    y = sosfilt(filt, rng.normal(size=len(t)))
    return y / max(0.0001, np.std(y))


def pcm(y, level=0.91, target_rms=None):
    y = y - y.mean(axis=0)
    gain = 32767 * level / np.max(np.abs(y))
    if target_rms is not None:
        gain = min(gain, 32767 * target_rms / np.sqrt(np.mean(y * y)))
    return np.int16(y * gain).tobytes()


def sample(name, y):
    with wave.open(str(OUT / (name + ".wav")), "wb") as w:
        w.setparams((1, 2, SR, 0, "NONE", "NONE"))
        w.writeframes(pcm(y))


def drums(rng=RNG):
    t = time(0.32)
    kick = np.sin(TAU * (52 * t - 1.5 * np.exp(-110 * t))) * np.exp(-14 * t)
    kick += 0.13 * noise(t, 2200, 6400, rng) * np.exp(-185 * t)
    snare = np.sin(TAU * 182 * t) * np.exp(-22 * t) * 0.6
    snare += noise(t, 450, 8500, rng) * np.exp(-16 * t) * 0.52
    snare += np.roll(noise(t, 800, 5500, rng) * np.exp(-63 * t), int(SR * 0.022)) * 0.5
    hat = noise(t, 6900, 13500, rng)
    return kick, snare, hat * np.exp(-64 * t), hat * np.exp(-15 * t)


@lru_cache
def drum_skin(hz):
    """Stretched head with a sharp stick strike and a pair of ringing modes."""
    t = time(.78)
    p = TAU * (hz * t - .55 * np.exp(-74. * t))
    body = np.sin(p) + .52 * np.sin(1.59 * p) + .28 * np.sin(2.15 * p)
    strike = noise(t, 720, 6200, np.random.default_rng(hz)) * np.exp(-121 * t)
    return np.tanh(body * np.exp(-7.6 * t) + .33 * strike) * np.minimum(1., 550 * t)


@lru_cache
def taiko(hz):
    """Festival drum with a low resonating shell and a sharp wooden beater."""
    t = time(.95)
    rng = np.random.default_rng(370 + hz)
    head = TAU * (t * hz - .72 * np.exp(-57 * t))
    modes = np.sin(head) + .56 * np.sin(1.51 * head) + .42 * np.sin(1.97 * head)
    body = .44 * np.sin(.83 * head) + .19 * noise(t, hz, hz * 4.8, rng)
    strike = .32 * noise(t, 740, 4000, rng) + .48 * np.sin(TAU * 572 * t)
    strike += .82 * np.sin(TAU * 319 * t)
    return np.minimum(1., 620 * t) * np.tanh(
        modes * np.exp(-9 * t) + body * np.exp(-5 * t) + strike * np.exp(-64 * t))


def place(tick, swing, bus, beat, clip, gain, pan=0.):
    """Write a note to a circular stereo bus. Reverb tails wrap across bar one."""
    onset = beat + (swing if int(beat) % 2 else 0.)
    start = round(onset * tick * SR) % len(bus)
    n = min(len(bus) - start, len(clip))
    audio = clip[:, None] * gain * np.sqrt([1 - pan, 1 + pan])
    bus[start:start + n] += audio[:n]
    if n < len(audio):
        bus[:len(audio) - n] += audio[n:]


@lru_cache(maxsize=500)
def note(midi, seconds, kind):
    t = time(seconds)
    hz = 440 * 2 ** ((midi - 69) / 12)
    phase = TAU * hz * t
    env = np.minimum(1, t * 220) * np.minimum(1, (seconds - t) * 32)
    if kind == "bass":
        return env * np.tanh(1.7 * np.sin(phase) + 0.38 * np.sin(2 * phase)
                             + 0.32 * np.sin(3 * phase)) * np.exp(-2 * t)
    if kind == "bell":
        return env * np.sin(phase + 1.1 * np.sin(phase * 2) * np.exp(-9 * t)) * np.exp(-5 * t)
    phase += 0.13 * np.sin(TAU * t * 5) * np.minimum(1, 6 * t)
    saw = np.zeros(len(t))
    for h in range(1, min(17, int(13500 / hz))):
        saw += (np.sin(phase * h) + np.sin(phase * h * 1.006)
                + np.sin(phase * h * 0.995)) / (3 * h)
    if kind == "chord":
        return env * (0.4 * saw + 0.6 * np.sin(phase)) * np.exp(-t * 3.5)
    return env * np.tanh(saw * 1.8 + np.sin(phase * 2) * 0.2)


# Each row is a two-bar melodic hook in natural minor scale degrees.
HOOKS = {
    "menu": (114, 55, [0, 4, 2, 5, 7, 6, 4, 2, 1, 4, 3, 2, 0]),
    "tide": (158, 57, [4, 7, 8, 9, 7, 4, 5, 4, 2, 4, 1, 3, 2]),
    "mesa": (164, 52, [7, 4, 7, 9, 11, 9, 7, 6, 4, 5, 4, 2, 3]),
    "grove": (152, 54, [0, 2, 4, 7, 6, 5, 4, 7, 9, 8, 6, 4, 5]),
}
SCALE = [0, 2, 3, 5, 7, 8, 10]
RHYTHM = [0, 3, 4, 6, 8, 11, 14, 16, 18, 20, 23, 26, 28]


def music(name):
    bpm, root, melody = HOOKS[name]
    tick = 15.0 / bpm  # one sixteenth
    bars = 16 if name == "menu" else 32
    total = round(bars * 16 * tick * SR)
    rhythm = np.zeros((total, 2))
    synth = np.zeros_like(rhythm)
    lead = np.zeros_like(rhythm)
    kick, snare, closed, opened = drums()
    play = partial(place, tick, 0.)
    instrument = {"tide": "pan", "mesa": "guitar", "grove": "wind", "menu": "bell"}[name]

    def pitch(degree):
        return root + SCALE[degree % 7] + degree // 7 * 12

    for bar in range(bars):
        q = bar * 16
        root_degree = [0, 5, 2, 6, 0, 3, 5, 6, 5, 6, 0, 2, 3, 2, 5, 4][bar % 16]
        chord = [pitch(root_degree + d) for d in (0, 2, 4)]
        breakdown = bars > 16 and 16 <= bar < 20
        for b in range(4):
            p = q + 4 * b
            if name == "grove":
                play(rhythm, p if b != 1 else p + 2, snare if b == 2 else kick, .54 if b == 2 else .77)
                play(synth, p, solo(chord[b % 3], tick * 8., "ice"), .13, -.4 if b % 2 else .4)
            else:
                if not breakdown or b in [0, 3]:
                    play(rhythm, p, kick, 0.86)
                if b % 2:
                    play(rhythm, p, snare, 0.59)
            if name == "tide":
                play(rhythm, p + (1 if b % 2 else 3), drum_skin(234 if b % 2 else 178), .21, .39)
            elif name == "mesa":
                play(rhythm, p + 3, drum_skin(109), .26, -.24)
                play(synth, p + 1, solo(chord[b % 3] - 12, tick * 3., "guitar"), .14, .4)
            play(rhythm, p, closed, 0.08, -0.42)
            play(rhythm, p + 2, opened if bar >= 4 else closed, 0.13, 0.36)
            if b % 2 and bar >= 8:
                play(rhythm, p + 3, closed, 0.085, -0.38)
            play(synth, p + 2, note(chord[0] - 24, tick * 1.87, "bass"), 0.46)
            if name != "menu" and not breakdown:
                play(synth, p + 1, note(chord[0] - 12, tick * 0.90, "bass"), 0.20)
            for j, key in enumerate(chord):
                play(synth, p + 1.75, note(key, tick * 2.14, "chord"), 0.13, (j - 1) * 0.55)
            if bar >= 4 and b != 3:
                play(synth, p, note(chord[b % 3] + 12, tick * 2.3, "bell"), 0.14, -0.55)
                play(synth, p + 3, note(chord[(b + 1) % 3] + 12, tick * 1.6, "bell"), 0.10, 0.48)
        if bar % 8 == 7:
            for k in range(4):
                play(rhythm, q + 12 + k, snare, 0.26 + 0.08 * k, k * 0.15 - 0.2)
        if bar % 2 == 0:
            hook = melody if bar % 8 != 6 else melody[5:] + melody[:5]
            for j, onset in enumerate(RHYTHM):
                if 8 <= bar < 16 and j in [1, 4, 8]:
                    continue
                degree = hook[j] + [0, -2, 1, 0][(bar // 2) % 4]
                if j >= 10 and bar % 8 == 6:
                    degree = [4, 2, 0][j - 10]
                beats = (RHYTHM + [32])[j + 1] - onset
                dur = tick * (beats - 0.16)
                kind = "bell" if breakdown else instrument
                voice = note if kind == "bell" else solo
                play(lead, q + onset, voice(pitch(degree) + 12, dur, kind), 0.37, 0.06)
                if bar >= 22 and j % 3 != 1:
                    play(lead, q + onset, voice(pitch(degree + 2) + 12, dur, kind), 0.17, -0.3)

    finish_song(name, tick, rhythm, synth, lead)


def finish_song(name, tick, rhythm, synth, lead):
    echo = np.roll(lead[:, ::-1], round(tick * 3 * SR), axis=0) * 0.24
    echo += np.roll(lead, round(tick * 6 * SR), axis=0) * 0.12
    if name in ("fuji", "aurora", "swiss", "dragon"):
        # Longer, diffuse reflections trail the flute between the peaks.
        for lag, level in ((.182, .105), (.377, .081), (.612, .061), (.915, .043)):
            echo += np.roll(lead[:, ::-1], round(SR * lag), axis=0) * level
    depth = .26 if name in ("sakura", "fuji", "aurora") else .46
    pump = 1 - depth * np.exp(-12 * (np.arange(len(lead)) / SR % (tick * 4)))
    mix = np.tanh(1.2 * (rhythm + (synth + lead + echo) * pump[:, None]))
    # Match circuit loudness without compressing the transients and leave
    # headroom for peaks that increase during Vorbis encoding.
    rendered = pcm(mix, .74, .221) if name in TITLES else pcm(mix)
    tags = []
    if name in TITLES:
        tags = ["-metadata", "title=" + TITLES[name], "-metadata", "album=Slimmy Drift",
                "-fflags", "+bitexact"]
    run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR),
         "-ac", "2", "-i", "pipe:0", *tags, "-c:a", "libvorbis", "-q:a", "4",
         str(OUT / (name + ".ogg"))], input=rendered, check=True)


@dataclass(frozen=True)
class Passage:
    # Alternate between one or more rhythms. Each bar gives the bass offset,
    # chord third (0 for open fifths) and lead pitches relative to the tonic.
    rhythms: tuple[tuple[int, ...], ...]
    bars: tuple[tuple[int, int, tuple[int, ...]], ...]


@dataclass(frozen=True)
class Score:
    bpm: int
    tonic: int  # MIDI pitch at the lead octave
    voice: str
    swing: float  # Delay on offbeat sixteenths, in fractions of a sixteenth
    hook: Passage
    answer: Passage


# Each tune has a four-bar hook and a contrasting eight-bar response.
# The instrumental break and final chorus return to the opening harmony.
SCORES = {
    **compose_routes7.scores(Score, Passage),
    **compose_routes8.scores(Score, Passage),
    "aurora": Score(144, 64, "fiddle", .045,
        # A high string melody winds around a low open E and B drone.
        Passage(((0, 3, 5, 6, 8, 11, 12),), (
            (0, 3, (7, 10, 12, 14, 15, 14, 12)), (-2, 4, (10, 12, 9, 7, 5, 7, 10)),
            (-7, 4, (9, 7, 5, 4, 5, 9, 12)), (0, 0, (7, 10, 7, 5, 3, 2, 0)),
        )),
        Passage(((0, 2, 4, 7, 10, 12), (0, 4, 6, 8, 9, 13, 14)), (
            (3, 4, (15, 14, 10, 7, 10, 15)), (-2, 4, (14, 17, 14, 10, 9, 7, 5)),
            (0, 3, (7, 10, 14, 15, 14, 12)), (-7, 4, (5, 9, 12, 9, 5, 7, 9)),
            (3, 4, (10, 12, 15, 19, 17, 15)), (-2, 4, (14, 10, 12, 7, 5, 7, 9)),
            (-5, 3, (14, 10, 7, 2, 5, 7)), (0, 0, (12, 7, 5, 3, 2, 0, 2)),
        ))),
    "caldera": Score(176, 57, "fuzz", 0.,
        Passage(((0, 1, 4, 6, 8, 10, 11, 14),), (
            (0, 0, (0, 0, 7, 12, 10, 7, 5, 3)), (1, 4, (1, 1, 8, 13, 12, 8, 5, 1)),
            (-2, 4, (10, 10, 5, 7, 10, 12, 14, 12)), (0, 3, (15, 12, 7, 3, 0, 3, 1, 0)),
        )),
        Passage(((0, 2, 5, 8, 11, 14), (0, 3, 6, 9, 10, 12, 15)), (
            (-4, 4, (8, 12, 15, 20, 19, 15)), (-2, 4, (14, 10, 7, 5, 7, 10, 14)),
            (0, 3, (15, 19, 24, 19, 15, 12)), (3, 4, (10, 7, 3, 7, 10, 15, 17)),
            (1, 4, (13, 17, 20, 17, 13, 8)), (0, 3, (7, 10, 12, 15, 12, 7, 3)),
            (-7, 3, (5, 8, 12, 17, 20, 17)), (-5, 4, (19, 14, 11, 7, 5, 2, 1)),
        ))),
    "neon": Score(172, 69, "laser", 0.,
        Passage(((0, 2, 3, 6, 8, 11, 14),), (
            (0, 3, (12, 7, 12, 15, 14, 12, 7)), (-4, 4, (8, 3, 8, 12, 15, 12, 8)),
            (-2, 4, (10, 5, 10, 14, 12, 10, 5)), (-5, 4, (7, 2, 7, 11, 14, 11, 7)),
        )),
        Passage(((0, 4, 6, 7, 10, 12), (0, 3, 4, 6, 8, 9, 12, 15)), (
            (-4, 4, (15, 12, 8, 12, 15, 17)), (-2, 4, (14, 10, 7, 5, 7, 10, 14, 15)),
            (0, 3, (12, 7, 3, 7, 12, 15)), (-5, 3, (14, 10, 7, 10, 14, 15, 19, 17)),
            (-7, 3, (17, 12, 8, 12, 17, 20)), (-4, 4, (15, 12, 8, 5, 8, 12, 15, 14)),
            (-2, 4, (10, 14, 12, 10, 7, 5)), (-5, 4, (7, 11, 14, 16, 14, 11, 7, 11)),
        ))),
    "sakura": Score(154, 62, "koto", .06,
        # D, E flat, G, A and B flat. Leave the first and last fifths open
        # so the player can hear the raised strings resolve.
        Passage(((0, 3, 4, 7, 9, 12, 14),), (
            (0, 0, (0, 1, 5, 7, 12, 8, 7)), (-7, 3, (7, 5, 7, 8, 12, 13, 12)),
            (-4, 4, (8, 12, 13, 17, 13, 12, 8)), (0, 0, (7, 8, 7, 5, 1, 0, -5)),
        )),
        Passage(((0, 2, 4, 8, 11, 14), (0, 4, 6, 8, 10, 11, 12, 15)), (
            (-7, 3, (17, 13, 12, 8, 12, 5)), (-4, 4, (8, 12, 13, 12, 8, 7, 5, 7)),
            (0, 0, (12, 7, 5, 1, 5, 0)), (-5, 0, (7, 12, 13, 17, 20, 19, 17, 13)),
            (-7, 3, (17, 12, 8, 5, 8, 12)), (1, 0, (13, 8, 5, 1, 5, 8, 13, 12)),
            (-5, 0, (7, 8, 12, 19, 13, 8)), (0, 0, (7, 5, 1, 0, -5, 0, 1, 0)),
        ))),
    "paris": Score(138, 65, "reed", .28,
        Passage(((0, 3, 5, 6, 9, 12, 15),), (
            (0, 3, (7, 12, 15, 14, 12, 7, 8)), (-5, 4, (11, 7, 6, 7, 11, 14, 11)),
            (-4, 4, (12, 8, 7, 8, 12, 15, 12)), (-5, 4, (14, 11, 10, 11, 7, 2, 7)),
        )),
        Passage(((0, 2, 3, 5, 8, 11, 12), (1, 3, 6, 7, 8, 12, 14, 15)), (
            (3, 4, (15, 14, 15, 19, 22, 19, 15)), (-2, 4, (14, 10, 9, 10, 14, 17, 15, 14)),
            (-7, 3, (12, 11, 12, 8, 5, 4, 5)), (-5, 4, (7, 11, 10, 11, 14, 7, 8, 11)),
            (-4, 4, (12, 11, 12, 15, 20, 17, 15)), (-7, 3, (17, 12, 7, 8, 12, 5, 7, 8)),
            (-5, 4, (11, 10, 11, 14, 17, 14, 11)), (0, 3, (12, 7, 5, 3, 0, 3, 5, 6)),
        ))),
    "fuji": Score(146, 66, "bamboo", 0.,
        Passage(((0, 5, 7, 9, 13),), (
            (0, 3, (7, 12, 10, 7, 3)), (-4, 4, (3, 7, 5, 3, 0)),
            (-7, 3, (5, 10, 12, 15, 12)), (-2, 4, (10, 7, 5, 3, 0)),
        )),
        Passage(((0, 7, 10, 12), (0, 3, 5, 8, 9, 11)), (
            (3, 4, (15, 12, 10, 7)), (-2, 4, (10, 12, 10, 7, 5, 2)),
            (-7, 3, (5, 3, 0, -2)), (0, 3, (0, 3, 5, 7, 10, 12)),
            (-4, 4, (12, 15, 12, 7)), (-7, 3, (5, 7, 10, 12, 15, 17)),
            (-2, 4, (10, 7, 5, 2)), (0, 3, (3, 5, 7, 5, 3, 0)),
        ))),
    "bali": Score(148, 64, "bronze", .12,
        Passage(((0, 1, 4, 6, 7, 10, 12, 15),), (
            (0, 3, (0, 7, 3, 7, 12, 7, 3, 1)), (-4, 4, (8, 12, 15, 12, 8, 3, 8, 12)),
            (-7, 3, (5, 8, 12, 17, 12, 8, 5, 3)), (0, 3, (7, 8, 7, 3, 1, 3, 0, 7)),
        )),
        Passage(((0, 2, 3, 5, 8, 9, 11, 13, 14), (1, 3, 5, 6, 8, 10, 14)), (
            (-7, 3, (17, 12, 8, 5, 8, 12, 17, 12, 8)), (1, 4, (13, 8, 5, 8, 13, 8, 5)),
            (0, 3, (12, 7, 3, 0, 7, 12, 15, 12, 7)), (-4, 4, (8, 3, 8, 12, 15, 12, 8)),
            (-7, 3, (5, 8, 12, 17, 12, 8, 5, 8, 12)), (1, 4, (13, 8, 5, 1, 5, 8, 13)),
            (-4, 4, (8, 12, 15, 20, 15, 12, 8, 5, 3)), (0, 3, (7, 3, 1, 3, 0, -5, 0)),
        ))),
    "monaco": Score(166, 67, "brass", 0.,
        Passage(((0, 2, 5, 8, 10, 13),), (
            (0, 3, (0, 0, 7, 12, 12, 15)), (3, 4, (10, 10, 7, 3, 3, 5)),
            (-4, 4, (8, 8, 12, 15, 15, 17)), (-2, 4, (14, 10, 5, 10, 14, 10)),
        )),
        Passage(((0, 3, 6, 11, 12), (0, 4, 6, 7, 9, 12, 14)), (
            (3, 4, (15, 19, 22, 19, 15)), (-5, 3, (14, 10, 7, 10, 14, 12, 10)),
            (-4, 4, (8, 12, 15, 12, 8)), (-2, 4, (10, 14, 17, 14, 10, 5, 10)),
            (-7, 3, (17, 15, 12, 8, 5)), (-4, 4, (8, 12, 15, 12, 8, 3, 8)),
            (-2, 4, (14, 17, 22, 17, 14)), (-5, 4, (11, 7, 2, 7, 11, 14, 11)),
        ))),
    "amalfi": Score(152, 62, "mandolin", .08,
        Passage(((0, 2, 4, 6, 9, 11, 14),), (
            (0, 4, (4, 7, 9, 12, 14, 12, 7)), (-3, 3, (9, 12, 16, 12, 9, 7, 4)),
            (-7, 4, (5, 9, 12, 9, 5, 4, 2)), (-5, 4, (7, 11, 14, 11, 7, 2, -1)),
        )),
        Passage(((0, 1, 2, 4, 7, 8, 12, 14), (0, 3, 6, 8, 11, 12)), (
            (-7, 4, (17, 16, 14, 12, 9, 5, 9, 12)), (0, 4, (16, 14, 12, 7, 9, 12)),
            (2, 3, (14, 12, 11, 9, 5, 2, 5, 9)), (-5, 4, (11, 14, 19, 14, 12, 11)),
            (-3, 3, (9, 11, 12, 16, 14, 12, 9, 7)), (-7, 4, (5, 9, 12, 9, 5, 2)),
            (-5, 4, (7, 9, 11, 14, 12, 11, 7, 2)), (0, 4, (4, 7, 12, 0, 2, 4)),
        ))),
    "swiss": Score(156, 62, "alphorn", .11,
        Passage(((0, 3, 6, 8, 12, 14),), (
            (0, 4, (0, 7, 12, 16, 12, 7)), (-7, 4, (5, 12, 17, 21, 17, 12)),
            (-5, 4, (7, 11, 14, 19, 14, 11)), (0, 4, (12, 7, 4, 0, 2, 4)),
        )),
        Passage(((0, 2, 4, 6, 8, 11, 14), (0, 3, 7, 8, 11)), (
            (-7, 4, (5, 9, 12, 16, 17, 16, 12)), (0, 4, (16, 12, 7, 4, 7)),
            (-3, 3, (9, 12, 16, 19, 21, 19, 16)), (-5, 4, (14, 11, 7, 2, 11)),
            (-7, 4, (12, 14, 17, 21, 17, 14, 12)), (0, 4, (16, 14, 12, 7, 4)),
            (-5, 4, (7, 11, 14, 19, 14, 11, 7)), (0, 4, (12, 7, 4, 0, -5)),
        ))),
    "jakarta": Score(148, 66, "bamboo", .17,
        Passage(((0, 2, 3, 6, 8, 11, 13),), (
            (0, 3, (7, 10, 12, 7, 3, 5, 7)), (-2, 4, (10, 12, 14, 10, 5, 7, 10)),
            (-4, 4, (8, 12, 15, 12, 7, 3, 5)), (-5, 4, (7, 8, 11, 14, 11, 8, 7)),
        )),
        Passage(((0, 1, 4, 6, 7, 8, 11, 14), (1, 3, 5, 8, 10, 14)), (
            (-7, 3, (5, 8, 12, 10, 12, 17, 12, 8)), (0, 3, (7, 12, 15, 14, 12, 7)),
            (-4, 4, (8, 12, 15, 17, 15, 12, 10, 8)), (-2, 4, (10, 7, 5, 2, 5, 10)),
            (3, 4, (15, 14, 10, 7, 10, 15, 19, 15)), (-7, 3, (12, 8, 5, 12, 17, 12)),
            (-5, 4, (14, 11, 8, 7, 8, 11, 14, 11)), (0, 3, (12, 7, 3, 0, 3, 7)),
        ))),
    "dragon": Score(144, 64, "bow", .01,
        Passage(((0, 5, 6, 8, 13),), (
            (0, 3, (7, 10, 12, 15, 12)), (-2, 0, (10, 7, 5, 10, 7)),
            (-7, 0, (5, 7, 10, 12, 17)), (0, 0, (15, 12, 10, 7, 3)),
        )),
        Passage(((0, 2, 3, 4, 8, 10, 14), (0, 6, 9, 11, 12)), (
            (3, 4, (3, 5, 7, 10, 15, 10, 7)), (0, 3, (12, 7, 10, 12, 15)),
            (-2, 0, (10, 12, 15, 17, 22, 19, 17)), (-7, 0, (12, 17, 15, 12, 10)),
            (-4, 4, (15, 12, 10, 7, 3, 7, 12)), (0, 3, (19, 15, 12, 10, 7)),
            (-7, 0, (5, 7, 10, 12, 17, 15, 10)), (0, 0, (12, 7, 5, 3, 0)),
        ))),
    "kitchen": Score(166, 60, "mallet", .22,
        Passage(((0, 2, 4, 5, 7, 10, 12, 15),), (
            (0, 4, (12, 4, 7, 12, 16, 19, 12, 4)), (2, 3, (14, 5, 9, 14, 17, 21, 14, 5)),
            (-5, 4, (11, 2, 7, 11, 14, 17, 11, 2)), (0, 4, (12, 7, 4, 7, 12, 16, 12, 11)),
        )),
        Passage(((0, 1, 3, 6, 8, 9, 11, 14), (0, 2, 4, 7, 10, 11, 13)), (
            (-3, 3, (9, 12, 16, 21, 19, 16, 12, 9)), (-7, 4, (5, 9, 12, 17, 16, 14, 12)),
            (2, 4, (14, 9, 6, 2, 9, 14, 18, 21)), (-5, 4, (19, 14, 11, 7, 5, 2, -1)),
            (0, 4, (0, 4, 7, 12, 16, 12, 7, 4)), (-3, 3, (9, 12, 16, 21, 16, 12, 9)),
            (-5, 4, (7, 11, 14, 19, 17, 14, 11, 7)), (0, 4, (12, 4, 7, 0, -5, 0, 7)),
        ))),
    "port": Score(136, 61, "siren", .06,
        Passage(((0, 3, 7, 8, 11, 14),), (
            (0, 0, (0, 0, 7, 12, 10, 7)), (-4, 4, (8, 8, 3, 12, 8, 7)),
            (3, 3, (3, 3, 6, 10, 13, 10)), (-5, 0, (7, 7, 5, 2, 7, -5)),
        )),
        Passage(((0, 6, 7, 8, 12), (0, 2, 5, 6, 8, 11, 14)), (
            (-7, 3, (5, 8, 10, 12, 5)), (-4, 4, (8, 12, 15, 12, 8, 7, 3)),
            (0, 0, (0, 7, 10, 12, 7)), (0, 3, (15, 15, 14, 12, 7, 6, 3)),
            (-7, 3, (5, 8, 10, 12, 17)), (-2, 4, (14, 10, 7, 5, 2, 5, 10)),
            (-5, 0, (7, 7, 14, 13, 7)), (0, 0, (12, 7, 3, 0, 0, -5, 7)),
        ))),
    "junction": Score(176, 57, "arcade", 0.,
        Passage(((0, 2, 3, 6, 8, 10, 12, 14),), (
            (0, 3, (12, 15, 19, 12, 22, 19, 15, 19)), (-4, 4, (8, 12, 15, 8, 20, 15, 12, 15)),
            (-7, 3, (5, 8, 12, 17, 20, 17, 15, 12)), (-5, 4, (7, 11, 14, 19, 23, 19, 14, 11)),
        )),
        Passage(((0, 3, 4, 7, 8, 11, 12), (0, 2, 4, 6, 8, 12)), (
            (3, 4, (15, 10, 19, 15, 22, 19, 15)), (-2, 4, (14, 10, 5, 2, 10, 14)),
            (0, 3, (12, 7, 15, 12, 19, 15, 12)), (0, 3, (24, 22, 19, 15, 12, 7)),
            (-4, 4, (8, 3, 12, 8, 15, 12, 8)), (-2, 4, (10, 14, 17, 22, 17, 14)),
            (-5, 4, (11, 7, 14, 11, 19, 14, 11)), (0, 0, (12, 7, 3, 0, 7, 19)),
        ))),
}


def koto(t, hz, midi, bend):
    # The plectrum briefly excites a bright, stiff string. At selected
    # notes the left hand presses behind the bridge to raise its pitch.
    pitch = .42 * np.exp(-55 * t)
    if bend:
        press = np.clip((t - .047) / .092, 0., 1.)
        pitch += press * press * (3. - 2. * press) + .06 * np.sin(TAU * 5.1 * t) * press
    p = np.cumsum(TAU * hz / SR * 2 ** (pitch / 12))
    y = np.zeros_like(t)
    for h in range(1, min(18, int(13400 / hz))):
        strength = np.sin(.156 * np.pi * h) / h**.92
        y += np.sin(h * p * (1. + .00015 * h * h)) * strength * np.exp(-(2.5 + 2.12 * h) * t)
    pick = noise(t, 1950, 9700, np.random.default_rng(830 + midi))
    body = np.sin(TAU * 278 * t) + .5 * np.sin(TAU * 562 * t)
    return np.tanh(1.65 * y + .23 * pick * np.exp(-108 * t) + .14 * body * np.exp(-28 * t))


def bamboo(t, hz, midi, seconds):
    # A sliding, breathy flute. Air arrives before the pitch, and each long
    # note develops a wider vibrato, then bends down as the column empties.
    rng = np.random.default_rng(1500 + midi)
    breath = noise(t, 760, 6120, rng)
    bore = noise(t, hz * .81, hz * 1.34, rng)
    vibrato = np.sin(TAU * (4.76 + .11 * (midi % 5)) * t) * (1. - np.exp(-6.8 * t))
    pitch = .25 * vibrato - 1.89 * np.exp(-32 * t) - .83 * np.exp(-24 * (seconds - t))
    p = np.cumsum(TAU * hz / SR * 2 ** (pitch / 12))
    column = np.sin(p) + .21 * np.sin(2 * p) + .116 * np.sin(3 * p + vibrato)
    contour = (1. - np.exp(-26 * t)) * np.minimum(1., (seconds - t) * 14.)
    air = .105 * bore + (.079 + .226 * np.exp(-18 * t)) * breath
    return air + (column + .08 * bore) * contour * (.93 + .081 * vibrato)


@lru_cache(maxsize=384)
def solo(midi, seconds, voice):
    t = time(seconds)
    hz = 440 * 2 ** ((midi - 69) / 12)
    p = TAU * hz * t
    env = np.minimum(1, t * 270) * np.minimum(1, (seconds - t) * 28)
    if voice == "drop":
        # Ringing bubbles rise abruptly in pitch as their volume shrinks.
        p += 5.2 * np.exp(-48*t)
        return env * (.91*np.sin(p) + .36*np.sin(2*p)) * np.exp(-8.1*t)
    if voice in ("bone", "rivets", "toybox"):
        ratio, decay = {"bone": (2.83, 10.2), "rivets": (1.41, 6.2), "toybox": (3.986, 4.3)}[voice]
        y = np.sin(p) + .56*np.sin(ratio*p)*np.exp(-21*t)
        y += .32*np.sin((ratio + .013)*p)*np.exp(-9*t)
        y += .32*noise(t, 1800, 8600, np.random.default_rng(956 + midi))*np.exp(-101*t)
        return env * np.tanh(y) * np.exp(-decay*t)
    if voice == "silk":
        p += .56*np.sin(TAU*5.2*t) * np.minimum(1., t*8.)
        y = sum(np.sin(j*p * (1 + .00025*j*j))/j**.71 for j in range(1, 9))
        pick = np.sin(TAU*847*t) * np.exp(-33*t)
        return env * np.tanh(y + .24*pick) * np.exp(-5.6*t)
    if voice == "neon":
        y = np.sin(p + .71*np.sin(3*p)*np.exp(-9*t))
        return env * np.tanh(1.27*y + .41*np.sin(.996*p) + .25*np.sin(2.01*p))
    if voice == "orbit":
        p += .33*np.sin(TAU*4.8*t)
        return env * np.sin(p + 1.82*np.cos(2*p)*np.exp(-7*t)) * np.exp(-2.7*t)
    if voice == "airfoil":
        attack = 1 - np.exp(-43*t)
        y = np.sin(p) + .36*np.sin(2.007*p) + .27*np.sin(.998*p)
        return env * attack * np.tanh(y + .31*np.sin(3*p)*attack)
    if voice == "roar":
        p += .55*np.sin(TAU*19*t) * np.exp(-5*t)
        y = np.sin(p) + .52*np.sin(1.99*p) + .32*np.sin(3*p)
        return env * np.tanh(1.42*y + .26*np.sin(.5*p)) * np.exp(-1.83*t)
    if voice == "alphorn":
        # Soft lip attack followed by a brightening, slightly unstable column.
        pressure = 1 - np.exp(-t * 25)
        p += 2.6 * np.exp(-t * 41) + .19 * np.sin(TAU * 5.7 * t) * pressure
        y = np.sin(p) + (.32 * np.sin(2*p) + .21 * np.sin(3*p)) * pressure
        return env * pressure * np.tanh(y * 1.34)
    if voice == "bow":
        # Slide into the attack then rock the sustained note under the bow.
        finger = .26 * np.sin(TAU * 6.17 * t) * (1 - np.exp(-8*t))
        p = np.cumsum(TAU * hz / SR * 2 ** ((finger - 2.75 * np.exp(-29*t)) / 12))
        y = sum(np.sin(h*p + .05*h) / h**.92 for h in range(1, min(15, int(12300 / hz))))
        y += .034 * noise(t, 920, 6500, np.random.default_rng(579 + midi))
        return env * np.minimum(1., 48*t) * np.tanh(y * 1.26)
    if voice == "mallet":
        # The rim of a bowl rings at a non-harmonic fifth. Leave room for
        # the harder clink at the start of the note.
        y = np.sin(p) + .42 * np.sin(2.51*p) * np.exp(-17*t) + .22 * np.sin(4.02*p) * np.exp(-24*t)
        y += .14 * noise(t, 1060, 6300, np.random.default_rng(midi)) * np.exp(-130*t)
        return env * y * np.exp(-6.4*t)
    if voice == "siren":
        p += .62 * np.sin(TAU * 3.1*t) + 1.26 * np.exp(-32*t)
        y = np.sin(p) + .44*np.sin(1.006*p) + .51*np.sin(1.5*p) + .27*np.sin(3*p)
        return env * np.tanh(y * 1.58) * np.minimum(1., 62*t)
    if voice == "arcade":
        # Narrow pulse with a sweeping duty cycle, like a racing cabinet.
        pwm = .46 + .27 * np.sin(TAU * 3.7*t)
        y = sum(np.sin(h*p) * np.sin(np.pi*h*pwm) / h for h in range(1, min(16, int(12500 / hz))))
        return env * np.tanh(1.6 * y) * np.exp(-1.5*t)
    if voice == "fiddle":
        p += .24 * np.sin(TAU * 5.75 * t) * np.minimum(1., 7 * t)
        sympathy = np.sin(p * .996) * .42 + .19 * np.sin(p * 3.007)
        bow = sum(np.sin(p * h) * np.exp(-t * .24 * h) / h for h in range(1, 9))
        return env * np.minimum(1., 43 * t) * np.tanh(.93 * bow + sympathy)
    if voice == "fuzz":
        # Detuned power fifths through a soft-clipping amp.
        p -= 1.15 * np.exp(-58 * t)
        drive = np.sin(p) + .57 * np.sin(1.497 * p) + .29 * np.sin(p * 2.008)
        return env * np.tanh(drive * 2.46) * np.exp(-2.8 * t)
    if voice == "bamboo":
        return env * bamboo(t, hz, midi, seconds)
    if voice in ("koto", "bend"):
        return env * koto(t, hz, midi, voice == "bend")
    if voice == "wind":
        # The light whistle on Moonlight Pines.
        air = noise(t, 900, 5900, np.random.default_rng(midi + 507))
        p += .34 * np.sin(TAU * 5.1 * t) * np.minimum(1., 4. * t) + 4. * np.exp(-28 * t)
        tone = np.sin(p) + .2 * np.sin(2 * p) + .115 * np.sin(3 * p)
        return env * ((.053 + .29 * np.exp(-43 * t)) * air + tone * np.minimum(1., 37 * t))
    if voice == "pan":
        y = np.sin(p) + .52 * np.sin(p * 2.006) + .31 * np.sin(p * 2.986)
        return env * np.tanh(y) * np.exp(-3.8 * t)
    if voice == "guitar":
        p += 2.76 * np.exp(-33 * t) + .28 * np.sin(TAU * 6.2 * t)
        y = np.sin(p) + .34 * np.sin(2 * p + 1.5) + .19 * np.sin(p * 4.01)
        return env * np.tanh(2.6 * y * np.exp(-5.5 * t))
    if voice == "laser":
        # Quick pitch scoop into a wide detuned saw stack.
        p += TAU * hz * .0023 * np.exp(-44 * t)
        y = sum((np.sin(h * p) + np.sin(h * p * .993) + np.sin(h * p * 1.007)) / (3 * h)
                for h in range(1, min(13, int(11800 / hz))))
        return env * np.tanh(y * 1.7)
    if voice == "reed":
        p += .12 * np.sin(TAU * 5.6 * t)
        y = sum(np.sin(x) + .5 * np.sin(2 * x) + .33 * np.sin(3 * x) + .18 * np.sin(5 * x)
                for x in (p, p * 1.009, p * .991))
        return env * np.tanh(y * .55) * (1. - .44 * np.exp(-43 * t))
    if voice == "brass":
        bite = np.minimum(t * 32., 1.) * np.exp(-2 * t)
        y = np.sin(p + .82 * np.sin(p * 2.) * bite) + .44 * np.sin(2 * p) * bite
        return env * np.tanh(y * 1.4)
    if voice in ("ice", "bronze"):
        partials = (2.01, 3.98, 6.9) if voice == "ice" else (1.51, 2.28, 3.8)
        y = np.sin(p) + .34 * np.sin(p * 1.007)
        for i, ratio in enumerate(partials):
            y += np.sin(ratio * p) * np.exp(-t * (5 + 4 * i)) * (.60 - .15 * i)
        return env * y * np.exp((-3.6 if voice == "ice" else -7.) * t)
    if voice != "mandolin":
        raise ValueError("Unknown lead voice: " + voice)
    # Paired strings lose their upper partials well before the fundamental.
    p -= 2.93 * np.exp(-49 * t)
    y = sum(np.sin(p * h) * np.exp(-2.5 * t * h) / h for h in range(1, 10))
    y += .55 * np.sin(p * 1.009) * np.exp(-4.5 * t)
    return env * np.tanh(1.43 * y) * np.exp(-1.65 * t)


def festival_drums(play, rhythm, bar):
    """Alternate the two sides of the drum line with a rolling pickup."""
    q = bar * 16
    play(rhythm, q, taiko(69), .74)
    play(rhythm, q + 8, taiko(78), .49)
    if 16 <= bar < 20:
        return
    for i in ((3, 4, 11, 14) if bar % 2 else (5, 6, 9, 12)):
        play(rhythm, q + i, taiko(147 if i % 2 else 106), .40, (-1) ** i * .42)
    if bar % 4 == 3:
        for i in range(6):
            play(rhythm, q + 13. + .5 * i, taiko(140 - 11 * i), .19 + i * .055, .4 - i * .16)


def circuit_melody(name, score, play, tick, bus, bar, onsets, pitches):
    q = bar * 16
    bridge = 16 <= bar < 24
    plucked = score.voice in ("koto", "mandolin", "bronze", "mallet", "bone", "silk",
                              "toybox", "rivets", "drop", "orbit")
    volume = {"sakura": .58, "fuji": .412, "bali": .44, "kitchen": .53,
              "dragon": .33, "port": .34, "swiss": .45, "stone": .67, "build": .52,
              "bath": .54, "wall": .54, "bedroom": .49, "airport": .43,
              "puncak": .42, "banjir": .54, "kelok": .48, "pasar": .58, "bolivia": .48,
              "antarctic": .42, "venice": .44, "stomach": .47}.get(name, .36)
    for i, (start, pitch) in enumerate(zip(onsets, pitches, strict=True)):
        if bridge and i % 2:
            continue
        duration = (onsets + (16,))[i + 1] - start
        key = score.tonic + pitch
        if bar // 4 in (1, 5, 7) and i in (0, 3):
            key += 12 if pitch < 5 else -12
        length = tick * (duration + 1.8 if plucked else duration - .22)
        kind = "ice" if bridge and not plucked else score.voice
        pan = .04
        if name == "sakura":
            pan = .17 if i % 2 else -.16
            length = tick * (duration + 3.6)
            if pitch % 12 in (0, 7) and duration >= 3 and (bar + i) % 2 == 0:
                kind = "bend"
        elif name == "fuji":
            length = tick * (duration - .08)
            if bridge:
                # A distant flute answers the bells across a longer rest.
                length = tick * (min(duration + 2, 16 - start) - .12)
                kind = "bamboo" if bar % 2 == 0 else "ice"
        elif name == "bali":
            pan = -.33 if i % 2 else .31
        elif name == "dragon" and bridge:
            kind = "bend" if i % 4 else "koto"
        elif name == "kitchen":
            pan = (.38 if i % 2 else -.32) * (-1 if bar % 2 else 1)
        elif name == "junction" and bridge:
            kind = "laser"
        elif name == "himalaya" and (bridge or bar % 4 == 2):
            kind = "bamboo"
        elif name in ("bath", "bedroom", "orbit"):
            pan = .28 * (-1)**(bar + i)
        elif name == "wall" and bridge:
            kind = "bow"
        level = .9 * volume if kind == "bamboo" and key > 76 else volume
        play(bus, q + start, solo(key, length, kind), level, pan)
        if name == "amalfi" and duration >= 2:
            for j in range(1, duration if 8 <= bar < 16 else 2):
                play(bus, q + start + j, solo(key, tick * 2., kind), .21, -.24)
        if bar >= 24 and i % 2 == 0:
            play(bus, q + start, solo(key - 12, length, kind), .17, -.29)


def landmark_part(name, play, tick, rhythm, bass, lead, bar, chord):
    """A local instrument or mechanical rhythm answering each new hook."""
    q = bar * 16
    bridge = 16 <= bar < 24
    if name == "swiss":
        for i in (2, 6, 10, 14):
            for k, midi in enumerate(chord):
                play(bass, q + i, solo(midi - 12, tick * 1.7, "reed"), .10, .27 * (k - 1))
        for i in (0, 3, 8, 12) if bar % 2 else (0, 6, 8):
            play(rhythm, q + i, solo(73 if i == 0 else 80, tick * 2.8, "bronze"), .15, -.51)
    elif name == "jakarta":
        # Interlock a muted high hand drum and a sliding low answer.
        for k in (1, 2, 6, 8, 11, 14) if bar % 2 else (0, 3, 6, 9, 10, 13):
            play(rhythm, q + k, drum_skin(243 if k % 2 else 107), .33, .34 if k % 2 else -.27)
        for i, k in enumerate((2, 5, 10, 13)):
            play(lead, q + k, solo(chord[(bar + i) % 3], tick * 4., "bronze"), .21, .55)
    elif name == "dragon":
        play(rhythm, q, taiko(61), .40)
        play(rhythm, q + 11, taiko(107), .29, .28)
        if bar % 4 == 3:
            for i, key in enumerate((0, 3, 5, 7, 10, 12, 15, 19)):
                play(lead, q + 12 + .5*i, solo(64 + key, tick * 4., "koto"), .21, -.54 + .15*i)
        for i in (1, 6, 9, 12):
            play(bass, q + i, solo(chord[i % 3] - 12, tick * 5., "koto"), .26, -.41)
    elif name == "kitchen":
        for i, k in enumerate((1, 3, 4, 7, 9, 12, 13, 15)):
            clip = drum_skin(320 + i*14) if i % 2 else solo(76 + i, tick * .9, "bronze")
            play(rhythm, q + k, clip, .21, .52 if i % 2 else -.55)
        if bar % 2:
            play(lead, q + 11, solo(chord[1], tick * 3., "brass"), .18, .41)
    elif name == "port":
        play(lead, q, solo(chord[0] - 12, tick * 10., "siren"), .20, -.33)
        for k in (0, 3, 6, 9, 10, 12):
            play(rhythm, q + k, solo(58 + k % 5, tick * 4., "bronze"), .20, .41)
            if not bridge:
                play(bass, q + k, solo(chord[0] - 12, tick * 1.35, "fuzz"), .25, -.37)
    elif name == "junction":
        for i in range(16):
            j = (0, 1, 2, 1)[i % 4]
            pitch = chord[j] + (12 if i % 8 > 3 else 0)
            play(lead, q + i, solo(pitch, tick * .92, "arcade"), .106, (-1)**i * .62)
        if bar % 4 == 3:
            for i, pitch in enumerate((24, 22, 19, 15)):
                play(lead, q + 12 + i, solo(57 + pitch, tick, "laser"), .15)
    elif name == "himalaya":
        play(bass, q, solo(chord[0] - 12, tick * 16, "alphorn"), .16, -.26)
        for i in (0, 7, 12):
            play(lead, q + i, solo(chord[i % 3] + 12, tick*7, "bronze"), .22, .31)
    elif name == "shibuya":
        for i in (1, 3, 6, 10, 12, 15):
            play(bass, q + i, solo(chord[i % 3] - 12, tick*1.4, "arcade"), .14, (-1)**i * .57)
        if bar % 4 == 3:
            play(lead, q + 14, solo(chord[0] + 12, tick*2, "laser"), .17)
    elif name == "bath":
        for i in (1, 5, 9, 12, 14, 15):
            play(lead, q + i, solo(chord[i % 3] + 12, tick*2.3, "drop"), .17, (-1)**(i//2) * .61)
        play(bass, q, solo(chord[0] - 12, tick*8, "pan"), .16)
    elif name == "airport":
        # A two-note boarding chime answers every other phrase.
        if bar % 2 == 0:
            for i, pitch in enumerate((chord[2], chord[0])):
                play(lead, q + 8 + 3*i, solo(pitch + 12, tick*6, "ice"), .24, .34 - i*.68)
        play(bass, q, solo(chord[2] - 12, tick*14, "brass"), .106, .22)
    elif name == "wall":
        for i in (0, 3, 8, 10, 14):
            play(rhythm, q + i, taiko(101 + i), .36, .21 if i % 2 else -.26)
        for i in (5, 7, 10, 12):
            play(lead, q + i, solo(chord[i % 3], tick*4, "silk"), .24, .45)
    elif name == "build":
        for i in (0, 3, 4, 7, 10, 12, 15):
            play(rhythm, q + i, drum_skin(79 + 6*(i % 4)), .36, -.32)
            play(bass, q + i, solo(chord[0] - 12, tick*1.46, "fuzz"), .16, .32)
    elif name == "bedroom":
        for i in (0, 3, 6, 10, 12, 15):
            play(lead, q + i, solo(chord[(i//2) % 3] + 12, tick*5., "toybox"), .22, (-1)**i * .46)
        if bar % 2:
            play(bass, q + 6, solo(chord[0], tick*6., "reed"), .11, -.26)
    elif name == "orbit":
        for i in range(0, 16, 2):
            play(lead, q + i, solo(chord[(i//2) % 3], tick*5., "orbit"), .15, .73*np.sin(i*.36))
        play(bass, q, solo(chord[0] - 12, tick*16., "wind"), .15)
    elif name == "stone":
        for i in (0, 3, 4, 6, 10, 11, 13, 15):
            play(rhythm, q + i, drum_skin(97 + 18*(i % 3)), .5, (-1)**i*.42)
        for i in (2, 8, 12):
            play(bass, q + i, solo(chord[(i//2) % 3] - 12, tick*3.1, "bone"), .41)
    elif name == "dino":
        for i in (0, 1, 5, 6, 8, 10, 12, 13):
            play(rhythm, q + i, taiko(69 + i*4), .44, .43 if i % 2 else -.41)
        for i in (0, 8) if bar % 2 else (0, 6, 11):
            play(bass, q + i, solo(chord[0] - 12, tick*4., "roar"), .24)


def circuit_music(name, score):
    tick = 15. / score.bpm
    total = round(32 * 16 * tick * SR)
    rhythm = np.zeros((total, 2))
    bass = np.zeros_like(rhythm)
    lead = np.zeros_like(rhythm)
    kick, snare, hat, open_hat = drums(np.random.default_rng(147 + score.bpm))
    play = partial(place, tick, score.swing)

    for bar in range(32):
        q = bar * 16
        passage = score.answer if 8 <= bar < 16 else score.hook
        onsets = passage.rhythms[bar % len(passage.rhythms)]
        degree, third, pitches = passage.bars[bar % len(passage.bars)]
        key = score.tonic + degree
        chord = [key, key + third, key + 7] if third else [key, key + 7, key + 12]
        bridge = 16 <= bar < 24
        if name in compose_routes8.DUETS:
            compose_routes8.duet(name, play, tick, (kick, snare, hat, open_hat), rhythm, bass,
                                 lead, bar, chord, note, solo, drum_skin)
            circuit_melody(name, score, play, tick, lead, bar, onsets, pitches)
            continue
        landmark_part(name, play, tick, rhythm, bass, lead, bar, chord)
        if name == "aurora":
            for i, offset in enumerate((-12, -5)):
                play(bass, q, solo(score.tonic + offset, tick * 16., "fiddle"), .118, -.62 + i * 1.24)
            for j in (1, 6, 11):
                play(lead, q + j, solo(chord[j % 3] + 12, 5.5 * tick, "ice"), .132, -.48 if j % 2 else .48)
        elif name == "caldera":
            for k in (0, 3, 6, 9, 12, 14):
                play(rhythm, q + k, drum_skin(91 + 9 * (k % 5)), .37, .34 if k % 2 else -.34)
                if not bridge:
                    play(bass, q + k, solo(key - 12, 1.4 * tick, "fuzz"), .18, -.21)
        if name == "sakura":
            festival_drums(play, rhythm, bar)
            if bar % 4 == 3:
                # Sweep across the open strings into the next downbeat.
                for i, tone in enumerate((-12, -11, -7, -5, -4, 0, 1, 5)):
                    zither = solo(score.tonic + tone, tick * 4., "koto")
                    play(lead, q + 13. + .36 * i, zither, .18 + i * .014, -.68 + .19 * i)
        elif name == "fuji":
            play(lead, q + 2, solo(key + 12, 12 * tick, "ice"), .19, .46)
            play(lead, q + 8, solo(key - 12, 18 * tick, "bronze"), .26, -.45)
            if bar % 2:
                play(lead, q + 14, solo(key + 19, tick * 6., "ice"), .105, -.36)
        elif name == "bali":
            play(lead, q, solo(key - 24, tick * 13., "bronze"), .56)
            for i in (2, 3, 8, 9, 13, 14):
                play(rhythm, q + i, drum_skin(231 if i % 2 else 149), .216, .42)
        elif name == "neon":
            for i, tone in enumerate((0, 3, 7, 10, 12, 10, 7, 3)):
                play(lead, q + 2 * i + 1, solo(score.tonic + tone, tick * 2., "koto"), .15, -.44)
        for beat in range(4):
            p = q + beat * 4
            root = key - 24 + (7 if beat == 3 and bar % 2 else 0)
            if name in ("swiss", "kitchen"):
                if beat % 2:
                    play(rhythm, p, snare, .51)
                else:
                    play(rhythm, p, kick, .86)
                play(rhythm, p + 2, hat, .10, .34)
                play(bass, p, note(root + (7 if beat % 2 else 0), tick * 3.4, "bass"), .51)
                if name == "kitchen":
                    for i, tone in enumerate(chord):
                        play(bass, p + 2, solo(tone - 12, tick * 1.8, "brass"), .109, .46 * (i - 1))
                continue
            if name in ("dragon", "port", "jakarta"):
                if not bridge or beat % 2 == 0:
                    play(rhythm, p + (2 if beat == 1 else 0), kick, .68)
                if beat == 2 or (name == "jakarta" and beat == 3):
                    play(rhythm, p, snare, .44)
                play(rhythm, p + 2, hat if bridge else open_hat, .12, .41)
                play(bass, p, note(root, tick * (1.3 if beat % 2 else 3.2), "bass"), .41)
                if beat % 2:
                    play(bass, p + 2, note(root + 12, tick * 1.5, "bass"), .24)
                continue
            if name == "sakura":
                if not bridge or beat in (0, 2):
                    play(rhythm, p, kick, .39 if beat % 2 == 0 else .64)
                play(rhythm, p + 2, hat, .082, .36)
                play(bass, p + 2, note(root, tick * 1.75, "bass"), .34)
                if beat % 2:
                    harp = solo(chord[beat // 2] - 12, tick * 5., "koto")
                    play(bass, p, harp, .31, -.31)
                continue
            if name == "fuji":
                # A sparse half-time backbeat leaves space for the breath.
                if not bridge or beat in (0, 3):
                    play(rhythm, p, kick, .64)
                if beat == 2:
                    play(rhythm, p, snare, .39)
                play(rhythm, p + 2, hat if beat % 2 else open_hat, .095, .35)
                play(bass, p + 2, note(root, tick * 2.3, "bass"), .348)
                if beat == 0:
                    for k, midi in enumerate(chord):
                        play(bass, p, note(midi - 12, tick * 10., "chord"), .105, (k - 1) * .59)
                continue
            if name == "paris":
                # Alternating bass and accordion chords, with a swung backbeat.
                if beat % 2 == 0:
                    play(rhythm, p, kick, .77)
                    play(bass, p, note(key - 24 + (7 if beat else 0), tick * 3., "bass"), .49)
                else:
                    play(rhythm, p, snare, .39)
                    for midi in chord:
                        play(bass, p, solo(midi - 12, tick * 1.76, "reed"), .111, -.24)
            else:
                if not bridge or beat in (0, 3):
                    play(rhythm, p, kick, .87)
                if beat % 2:
                    play(rhythm, p, snare, .57)
            play(rhythm, p + 2, hat if bridge else open_hat, .13, .37)
            if not bridge:
                play(rhythm, p + (3 if beat % 2 else 0), hat, .1, -.4)
            if name == "paris":
                continue
            if name in ("neon", "monaco"):
                play(bass, p + 1, note(root + 12, tick * .97, "bass"), .18)
            play(bass, p + 2, note(root, tick * 1.9, "bass"), .44)
            if beat % 2 == 0:
                for k, midi in enumerate(chord):
                    play(bass, p + 1.8, note(midi - 12, tick * (3 if bridge else 2), "chord"),
                         .15, (k - 1) * .6)
            if name == "monaco" and beat % 2:
                for k, midi in enumerate(chord):
                    play(lead, p + 2, solo(midi - 12, tick * 1.38, "brass"), .115, (k - 1) * .49)
            if bar >= 8:
                midi = chord[(beat + bar) % 3]
                kind = "bell" if name != "bali" else "bronze"
                answer = note if kind == "bell" else solo
                play(lead, p + 1, answer(midi, tick * 3., kind), .15, -.48)
                play(lead, p + 3, answer(chord[(beat + bar + 1) % 3], tick * 2., kind), .12, .53)
        if bar % 8 == 7 and name not in ("sakura", "fuji"):
            for i in range(4):
                play(rhythm, q + 12 + i, snare, .21 + i * .11, i * .25 - .33)
        circuit_melody(name, score, play, tick, lead, bar, onsets, pitches)
    finish_song(name, tick, rhythm, bass, lead)


def effects():
    t = time(1.2)
    rubber = np.sin(TAU * 905 * t + 2.8 * np.sin(86*t) + np.cumsum(RNG.normal(0, 0.07, len(t))))
    rubber = rubber * 0.24 + noise(t, 1100, 5400) * 0.22 + noise(t, 380, 1450) * 0.30
    n = int(0.2 * SR)
    rubber[:n] = rubber[:n] * np.linspace(0, 1, n) + rubber[-n:] * np.linspace(1, 0, n)
    sample("slide", rubber[:-n])
    t = time(0.74)
    impact = noise(t, 100, 9400) * np.exp(-12 * t) * 0.45
    impact += noise(t, 48, 360) * np.exp(-8 * t)
    impact += np.sin(TAU * (59 * t - 4 * np.exp(-13*t))) * np.exp(-7 * t)
    for i in range(4):
        impact += np.roll(noise(t, 1800, 6700) * np.exp(-36 * t), (1+i*i) * 780) * 0.23
    sample("crash", np.tanh(impact))
    for name, notes in {"select": [65, 72], "tick": [69], "go": [76, 81, 88],
                        "finish": [67, 71, 74, 79, 83, 86, 91], "lap": [74, 81, 86]}.items():
        spacing = 0.038 if name == "select" else 0.075
        data = np.zeros(int(SR * (spacing * len(notes) + 0.45)))
        for i, key in enumerate(notes):
            bell = note(key, 0.20 if name == "select" else .42, "bell")
            p = round(i * spacing * SR)
            data[p:p+len(bell)] += bell
        sample(name, data)
    t = time(0.5)
    sample("splat", np.sin(TAU * (230*t - 11*np.exp(-28*t) + 1.7*np.sin(54*t))) * np.exp(-9*t))
    race_effects()


def race_effects():
    # An elastic take-off, a bassy suspension thump and two glassy gate notes.
    t = time(.67)
    lift = np.sin(TAU * (128*t + 274*t*t + .67*np.sin(t*34)))
    sample("spring", lift * np.exp(-6*t) * np.minimum(1, 240*t))
    t = time(.44)
    soft = np.sin(TAU * (55*t - 2.9*np.exp(-25*t)))
    texture = np.sin(TAU * 184*t) * np.sin(TAU * 267*t) * np.exp(-26*t)
    sample("landing", (soft*np.exp(-11*t) + .52*texture) * np.minimum(1, 500*t))
    t = time(.35)
    chime = np.sin(TAU*830.61*t) * np.exp(-17*t)
    chime += np.sin(TAU*1244.51*t) * np.exp(-16*t) * np.minimum(1, 37*t)
    sample("ring", chime * np.minimum(1, 500*t))
    t = time(.85)
    whistle = np.sin(TAU * (630*t - 360*t*t + .68*np.sin(t*38.0)))
    sample("drop", whistle * (np.sin(np.pi*t/.85)**2) * np.exp(-1.7*t))


@dataclass(frozen=True)
class Motor:
    cycles: int  # Full firing sequences per 1.5 s loop
    pulses: tuple[float, ...]  # Relative contribution from each exhaust pulse
    resonances: tuple[int, int, int]  # Exhaust, intake and mechanical body in Hz
    whine: tuple[int, float]  # Gear harmonic and level
    roughness: float


MOTORS = {
    # Smooth six with a turbo whistle, a syncopated triple and a raspy four.
    "grt": Motor(32, (1, .68, .86, .94, .7, .9), (127, 390, 900), (61, .10), .38),
    "sprint": Motor(46, (1, .57, .78), (182, 475, 1160), (23, .09), .84),
    "tofu": Motor(42, (1, .74, .96, .81), (112, 660, 1580), (35, .055), .58),
    # Bright twin, uneven V8 from one bank, then a high-revving flat six.
    "comet": Motor(52, (1, .9), (208, 558, 1310), (13, .21), .24),
    "bison": Motor(24, (1, .2, .24, .98, .22, .86, .91, .26), (72, 195, 525), (21, .04), 1.),
    "rocket": Motor(45, (1, .52, .95, .49, 1, .54), (178, 534, 1435), (37, .16), .4),
    # Flat-plane V8, hard-edged V6, cross-plane V8 and a loping oval racer.
    "papaya": Motor(39, (1, .84, .99, .78, .96, .83, .96, .8), (205, 812, 1900), (55, .19), .26),
    "zed": Motor(38, (1, .34, .88, .92, .45, .98), (154, 445, 1140), (23, .14), .75),
    "pony": Motor(28, (1, .36, .41, .91, .23, 1, .82, .33), (103, 301, 805), (28, .06), .81),
    "derby": Motor(33, (1, .88, .3, .37, .93, .32, .31, .93), (87, 515, 1530), (37, .13), .92),
    # Six-cylinder diesel, bubbly city four, burbling outboard and a blown V8.
    "winch": Motor(21, (1, .75, .94, .43, .7, .44), (85, 240, 680), (19, .075), 1.16),
    "pip": Motor(48, (1, .44, .67, .49), (138, 368, 853), (22, .16), .69),
    "skiff": Motor(57, (1, .51), (74, 238, 636), (11, .1), 1.29),
    "sting": Motor(31, (1, .61, .44, 1, .52, .81, .76, .41), (164, 331, 930), (52, .28), .58),
    # Rally six, screaming ten, turbo straight-six and lumpy wagon five.
    "rsr": Motor(43, (1, .56, .79, .38, .92, .37), (110, 412, 1740), (31, .25), .88),
    "bull": Motor(41, (1, .64, .82, .98, .75, .83, .77, .91, .8, .79), (271, 789, 2160), (67, .24), .29),
    "soup": Motor(36, (1, .84, .86, 1, .86, .83), (142, 315, 1270), (79, .26), .52),
    "brick": Motor(30, (1, .29, .75, .51, .67), (95, 461, 653), (17, .08), .80),
    # Moped, rattling shopping trolley, school diesel, hydraulic pump,
    # delivery van and powered swivel chair.
    "peel": Motor(94, (1.,), (253, 645, 1510), (11, .17), 1.39),
    "cart": Motor(68, (1, .3, .2), (397, 1107, 2210), (7, .11), 1.76),
    "bus": Motor(18, (1, .68, .49, .71, .26, .34), (62, 206, 434), (15, .13), 1.19),
    "fork": Motor(26, (1, .47, .51), (91, 245, 870), (41, .52), .94),
    "sundae": Motor(34, (1, .29, .81, .39), (116, 316, 926), (25, .14), .86),
    "chair": Motor(59, (1, .31), (202, 623, 1773), (14, .44), .99),
}


def engine(spec):
    """Excite damped exhaust resonances with a slightly uneven firing sequence."""
    rng = np.random.default_rng(4186 + spec.cycles)
    t = time(1.5) / 1.5
    n = len(t)
    # Circular filtering lets each pulse ring across the loop boundary.
    freq = np.fft.rfftfreq(n, 1 / SR)

    def resonance(hz, q):
        x = freq / hz
        return (1j * x / q) / (1 - x*x + 1j * x / q)

    strength = np.tile(spec.pulses, spec.cycles)
    pos = np.arange(len(strength)) / len(strength)
    jitter = rng.normal(0, .016 * spec.roughness, len(pos))
    jitter += .045 * np.sin(TAU * 7 * pos) + .052 * np.sin(TAU * 3 * pos)
    samples = np.rint((pos + jitter / len(pos)) * n).astype(int) % n
    strength *= 1 + rng.normal(0, .14 * spec.roughness, len(pos))
    pressure = np.fft.rfft(np.bincount(samples, weights=strength, minlength=n))
    pipe, intake, body = spec.resonances
    response = resonance(pipe, 2.3) + .47 * resonance(intake, 3.1) + .15 * resonance(body, 2.7)
    exhaust = np.fft.irfft(pressure * response)
    exhaust /= exhaust.std()
    # A quieter transmission tone and breath follow the combustion pulses.
    tooth, level = spec.whine
    phase = TAU * spec.cycles * tooth * t + .38 * np.sin(TAU * 7 * t)
    air = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * resonance(body, 1.4))
    air *= (.055 + .09 * spec.roughness) / air.std()
    signal = exhaust + level * np.sin(phase) + air * (.6 + .4 * np.abs(exhaust))
    signal = np.tanh(signal * (.56 + .19 * spec.roughness))
    # Leave room for the runtime pitch shift and remove DC. Rotate to a
    # quiet crossing so starting and repeating a loop are both click-free.
    band = (1 - np.exp(-(freq / 36)**2)) / (1 + (freq / 5100)**8)
    signal = np.fft.irfft(np.fft.rfft(signal) * band)
    seam = np.argmin(np.abs(signal) + np.abs(np.roll(signal, 1)))
    return np.roll(signal, -seam)


# A horn is a pair of vibrating reeds. Each car has its own interval, bend
# in semitones and sequence of (start, duration, MIDI pitch) blasts.
HORNS = {
    "grt":    (4,  .3, [(0, .14, 67), (.19, .32, 67)]),
    "sprint": (7, 1.5, [(0, .12, 72), (.15, .19, 76)]),
    "tofu":   (3, -3., [(0, .11, 70), (.16, .33, 65)]),
    "comet":  (12, .9, [(0, .12, 69), (.14, .12, 73), (.28, .24, 76)]),
    "bison":  (7, -.6, [(0, .65, 50)]),
    "rocket": (5, 2.1, [(0, .17, 74), (.2, .105, 69), (.34, .23, 74)]),
    "papaya": (7, -.2, [(0, .092, 73), (.113, .11, 73), (.277, .23, 80)]),
    "zed":    (4, .35, [(0, .105, 65), (.155, .41, 69)]),
    "pony":   (3, -.9, [(0, .30, 59), (.345, .177, 62)]),
    "derby":  (5, .4, [(0, .11, 64), (.145, .11, 67), (.29, .11, 64), (.44, .21, 71)]),
    "winch":  (7, -.2, [(0, .18, 52), (.226, .40, 47)]),
    "pip":    (12, -2.4, [(0, .109, 80), (.171, .105, 80)]),
    "skiff":  (5, -.7, [(0, .68, 44)]),
    "sting":  (4, 1.9, [(0, .27, 61), (.335, .26, 66)]),
    "rsr":    (7, -.9, [(0, .12, 63), (.156, .115, 63), (.312, .345, 70)]),
    "bull":   (4, 1.3, [(0, .23, 65), (.25, .11, 72), (.4, .25, 72)]),
    "soup":   (4, -1.3, [(0, .145, 77), (.171, .105, 75), (.331, .281, 73)]),
    "brick":  (7, -.5, [(0, .353, 58), (.461, .205, 51)]),
    "peel":   (12, 3.2, [(0, .163, 81), (.23, .17, 83), (.45, .117, 85)]),
    "cart":   (0, 0, [(0, .42, 88), (.215, .49, 96)]),
    "bus":    (5, .2, [(0, .26, 46), (.31, .395, 46)]),
    "fork":   (12, 0, [(0, .102, 79), (.22, .102, 79), (.44, .102, 79)]),
    "sundae": (0, 0, [(0, .18, 84), (.102, .17, 88), (.204, .17, 91),
                      (.305, .17, 88), (.41, .18, 86), (.527, .192, 84)]),
    "chair":  (3, -4.2, [(0, .11, 78), (.15, .115, 73), (.313, .36, 66)]),
}


def horn(interval, bend, blasts):
    length = max(start + duration for start, duration, _ in blasts)
    result = np.zeros(round(SR * (length + .08)))
    for start, duration, midi in blasts:
        t = time(duration)
        i = round(start * SR)
        if not interval:
            # A checkout bell and the ice cream van's wind-up jingle.
            result[i:i+len(t)] += solo(midi, duration, "ice") * np.exp(-3*t)
            continue
        pitch = midi + bend * (t / duration - np.exp(-65*t)) + .06 * np.sin(TAU * 11 * t)
        phase = TAU * np.cumsum(440 * 2 ** ((pitch - 69) / 12)) / SR
        voice = np.zeros_like(t)
        for ratio, strength in [(1., 1.), (2 ** (interval / 12) * 1.003, .63)]:
            reed = phase * ratio
            voice += strength * (np.sin(reed) + .46 * np.sin(2*reed + .4)
                                 + .34 * np.sin(3*reed) + .14 * np.sin(5*reed + .8))
        env = np.minimum(1., 110*t) * np.minimum(1., (duration - t) * 28)
        result[i:i+len(t)] += np.tanh(.88 * voice) * env * (1. + .28 * np.exp(-27*t))
    delay = round(.057 * SR)
    result[delay:] += result[:-delay] * .12
    return result


def vehicles():
    if __package__:
        from . import compose_cars7, compose_cars8
    else:
        import compose_cars7, compose_cars8

    (OUT / "vehicles").mkdir(parents=True, exist_ok=True)
    for model, spec in MOTORS.items():
        sample(f"vehicles/{model}_engine", engine(spec))
        sample(f"vehicles/{model}_horn", horn(*HORNS[model]))
    compose_cars7.render()
    compose_cars8.render()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--vehicles-only", action="store_true", help="Render only engines and horns")
    group.add_argument("--music-only", action="store_true", help="Render the menu, story and circuit music")
    group.add_argument("--story-only", action="store_true", help="Render only the eight Road Trip chapter themes")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if args.story_only:
        compose_trip.render(SR, drums, drum_skin, note, solo, place, finish_song)
        raise SystemExit
    if not args.vehicles_only:
        for track in HOOKS:
            music(track)
        for track, score in SCORES.items():
            circuit_music(track, score)
        compose_trip.render(SR, drums, drum_skin, note, solo, place, finish_song)
        if not args.music_only:
            effects()
    if not args.music_only:
        vehicles()
