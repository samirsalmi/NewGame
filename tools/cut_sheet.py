"""Cut AI-generated sprite sheets into separate, evenly framed game sprites.

Every sheet in assets/source_sheets/ has a manifest next to it with the same
name and a .json extension. The manifest says how the sheet is laid out and
where each cell goes:

    {
      "grid": [4, 4],                      # columns, rows
      "items": [                           # left to right, top to bottom
        {"dest": "items/fruit/t3_apple.png"},
        {"dest": "items/vegetables/t2_carrot.png"},
        null,                              # empty cell, or one to skip
        ...
      ]
    }

Optional: "cell": 256 at the top makes smaller sprites (the default is 512),
and "cell" on one item overrides it for that item.

Optional per item: "align": "bottom" (stand on a shared baseline, for crop
growth stages) and "group": "<name>" (items in a group share one scale, so
growth stages or tiers keep their relative size).

Usage:
    python tools/cut_sheet.py                     # every manifest
    python tools/cut_sheet.py assets/source_sheets/fruit_veg_1.json

Sheets may have a transparent background or a plain light one (white, cream,
light grey): a plain background is removed from the edges inwards, so white
highlights inside an item are kept.

Needs: pip install pillow numpy (opencv-python-headless makes it faster and
joins stray specks to their item; without it each grid cell is cut on its own)
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

try:
    import cv2
except ImportError:      # no OpenCV: slower pure numpy fallbacks below
    cv2 = None

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
SHEETS = ASSETS / "source_sheets"
CELL = 512      # output canvas, px
FILL = 0.86     # longest side of the item fills this share of the canvas
BG_TOL = 28     # how far a pixel may be from the background colour and still count as background


def load_rgba(path):
    im = np.array(Image.open(path).convert("RGBA"))
    alpha = im[:, :, 3]
    if (alpha < 250).mean() > 0.05:          # already has a transparent background
        return im
    return remove_plain_background(im)


def remove_plain_background(im):
    """Flood-fill the background from the sheet's border and make it transparent."""
    rgb = im[:, :, :3].astype(np.int16)
    h, w = rgb.shape[:2]
    border = np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]])
    bg = np.median(border, axis=0)
    near = (np.abs(rgb - bg).max(axis=2) <= BG_TOL).astype(np.uint8)
    # keep only background that touches the border (flood fill through "near" pixels)
    if cv2 is not None:
        n, lab = cv2.connectedComponents(near, connectivity=4)
        edge_labels = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
        bgmask = np.isin(lab, list(edge_labels))
    else:
        bgmask = _flood_from_border(near.astype(bool))
    alpha = np.where(bgmask, 0, 255).astype(np.uint8)
    # soften the cut edge by one pixel
    if cv2 is not None:
        alpha = cv2.GaussianBlur(alpha, (3, 3), 0)
    else:
        alpha = np.array(Image.fromarray(alpha).filter(ImageFilter.GaussianBlur(0.8)))
    alpha[bgmask & (alpha < 128)] = 0
    out = im.copy()
    out[:, :, 3] = alpha
    return out


def _flood_from_border(near):
    """Pixels of `near` joined to the image border through `near` (4-neighbours)."""
    seen = np.zeros_like(near)
    seen[0], seen[-1], seen[:, 0], seen[:, -1] = near[0], near[-1], near[:, 0], near[:, -1]
    while True:
        grown = seen.copy()
        grown[1:] |= seen[:-1]
        grown[:-1] |= seen[1:]
        grown[:, 1:] |= seen[:, :-1]
        grown[:, :-1] |= seen[:, 1:]
        grown &= near
        if (grown == seen).all():
            return seen
        seen = grown


def _cells_by_grid(im, cols, rows):
    """Without OpenCV: each grid cell's visible pixels, cropped to their box."""
    h, w = im.shape[:2]
    out = []
    for r in range(rows):
        for c in range(cols):
            x0, x1 = round(c * w / cols), round((c + 1) * w / cols)
            y0, y1 = round(r * h / rows), round((r + 1) * h / rows)
            cell = im[y0:y1, x0:x1]
            ys, xs = np.nonzero(cell[:, :, 3] > 8)
            if len(xs) < 30:
                out.append(None)
                continue
            out.append(cell[ys.min():ys.max() + 1, xs.min():xs.max() + 1].copy())
    return out


