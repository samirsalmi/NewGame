"""Cut the isometric market sheets the same way as the farm's (see cut_iso.py).

Sheets in assets/source_sheets/market_iso/, on plain white:
- stalls.jpg: 4 x 4, plain stalls in rows 1-2, grand ones in rows 3-4, each on a
  cobble diamond (fruit, vegetables, butcher, dairy / grocer, fish, café, bakery).
- decor.jpg: 4 x 4, four ground tiles, then fountain, lamp, bunting, lanterns,
  flower box, bench, olive tree, fruit cart, signpost, fish arch, crates, pigeons.
- houses.jpg: four houses on diamond bases in the top half, eight shoppers below,
  each twice (two walking poses), in two rows of eight.
Pieces on a diamond are framed so the diamond is ART_DIAMOND wide with its corners
ART_CENTRE down, like the farm art; the rest stand on the bottom of their canvas.

Usage: python tools/cut_market.py
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cut_sheet  # noqa: E402
import cut_iso  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "source_sheets" / "market_iso"
OUT = ROOT / "assets" / "market" / "iso"

KINDS = ["fruit_stall", "vegetable_stall", "butcher", "dairy", "grocer", "fishmonger", "cafe", "bakery"]


def diamond_low(crop):
    """Like cut_iso.diamond, but looks for the widest row in the lower part only, so an
    awning or roof wider than the base doesn't count."""
    a = crop[:, :, 3] > 40
    h = a.shape[0]
    start = int(h * 0.45)
    best = (0, h // 2, crop.shape[1] / 2.0)
    for y in range(start, h):
        xs = np.nonzero(a[y])[0]
        if len(xs):
            w = xs.max() - xs.min() + 1
            if w > best[0] * 1.0:
                best = (w, y, (xs.min() + xs.max()) / 2.0)
    w = best[0]
    for y in range(start, h):   # the first row that is (nearly) that wide: the side corners
        xs = np.nonzero(a[y])[0]
        if len(xs) and xs.max() - xs.min() + 1 >= 0.985 * w:
            return y, (xs.min() + xs.max()) / 2.0, w
    return best[1], best[2], w


def frame_iso(crop, size):
    row, cx, w = diamond_low(crop)
    scale = size * cut_iso.ART_DIAMOND / w
    h, wid = crop.shape[:2]
    im = Image.fromarray(crop).resize((max(1, round(wid * scale)), max(1, round(h * scale))), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    x = round(size / 2 - cx * scale)
    y = round(size * cut_iso.ART_CENTRE - row * scale)
    canvas.alpha_composite(im, (max(0, x), max(0, y)), (max(0, -x), max(0, -y)))
    if y < 0:
        print("   top cut off", file=sys.stderr)
    return canvas


def save(img, name):
    path = OUT / f"{name}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)


def main():
    im = cut_sheet.load_rgba(SRC / "stalls.jpg")
    cells = cut_sheet.cells_from_sheet(im, 4, 4)
    for i, crop in enumerate(cells):
        if crop is None:
            continue
        kind = KINDS[i % 8]
        grade = 1 if i < 8 else 2
        save(frame_iso(crop, 512), f"stall_{kind}_{grade}")
    im = cut_sheet.load_rgba(SRC / "decor.jpg")
    cells = cut_sheet.cells_from_sheet(im, 4, 4)
    names = ["tile_cobble", "tile_mosaic", "tile_dirt", "tile_rubble", "fountain", "lamp", "bunting", "lanterns",
             "flowers", "bench", "olive", "fruit_cart", "signpost", "fish_arch", "crates", "pigeons"]
    for crop, name in zip(cells, names):
        if crop is None:
            continue
        if name.startswith("tile_"):
            save(cut_iso.frame_iso(crop, 256)[0], name)
        elif name == "fountain":
            save(cut_iso.frame_plain(crop, 512), name)
        else:
            save(cut_iso.frame_plain(crop, 256), name)
    im = cut_sheet.load_rgba(SRC / "houses.jpg")
    h = im.shape[0]
    split = 690   # the empty row between the houses and the shoppers
    houses = cut_sheet.cells_from_sheet(im[:split], 2, 2)
    for i, crop in enumerate(houses):
        if crop is not None:
            save(frame_iso(crop, 512), f"house_{i + 1}")
    people = cut_sheet.cells_from_sheet(im[split:], 8, 2)
    for i, crop in enumerate(people):
        if crop is not None:
            save(cut_iso.frame_plain(crop, 256), f"shopper_{i // 2 + 1}_{i % 2 + 1}")
    print("market sheets cut")


if __name__ == "__main__":
    main()
