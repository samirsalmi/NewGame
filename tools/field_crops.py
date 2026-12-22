"""Split each field picture into its plants, so only the plants sway in the wind.

The farm draws a field's soil flat in the ground (the empty field's top face, with
its earth sides left out), then the plants on top. This takes every grown field
picture in assets/farm/fields/ and keeps only its plants: anything above the
field's diamond, and inside the diamond whatever isn't the dark brown soil. The
result is fields/<name>_plants.png, framed exactly like the field picture.

Usage: python tools/field_crops.py
Needs: pip install pillow numpy
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
FIELDS = ROOT / "assets" / "farm" / "fields"
CENTRE = 174.0      # the diamond's corners, in the 256 px picture (see tools/cut_iso.py)
HALF_W = 110.0      # half the diamond's width
HALF_H = 110.0 * 0.56


def main():
    for path in sorted(FIELDS.glob("*.png")):
        if path.stem in ("empty", "seeds") or path.stem.endswith("_plants"):
            continue
        im = np.array(Image.open(path).convert("RGBA")).astype(np.float32)
        h, w = im.shape[:2]
        ys, xs = np.mgrid[0:h, 0:w]
        # inside the diamond's top face, or below its top edges (the earth sides)
        dx = np.abs(xs - w / 2.0) / HALF_W
        below_top_edges = (ys - (CENTRE - HALF_H)) >= HALF_H * dx * 1.0 - 2
        r, g, b = im[:, :, 0], im[:, :, 1], im[:, :, 2]
        mx = np.maximum(np.maximum(r, g), b)
        mn = np.minimum(np.minimum(r, g), b)
        sat = (mx - mn) / np.maximum(mx, 1)
        soil = (r >= g) & (g >= b - 6) & (mx < 205) & (sat > 0.12) & (sat < 0.66) & ~((g > r * 0.9) & (g > 90))
        soil |= (mx < 60)   # deep shadow in the furrows
        keep = ~(below_top_edges & soil)
        alpha = im[:, :, 3] * keep
        mask = Image.fromarray(alpha.astype(np.uint8)).filter(ImageFilter.MedianFilter(3))
        out = Image.fromarray(im.astype(np.uint8))
        out.putalpha(mask)
        out.save(FIELDS / f"{path.stem}_plants.png")
        print(path.stem)


if __name__ == "__main__":
    main()
