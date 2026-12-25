"""Bake original tileable linear PBR data maps (NumPy and Pillow, offline only)."""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "client/render/maps"


def surface(name, size, seed):
    rng = np.random.default_rng(seed)
    # Each independent band wraps on both axes. The central differences also
    # wrap, so the filtered highlights stay continuous at texture boundaries.
    frequency = np.fft.fftfreq(size)
    radius = frequency[:, None] ** 2 + frequency[None, :] ** 2

    def noise(cutoff):
        spectrum = np.fft.fft2(rng.standard_normal((size, size)))
        height = np.fft.ifft2(spectrum * np.exp(-radius / cutoff ** 2)).real
        return (height - height.mean()) / height.std()

    fine = noise(.34)
    mid = noise(.13)
    wide = noise(.031)
    if name == "asphalt":
        gravel = np.clip(mid + fine * .48, -.82, .92)
        height = .9 * gravel + .33 * fine + .42 * wide
        roughness = .50 - .12 * gravel + .08 * fine + .10 * wide + .065 * noise(.009)
    else:
        height = .58 * mid + .44 * fine + .30 * wide
        roughness = .50 + .105 * fine + .074 * mid + .04 * wide
    x, y = [(np.roll(height, 1, i) - np.roll(height, -1, i)) * .5 for i in (1, 0)]
    length = np.sqrt(x * x + y * y + 1.)
    # A ridge can hide the sky from the bottom of a crevice. Estimate the
    # steepest horizon in eight directions and store the visible fraction
    # in alpha. This costs no extra sampler or per-frame texture lookup.
    occlusion = np.zeros_like(height)
    for v, u in ((0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1)):
        slope = np.zeros_like(height)
        for step in (1, 2, 4, 8):
            other = np.roll(height, (step * v, step * u), axis=(0, 1))
            slope = np.maximum(slope, (other - height) / (step * np.hypot(v, u)))
        occlusion += slope * slope / (1. + slope * slope)
    visibility = 1. - occlusion / 8.
    rgba = np.stack([.5 + x / length * .5, .5 + y / length * .5, roughness, visibility], axis=-1)
    Image.fromarray(np.clip(np.rint(rgba * 255), 0, 255).astype(np.uint8)).save(OUT / (name + ".png"))


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    surface("grain", 256, 791)
    surface("asphalt", 512, 529)
