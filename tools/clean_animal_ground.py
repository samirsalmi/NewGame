"""Take the patch of ground painted under the farm animals out of their pictures.

The animal pictures came with a pale patch of grass under their feet. Starting from
the patch's bottom edge, this floods through grass-coloured pixels (pale green or
straw, never the animals' whites, browns or feet), then clears what it reached. The farm screen draws
its own soft shadow under each animal.

Usage: python tools/clean_animal_ground.py   (reads and writes assets/farm/animals)
"""
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
NAMES = ["chicken", "chicken_walk", "cow_stand", "cow_walk", "cow", "sheep", "pig"]


def clean(path):
    a = np.asarray(Image.open(path).convert("RGBA")).copy()
    alpha = a[:, :, 3].astype(int)
    rgb = a[:, :, :3].astype(int)
    value = rgb.max(axis=2)
    ys, xs = np.nonzero(alpha > 40)
    if len(ys) == 0:
        return 0
    top, bottom = ys.min(), ys.max()
    band = top + int((bottom - top) * 0.62)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    # the patch is pale and greenish or straw-coloured; the animals' whites, pinks,
    # browns and orange feet are not
    grassy = ((g - b) >= 22) & (g >= r - 25) & (value > 125)
    passable = (alpha > 0) & grassy
    passable[:band] = False
    seen = np.zeros_like(passable)
    q = deque()
    for y in range(bottom - 2, bottom + 1):
        for x in np.nonzero(passable[y])[0]:
            seen[y, x] = True
            q.append((y, x))
    for x in range(a.shape[1]):   # and from the patch's left and right ends
        for y in range(band, bottom + 1):
            if passable[y, x] and not seen[y, x] and (x == 0 or alpha[y, x - 1] < 30 or x == a.shape[1] - 1 or alpha[y, x + 1] < 30):
                seen[y, x] = True
                q.append((y, x))
    h, w = passable.shape
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and passable[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    # soft edge pixels next to what was cleared go too
    grown = seen.copy()
    grown[1:] |= seen[:-1]
    grown[:-1] |= seen[1:]
    grown[:, 1:] |= seen[:, :-1]
    grown[:, :-1] |= seen[:, 1:]
    edge = grown & ~seen & (alpha < 200) & (np.arange(h)[:, None] >= band)
    # what is left of the patch lies under the animal: in each column, below the
    # lowest dark outline (a hoof, a foot, the belly), or all of it where no outline is
    below = np.zeros_like(seen)
    lo = rgb.min(axis=2)
    sat = (value - lo) / np.maximum(value, 1)
    greenish = (g > r) & (g > b)
    # dark outlines, and strongly coloured parts like orange feet (but not green grass)
    dark = (alpha > 200) & ((value < 100) | ((sat > 0.40) & (value > 60) & ~greenish))
    for x in range(w):
        col = np.nonzero(dark[band:, x])[0]
        start = band + col.max() + 2 if len(col) else band + int((bottom - band) * 0.15)
        below[start:, x] = ~dark[start:, x]
    a[seen | edge | below, 3] = 0
    Image.fromarray(a).save(path)
    return int(seen.sum())


def main():
    for n in NAMES:
        p = ROOT / "assets" / "farm" / "animals" / f"{n}.png"
        if p.exists():
            print(n, clean(p), "pixels cleared")


if __name__ == "__main__":
    main()
