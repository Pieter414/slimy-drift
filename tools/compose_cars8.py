"""Original 0.8 motors, bells and horns. Run this file to rebuild just these rides."""
import numpy as np

if __package__:
    from .compose import Motor, OUT, SR, TAU, engine, horn, noise, sample, time
else:
    from compose import Motor, OUT, SR, TAU, engine, horn, noise, sample, time


# Firing strength, exhaust resonances and transmission harmonics per model.
MOTORS = {
    "avanzo": Motor(36, (1., .58, .41, .71), (144, 414, 1048), (32, .16), .8),
    "xania": Motor(51, (1., .47, .88), (212, 523, 1451), (17, .22), .77),
    "innoy": Motor(25, (1., .91, .48, .54), (121, 282, 744), (51, .23), 1.15),
    "paje": Motor(32, (1., .82, .51, .27), (85, 241, 978), (45, .28), 1.36),
    "fort": Motor(26, (1., .39, .96, .71), (103, 329, 831), (47, .32), 1.24),
    "brio": Motor(55, (1., .67, .68, .54), (245, 786, 1877), (24, .22), .43),
    "panther": Motor(22, (1., .93, .31, .62), (69, 181, 568), (13, .08), 1.68),
    "oleng": Motor(15, (1., .46, .73, .36, .88, .31), (66, 149, 390), (69, .19), 1.91),
    "odong": Motor(63, (1., .18, .49), (213, 443, 1314), (14, .39), 1.48),
    "becak": Motor(83, (1.,), (273, 730, 1690), (9, .23), 1.84),
    "cyber": Motor(58, (1., .997), (127, 329, 722), (11, .88), .027),
    "egg": Motor(53, (1., .9, .78, .74, .96, .88, .97, .85), (328, 886, 2211), (46, .27), .24),
    "rice": Motor(23, (1., .8, .7, .69, .79, .96, .8, .55, .76, .85, .84, .91),
                  (99, 350, 870), (24, .068), .19),
    "rover": Motor(24, (1., .83, .96, .39, .42), (91, 249, 734), (29, .19), 1.28),
    "fit": Motor(48, (1., .29, .87, .51), (159, 606, 1707), (42, .17), .71),
    "plow": Motor(19, (1., .48, .19), (79, 211, 542), (18, .28), 1.98),
    "digger": Motor(18, (1., .59, .91, .2), (61, 297, 518), (25, .64), 1.26),
    "coffin": Motor(18, (1., .28, .39, .72, .29, .55, .68, .79), (90, 192, 590), (18, .26), 1.33),
    "desk": Motor(77, (1., .61), (273, 621, 1111), (19, .33), .22),
}

HORNS = {
    "avanzo": (3, .46, [(0, .146, 69), (.225, .293, 70)]),
    "xania": (5, -.23, [(0, .107, 75), (.15, .107, 75), (.291, .249, 73)]),
    "innoy": (4, 1.46, [(0, .457, 63), (.501, .135, 68)]),
    "paje": (6, .21, [(0, .318, 58), (.363, .317, 63)]),
    "fort": (7, -.7, [(0, .12, 61), (.156, .403, 59)]),
    "brio": (12, -1.54, [(0, .08, 80), (.13, .235, 78), (.394, .092, 80)]),
    "panther": (4, -.81, [(0, .542, 56)]),
    # Air horns play five short notes over a low sustained pedal.
    "oleng": (7, .37, [(0, .703, 41), (0, .114, 65), (.121, .108, 62),
                       (.243, .112, 67), (.364, .112, 65), (.49, .201, 69)]),
    "odong": (0, 0, [(0, .231, 88), (.1, .181, 86), (.196, .21, 83),
                     (.308, .192, 79), (.415, .196, 83), (.51, .188, 91)]),
    "egg": (5, 1.33, [(0., .196, 74), (.212, .221, 78), (.467, .231, 75)]),
    "rice": (3, -.13, [(0., .275, 59), (.347, .264, 59)]),
    "rover": (4, .32, [(0., .25, 54), (.277, .249, 61), (.562, .137, 54)]),
    "fit": (9, 1.05, [(0., .095, 71), (.229, .312, 76)]),
    "plow": (5, -4.9, [(0., .351, 60), (.404, .306, 55)]),
    "digger": (12, .6, [(0., .123, 76), (.178, .116, 76), (.376, .296, 71)]),
    "carpet": (0, 0, [(0., .265, 79), (.084, .25, 84), (.164, .34, 87),
                      (.245, .34, 91), (.325, .367, 94)]),
}


