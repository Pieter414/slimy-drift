"""Original commuter, tuner and prehistoric sounds. Run directly to rebuild this bank."""
import numpy as np

if __package__:
    from .compose import Motor, OUT, SR, TAU, engine, horn, noise, sample, time
else:
    from compose import Motor, OUT, SR, TAU, engine, horn, noise, sample, time


# VTEC four, two-rotor, boxer, turbo four, W16, V8 and two compact four-pots.
MOTORS = {
    "civic": Motor(49, (1, .53, .87, .67), (169, 655, 1880), (46, .15), .55),
    "rotary": Motor(91, (1, .92), (247, 940, 2040), (16, .37), .26),
    "rally": Motor(28, (1, .48, .97, .23), (72, 355, 845), (59, .23), 1.06),
    "evo": Motor(37, (1, .74, .59, .87), (94, 558, 1517), (54, .37), .91),
    "bug": Motor(25, (1, .91, .41, .85, .93, .51, .82, .72,
                      .98, .77, .91, .91, .56, .82, .71, .65), (132, 451, 1312), (57, .25), .43),
    "firenza": Motor(44, (1, .77, .95, .54, .9, .5, .88, .72), (295, 710, 1912), (49, .21), .39),
    "banso": Motor(29, (1, .31, .7, .92), (132, 350, 937), (31, .09), .94),
    "safari": Motor(37, (1, .74, .31, .8), (92, 373, 762), (28, .11), 1.07),
    # Single-cylinder trike, ambulance diesel, circulating pump, compressor.
    "bajaj": Motor(74, (1.,), (159, 557, 1741), (13, .27), 1.82),
    "medic": Motor(27, (1, .83, .64, .47, 1, .63), (98, 254, 765), (29, .12), 1.17),
    "loo": Motor(56, (1, .39, .46), (147, 806, 1580), (17, .42), 1.41),
    "fridge": Motor(75, (1, .94), (102, 202, 1137), (8, .51), .38),
    # Jakarta corridor turbo diesel, electric low-floor bus and angkot.
    "trans": Motor(16, (1, .85, .39, .72, .53, .39), (58, 158, 422), (35, .27), 1.45),
    "metro": Motor(40, (1., .99), (161, 331, 642), (18, 1.83), .04),
    "angkot": Motor(33, (1, .67, .92, .38), (116, 344, 839), (21, .16), 1.21),
    # Off-centre stone hubs. The extra impact sound is synthesized separately.
    "flint": Motor(12, (1, .2, .68, .29), (83, 278, 927), (14, .13), 1.77),
}

HORNS = {
    "civic":  (4, .11, [(0, .19, 73), (.234, .242, 73)]),
    "rotary": (7, 2.8, [(0, .203, 67), (.223, .153, 71), (.402, .213, 74)]),
    "rally":  (3, -.61, [(0, .402, 65), (.454, .125, 65)]),
    "evo":    (6, .22, [(0, .088, 71), (.128, .088, 71), (.272, .344, 71)]),
    "bug":    (5, -1.1, [(0, .619, 54)]),
    "firenza": (4, .16, [(0, .15, 77), (.213, .352, 74)]),
    "banso":  (2, -.54, [(0, .214, 69), (.327, .13, 71)]),
    "safari": (3, 2., [(0, .217, 68), (.253, .135, 61)]),
    "bajaj":  (9, -3., [(0, .137, 83), (.159, .247, 79), (.456, .13, 83)]),
    "medic":  (12, 0, [(0, .145, 80), (.145, .17, 74), (.315, .145, 80), (.46, .19, 74)]),
    "fridge": (0, 0, [(0, .224, 91), (.309, .226, 90)]),
    "trans":  (7, .31, [(0, .121, 59), (.128, .118, 62), (.262, .128, 66),
                         (.404, .09, 64), (.498, .208, 62)]),
    "metro":  (0, 0, [(0, .32, 87), (.178, .294, 82), (.359, .341, 79)]),
    "angkot": (4, .22, [(0, .086, 70), (.11, .075, 72), (.222, .105, 70), (.395, .184, 67)]),
}


def rolling_stone():
    """Staggered hoofbeats ring across the seam of a 1.5-second loop."""
    signal = .35 * engine(MOTORS["flint"])
    t = time(.25)
    rng = np.random.default_rng(706)
    for j in range(8):
        w = TAU * (121 + rng.normal() * 17) * t
        step = np.minimum(1., t * 700.) * np.exp(-41*t)
        thump = (np.sin(w) + .33 * np.sin(2.51*w)) * step
        thump += .29 * noise(t, 800, 2700, rng) * step**2
        k = round(SR*(j*1.5/8 + (.04 if j % 2 else 0)))
        signal[(np.arange(len(t)) + k) % len(signal)] += thump
    return np.tanh(signal * 2.3)


def stone_whistle():
    # Breath through a hollow horn, with a pitch that overshoots then droops.
    t = time(.69)
    hz = 154 + 75*np.exp(-10*t) - 84*np.exp(-47*t) + 5*np.sin(TAU*7*t)
    w = TAU * np.cumsum(hz) / SR
    air = noise(t, 280, 1250, np.random.default_rng(800))
    return (np.sin(w) + .78*np.sin(2*w) + .1*air) * np.minimum(1., 87*t) * np.minimum(1., 6*(.69-t))


def bubbles():
    t = time(.72)
    rng = np.random.default_rng(315)
    out = .13 * noise(t, 190, 1500, rng) * np.sin(np.pi*t/.72)**2
    for offset, pitch in [(0., 548), (.09, 299), (.125, 420), (.28, 790), (.413, 525), (.457, 260)]:
        u = np.maximum(0., t-offset)
        out += np.minimum(1., 700*u) * np.sin(TAU * pitch * (u + 5*u*u)) * np.exp(-37*u)
    return out


def render():
    (OUT / "vehicles").mkdir(parents=True, exist_ok=True)
    specials = {"flint": stone_whistle, "loo": bubbles}
    for key, motor in MOTORS.items():
        loop = rolling_stone() if key == "flint" else engine(motor)
        # Start the loop on a quiet, level crossing even for the pure EV tone.
        seam = np.argmin(np.abs(loop - np.roll(loop, 1)) + .02 * np.abs(loop))
        sample(f"vehicles/{key}_engine", np.roll(loop, -seam))
        call = specials[key]() if key in specials else horn(*HORNS[key])
        sample(f"vehicles/{key}_horn", call)


if __name__ == "__main__":
    render()
