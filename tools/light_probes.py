"""Generate the game's original linear HDR light probes. Requires NumPy.

Latitude-longitude RGBE, north at the top, local sun facing the center.
The sky shader places the sun on the circuit's bearing and tints each
panorama. These are lighting assets, not background images of a real place.
"""
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[1] / "client/render/sky"
W, H = 512, 256
Y, X = np.mgrid[:H, :W]
AZ = ((X + .5) / W - .5) * np.pi * 2
ALT = (.5 - (Y + .5) / H) * np.pi
UP = np.sin(ALT)
EAST = np.cos(ALT) * np.sin(AZ)
NORTH = np.cos(ALT) * np.cos(AZ)


def tint(intensity, rgb):
    return np.asarray(intensity)[..., None] * np.array(rgb)


def haze(center, width):
    return np.exp(-np.square((ALT - center) / width))


def sky(kind):
    # Preserve the distinct horizon silhouettes of the daytime and night
    # circuits. The lower hemisphere represents indirect light from terrain.
    night = kind in ("city", "moon", "space")
    city = kind == "city"
    lava = kind == "lava"
    rng = np.random.default_rng(2618)
    spot = np.clip(UP * np.sin(.33) + NORTH * np.cos(.33), 0., 1.)
    brightness = .32 if night else .65 if lava else 1.
    light = tint(.36 + .76 * haze(0., .65), (.65, .79, 1.))
    light += tint(spot ** 9 * .84, (1., .8, .49))

    # Soft bands and detached cloud fragments. The azimuth signal repeats
    # perfectly at the seam and dies off towards the pole.
    layers = np.zeros_like(ALT)
    for octave in range(6):
        k = 2 ** octave
        for _ in range(5):
            shift, phase = rng.uniform(0., 2 * np.pi, 2)
            layers += np.sin(k * (2 * np.cos(AZ + shift) + 11 * ALT) + phase) * .57 ** octave
    cloud = np.clip(.53 * layers - .18, 0., 1.) * haze(.38, .42)
    if kind != "space":
        light += tint(cloud * (.32 + spot ** 3), (1., .97, .85))
    light *= brightness
    light += tint((spot ** 320 * 4 + spot ** 1400 * 18) * brightness,
                  (.54, .75, 1.) if night else (1., .88, .65))

    if kind == "space":
        plane = EAST * .57 + UP * .60 + NORTH * .28
        nebula = np.exp(-np.square(plane / .18)) * (1. + .19 * layers)
        light = light * .24 + tint(nebula, (.29, .18, .58))
        light += tint((rng.random(X.shape) ** 1400) * 7, (.72, .88, 1.))
        return light

    ground = tint(.085 + .24 * haze(0., .11), (.88, .74, .68)) * brightness
    ridge = .06 + .048 * np.sin(6 * AZ + .5) + .034 * np.cos(17 * AZ) + .015 * np.cos(63 * AZ)
    if city:
        index = X // 8
        ridge = .04 + rng.uniform(.02, .30, W // 8)[index]
        windows = (X % 8 > 0) & (X % 2 == 1) & (Y % 3 == 0) & (ALT > 0.)
        gold = rng.random(X.shape)
        ground += tint(windows * (gold > .81), (3., 1.38, .43))
        ground += tint(windows * (gold < .18), (.25, 1.41, 3.))
        for i, color in [(35, (.1, .97, 1.)), (148, (1., .06, .5)), (338, (1., .25, .03)), (452, (.18, .45, 1.))]:
            ground += tint((abs(X - i) < 2) * haze(.05, .17) * 5., color)
    elif lava:
        ground += tint(haze(-.055 + .021 * layers, .052) * 2.6, (1., .095, .014))
        light += tint(haze(.13, .14) * 1.38, (1., .16, .025))
    return np.where((ALT < ridge)[..., None], ground, light)


def studio():
    # Broad softboxes and warm side kickers for cars on the turntable.
    light = tint(.11 + .21 * np.clip(UP, 0., 1.), (.83, .9, 1.))
    for angle, level, width, height, power, color in [
        (.5, .65, .54, .12, 4.4, (1., .92, .82)), (2., .15, .09, .54, 3.4, (.55, .73, 1.)),
        (-1.8, .32, .15, .64, 3., (1., .71, .66)), (-.36, .14, .21, .4, 1.3, (.83, .89, 1.)),
        (2.6, .95, .42, .32, 2., (1., .97, .94))
    ]:
        distance = np.maximum(np.abs(AZ - angle) / width, np.abs(ALT - level) / height)
        light += tint(power * np.clip(6. - 5. * distance, 0., 1.), color)
    return light


def write_hdr(name, light):
    # Radiance RGBE. The flat interleaved form is valid without scanline RLE.
    mantissa, exponent = np.frexp(light.max(axis=2))
    rgb = np.floor(light * (mantissa * 256 / light.max(axis=2))[..., None])
    rgbe = np.dstack([rgb, 128 + exponent]).astype(np.uint8)
    with (OUT / (name + ".hdr")).open("wb") as stream:
        stream.write(f"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y {H} +X {W}\n".encode())
        stream.write(rgbe.tobytes())


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for profile in ["day", "moon", "lava", "city", "space"]:
        write_hdr(profile, sky(profile))
    write_hdr("studio", studio())