def tapestry():
    """Beat two slightly detuned drones under a cyclical rush of air."""
    t = time(1.5) / 1.5
    gust = .34 + .15 * np.sin(3*TAU*t)
    air = noise(t, 170, 975, np.random.default_rng(817))
    # Crossfade the noise at both ends. All oscillator phases close naturally.
    air = air * np.sin(np.pi*t)**2 + np.roll(air, SR//2) * np.cos(np.pi*t)**2
    out = gust * air
    for cycles, gain in [(173, .61), (175, .36), (259, .53), (348, .35), (698, .11)]:
        out += np.sin(cycles*TAU*t + .21*np.cos(7*TAU*t)) * gain
    return np.tanh(.79 * out)


def rattle(motor, taps, hz, mix):
    """Roll bicycle pawls and train carriages across the sample boundary."""
    buf = engine(motor)
    u = time(.064)
    rng = np.random.default_rng(taps)
    for k in range(taps):
        impact = noise(u, hz, 4*hz, rng) * np.exp(-134*u) * np.minimum(1., 1900*u)
        i = round((k + .114 * (k % 2)) * len(buf) / taps)
        buf[(np.arange(len(u)) + i) % len(buf)] += impact * mix
    return np.tanh(buf)


def bell(deep=False):
    """A brass bicycle double-ring or the single, much lower, funeral toll."""
    t = time(.775)
    buf = np.zeros_like(t)
    for delay, pitch in ([(.0, 176)] if deep else [(.0, 1241), (.152, 1285)]):
        u = np.maximum(0., t - delay)
        for multiple, amp in [(1., .81), (2.03, .49), (2.51, .34), (3.97, .199), (5.27, .11)]:
            phase = TAU*pitch*multiple*u
            buf += (np.sin(phase) * amp * np.exp(-(2.85 if deep else 6.5)*multiple*u)
                    * np.minimum(1., 970*u))
    return buf * np.minimum(1., (.775 - t) * 25)


def beep(desk=False):
    """Modem chirp for the desk, smooth falling two-tone for the pickup."""
    buf = np.zeros(round(.68 * SR))
    for onset, hz, duration in ([(0., 820, .088), (.13, 1640, .092), (.27, 1093, .262)]
                                if desk else [(0., 638, .32), (.173, 957, .307), (.328, 426, .34)]):
        t = time(duration)
        i = round(onset * SR)
        wave = np.sin(TAU*hz*t) if desk else np.sin(TAU*hz*(t - .18*t*t))
        envelope = np.minimum(1., 132*t) * np.minimum(1., 21*(duration - t))
        buf[i:i+len(t)] += np.tanh(wave * (3.3 if desk else 1.03)) * envelope
    return buf


def foley():
    """Give the slime a two-syllable yelp and the wheel rims a metallic rasp."""
    rng = np.random.default_rng(884)
    t = time(.644)
    # A breathy pitch scoop followed by a wobbling, descending vowel.
    freq = np.interp(t, [0, .048, .112, .159, .207, .36, .57, .644],
                     [367, 736, 654, 527, 878, 748, 382, 235])
    freq *= 1 + .047 * np.sin(TAU * (9.2*t + 4.3*t*t))
    phase = TAU * np.cumsum(freq) / SR + .039 * noise(t, 9, 180, rng)
    yelp = .15 * noise(t, 450, 2900, rng)
    for n in range(1, 8):
        # Emphasize two vowel formants as harmonics pass through them.
        energy = .53/n + .58*np.exp(-((n*freq - 1170)/423)**2)
        energy += .24*np.exp(-((n*freq - 2290)/331)**2)
        yelp += energy * np.sin(phase*n)
    amp = np.interp(t, [0, .024, .11, .145, .18, .314, .565, .644],
                    [0, .68, .59, .18, 1., .96, .64, 0.])
    sample("scream", np.tanh(.91*yelp) * amp)

    t = time(.362)
    grit = .41 * noise(t, 700, 4950, rng) + .28 * noise(t, 220, 980, rng)
    for hz in (473, 813, 1436, 2361, 3020):
        flutter = np.cumsum(rng.normal(0, .066, len(t)))
        grit += .19 * np.sin(TAU*hz*t + flutter)
    chatter = np.clip(.54 + .24*noise(t, 11, 96, rng), 0., 1.)
    amp = np.minimum(1., 142*t) * np.minimum(1., 19*(.362-t))
    sample("scrape", np.tanh(grit) * chatter * amp)


def render():
    (OUT / "vehicles").mkdir(parents=True, exist_ok=True)
    foley()
    loops = {"carpet": tapestry(), "odong": rattle(MOTORS["odong"], 9, 840, .54),
             "becak": rattle(MOTORS["becak"], 36, 1450, .68)}
    calls = {"becak": bell(), "coffin": bell(True), "desk": beep(True), "cyber": beep()}
    for key in [*MOTORS, "carpet"]:
        loop = loops[key] if key in loops else engine(MOTORS[key])
        seam = np.argmin(np.abs(loop - np.roll(loop, 1)) + .021 * np.abs(loop))
        sample(f"vehicles/{key}_engine", np.roll(loop, -seam))
        sample(f"vehicles/{key}_horn", calls[key] if key in calls else horn(*HORNS[key]))


if __name__ == "__main__":
    render()
