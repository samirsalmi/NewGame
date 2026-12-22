"""Turn a restaurant's renovation pictures into game states, and find what each step changes.

The artist makes one finished picture of the restaurant (1), then edited copies,
each with one thing taken away (2, 3, ...), down to the dirtiest room (N). Put
them in assets/source_sheets/renovations/<restaurant id>/ as 1.jpg ... N.jpg
(png and webp work too). This writes, in assets/world/<restaurant id>/:

    state_00.jpg ... state_<N-1>.jpg   the room from dirtiest (00) to finished
    icon_<k>.png                        what step k brings, cut from its picture

and data/renovation_<restaurant id>.json: {"size": [w, h], "steps": [{"box": [x0, y0, x1, y1]}, ...]}

Step k goes from state k-1 to state k; its box is where the two pictures differ,
as fractions of the picture, so the game puts the task icon there and pops that
part in. Small changes elsewhere (image tools redraw a little) are ignored.

Usage: python tools/renovation_diff.py algiers_cafe
Needs: pip install pillow numpy
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
WIDTH = 720           # states are stored this wide
SMALL = 180           # width used to compare pictures
THRESHOLD = 38        # how much a pixel must change to count
ICON = 160


def load_pictures(folder):
    pics = []
    for p in sorted(folder.iterdir(), key=lambda p: (len(p.stem), p.stem)):
        if p.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp") and p.stem.isdigit():
            pics.append(Image.open(p).convert("RGB"))
    return pics


def changed_box(a, b):
    """Box (fractions) around where b differs from a, ignoring scattered noise."""
    h = round(SMALL * a.height / a.width)
    sa = np.asarray(a.resize((SMALL, h), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.2)), np.int16)
    sb = np.asarray(b.resize((SMALL, h), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.2)), np.int16)
    diff = np.abs(sa - sb).max(axis=2)
    mask = diff > THRESHOLD
    # keep pixels with enough changed neighbours (drops speckle from re-rendering)
    m = mask.astype(np.int16)
    near = sum(np.roll(np.roll(m, dy, 0), dx, 1) for dy in (-2, -1, 0, 1, 2) for dx in (-2, -1, 0, 1, 2))
    mask &= near >= 9
    ys, xs = np.nonzero(mask)
    if len(xs) < 6:
        return [0.4, 0.4, 0.6, 0.6], 0.0
    x0, x1 = np.percentile(xs, [2, 98])
    y0, y1 = np.percentile(ys, [2, 98])
    pad = 3
    box = [max(0, x0 - pad) / SMALL, max(0, y0 - pad) / h, min(SMALL, x1 + pad) / SMALL, min(h, y1 + pad) / h]
    return [round(v, 4) for v in box], float(mask.mean())


def main():
    rid = sys.argv[1]
    src = ROOT / "assets" / "source_sheets" / "renovations" / rid
    dest = ROOT / "assets" / "world" / rid
    pics = load_pictures(src)
    if len(pics) < 2:
        sys.exit(f"{src}: needs at least 2 numbered pictures")
    base = pics[0].size
    pics = [p.resize(base, Image.LANCZOS) if p.size != base else p for p in pics]
    states = list(reversed(pics))     # dirtiest first
    dest.mkdir(parents=True, exist_ok=True)
    for old in dest.glob("state_*.jpg"):
        old.unlink()
    for old in dest.glob("icon_*.png"):
        old.unlink()
    h = round(WIDTH * base[1] / base[0])
    for k, pic in enumerate(states):
        pic.resize((WIDTH, h), Image.LANCZOS).save(dest / f"state_{k:02d}.jpg", quality=88)
    steps = []
    for k in range(1, len(states)):
        box, share = changed_box(states[k - 1], states[k])
        # the icon: what the step brings, cut from the new picture (square around the box)
        w, hh = states[k].size
        cx, cy = (box[0] + box[2]) / 2 * w, (box[1] + box[3]) / 2 * hh
        side = max((box[2] - box[0]) * w, (box[3] - box[1]) * hh, w * 0.12)
        side = min(side, w)
        crop = states[k].crop((int(cx - side / 2), int(cy - side / 2), int(cx + side / 2), int(cy + side / 2)))
        crop.resize((ICON, ICON), Image.LANCZOS).save(dest / f"icon_{k:02d}.png")
        steps.append({"box": box, "changed": round(share, 4)})
        print(f"step {k:2d}: box {box} changed {share:.1%}")
    (ROOT / "data" / f"renovation_{rid}.json").write_text(json.dumps({"size": [WIDTH, h], "steps": steps}, indent=1))
    print(f"{rid}: {len(states)} states, {len(steps)} steps -> {dest}")


if __name__ == "__main__":
    main()
