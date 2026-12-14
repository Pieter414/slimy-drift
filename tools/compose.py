"""Render the original Slimmy Drift sound bank. Requires NumPy, SciPy and ffmpeg."""
import argparse
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from subprocess import run
import wave

import numpy as np
from scipy.signal import butter, sosfilt

OUT = Path(__file__).resolve().parents[1] / "client/audio"
SR = 32000
TAU = 2 * np.pi
RNG = np.random.default_rng(4186)


def time(seconds):
    return np.arange(round(seconds * SR)) / SR


def noise(t, low, high):
    filt = butter(3, [low, high], fs=SR, btype="bandpass", output="sos")
    y = sosfilt(filt, RNG.normal(size=len(t)))
    return y / max(0.0001, np.std(y))


def pcm(y, level=0.91):
    y = y - y.mean(axis=0)
    return np.int16(y * (32767 * level / np.max(np.abs(y)))).tobytes()


def sample(name, y):
    with wave.open(str(OUT / (name + ".wav")), "wb") as w:
        w.setparams((1, 2, SR, 0, "NONE", "NONE"))
        w.writeframes(pcm(y))


def drums():
    t = time(0.32)
    kick = np.sin(TAU * (52 * t - 1.5 * np.exp(-110 * t))) * np.exp(-14 * t)
    kick += 0.13 * noise(t, 2200, 6400) * np.exp(-185 * t)
    snare = np.sin(TAU * 182 * t) * np.exp(-22 * t) * 0.6
    snare += noise(t, 450, 8500) * np.exp(-16 * t) * 0.52
    snare += np.roll(noise(t, 800, 5500) * np.exp(-63 * t), int(SR * 0.022)) * 0.5
    hat = noise(t, 6900, 13500)
    return kick, snare, hat * np.exp(-64 * t), hat * np.exp(-15 * t)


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

    def pitch(degree):
        return root + SCALE[degree % 7] + degree // 7 * 12

    def play(bus, beat, y, gain, pan=0.0):
        start = round(beat * tick * SR) % total
        n = min(total - start, len(y))
        stereo = y[:, None] * gain * np.sqrt([1 - pan, 1 + pan])
        bus[start:start+n] += stereo[:n]
        if n < len(y):
            bus[:len(y) - n] += stereo[n:]

    for bar in range(bars):
        q = bar * 16
        root_degree = [0, 5, 2, 6, 0, 3, 5, 6, 5, 6, 0, 2, 3, 2, 5, 4][bar % 16]
        chord = [pitch(root_degree + d) for d in (0, 2, 4)]
        breakdown = bars > 16 and 16 <= bar < 20
        for b in range(4):
            p = q + 4 * b
            if not breakdown or b in [0, 3]:
                play(rhythm, p, kick, 0.86)
            if b % 2:
                play(rhythm, p, snare, 0.59)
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
                kind = "bell" if name == "menu" or breakdown else "lead"
                play(lead, q + onset, note(pitch(degree) + 12, dur, kind), 0.37, 0.06)
                if bar >= 22 and j % 3 != 1:
                    play(lead, q + onset, note(pitch(degree + 2) + 12, dur, kind), 0.17, -0.3)

    echo = np.roll(lead[:, ::-1], round(tick * 3 * SR), axis=0) * 0.24
    echo += np.roll(lead, round(tick * 6 * SR), axis=0) * 0.12
    pump = 1 - 0.46 * np.exp(-12 * (np.arange(total) / SR % (tick * 4)))
    mix = np.tanh(1.2 * (rhythm + (synth + lead + echo) * pump[:, None]))
    run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR),
         "-ac", "2", "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", "4",
         str(OUT / (name + ".ogg"))], input=pcm(mix), check=True)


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
}


def horn(interval, bend, blasts):
    length = max(start + duration for start, duration, _ in blasts)
    result = np.zeros(round(SR * (length + .08)))
    for start, duration, midi in blasts:
        t = time(duration)
        pitch = midi + bend * (t / duration - np.exp(-65*t)) + .06 * np.sin(TAU * 11 * t)
        phase = TAU * np.cumsum(440 * 2 ** ((pitch - 69) / 12)) / SR
        voice = np.zeros_like(t)
        for ratio, strength in [(1., 1.), (2 ** (interval / 12) * 1.003, .63)]:
            reed = phase * ratio
            voice += strength * (np.sin(reed) + .46 * np.sin(2*reed + .4)
                                 + .34 * np.sin(3*reed) + .14 * np.sin(5*reed + .8))
        env = np.minimum(1., 110*t) * np.minimum(1., (duration - t) * 28)
        i = round(start * SR)
        result[i:i+len(t)] += np.tanh(.88 * voice) * env * (1. + .28 * np.exp(-27*t))
    delay = round(.057 * SR)
    result[delay:] += result[:-delay] * .12
    return result


def vehicles():
    (OUT / "vehicles").mkdir(parents=True, exist_ok=True)
    for model, spec in MOTORS.items():
        sample(f"vehicles/{model}_engine", engine(spec))
        sample(f"vehicles/{model}_horn", horn(*HORNS[model]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--vehicles-only", action="store_true", help="Render only engines and horns")
    OUT.mkdir(parents=True, exist_ok=True)
    if not parser.parse_args().vehicles_only:
        for track in HOOKS:
            music(track)
        effects()
    vehicles()