def cells_from_sheet(im, cols, rows):
    """Group the sheet's pixels into cells by where each blob's centre falls."""
    if cv2 is None:
        return _cells_by_grid(im, cols, rows)
    h, w = im.shape[:2]
    mask = (im[:, :, 3] > 8).astype(np.uint8)
    # join nearby specks (steam, sparkles, crumbs) to their object before grouping
    joined = cv2.dilate(mask, np.ones((9, 9), np.uint8))
    n, lab, stats, cents = cv2.connectedComponentsWithStats(joined, 8)
    cw, ch = w / cols, h / rows
    count = cols * rows

    def cell_of(i):
        cx, cy = cents[i]
        return min(rows - 1, int(cy // ch)) * cols + min(cols - 1, int(cx // cw))

    boxes = [None] * count
    for i in range(1, n):
        x, y, bw, bh, area = stats[i]
        if area < 30:
            continue
        c = cell_of(i)
        b = (x, y, x + bw, y + bh)
        o = boxes[c]
        boxes[c] = b if o is None else (min(o[0], b[0]), min(o[1], b[1]), max(o[2], b[2]), max(o[3], b[3]))
    out = []
    for c, b in enumerate(boxes):
        if b is None:
            out.append(None)
            continue
        x0, y0, x1, y1 = b
        crop = im[y0:y1, x0:x1].copy()
        sub = lab[y0:y1, x0:x1]
        keep = np.zeros(sub.shape, bool)
        for i in np.unique(sub):
            if i and cell_of(i) == c:
                keep |= sub == i
        crop[~keep] = 0
        out.append(crop)
    return out


def frame(crop, scale, align_bottom=False, baseline=None, cell=CELL):
    h, w = crop.shape[:2]
    nw, nh = max(1, round(w * scale)), max(1, round(h * scale))
    img = Image.fromarray(crop).resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    x = (CELL - nw) // 2
    y = baseline - nh if align_bottom else (CELL - nh) // 2
    canvas.alpha_composite(img, (x, y))
    if cell != CELL:
        canvas = canvas.resize((cell, cell), Image.LANCZOS)
    return canvas


def cut(manifest_path):
    manifest_path = Path(manifest_path)
    spec = json.loads(manifest_path.read_text())
    sheet = next((manifest_path.with_suffix(e) for e in (".png", ".jpg", ".jpeg", ".webp")
                  if manifest_path.with_suffix(e).exists()), None)
    if sheet is None:
        sys.exit(f"{manifest_path.name}: no sheet image with the same name next to it")
    cols, rows = spec.get("grid", [4, 4])
    crops = cells_from_sheet(load_rgba(sheet), cols, rows)
    items = spec["items"]

    # shared scale per group: the largest item in the group fills the canvas
    group_scale = {}
    for item, crop in zip(items, crops):
        if item and crop is not None and item.get("group"):
            g = item["group"]
            group_scale[g] = min(group_scale.get(g, 1e9), CELL * FILL / max(crop.shape[:2]))
    baseline = round(CELL * (1 + FILL) / 2)

    written, missing = [], []
    for idx, (item, crop) in enumerate(zip(items, crops)):
        if not item:
            continue
        if crop is None:
            missing.append(f"cell {idx + 1}: {item['dest']}")
            continue
        scale = group_scale.get(item.get("group"), CELL * FILL / max(crop.shape[:2]))
        img = frame(crop, scale, item.get("align") == "bottom", baseline, int(item.get("cell", spec.get("cell", CELL))))
        dest = ASSETS / item["dest"]
        dest.parent.mkdir(parents=True, exist_ok=True)
        img.save(dest)
        written.append(item["dest"])
    print(f"{manifest_path.name}: {len(written)} sprites written" + (f", {len(missing)} empty cells: {missing}" if missing else ""))
    return written


def main():
    paths = sys.argv[1:] or sorted(str(p) for p in SHEETS.glob("*.json"))
    for p in paths:
        cut(p)


if __name__ == "__main__":
    main()
