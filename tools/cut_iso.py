"""Cut the isometric farm sheets so every ground tile, field and building lines up.

Each sheet in assets/source_sheets/farm_iso/ is a 6 x 4 grid on plain white. For
"iso" sheets every piece stands on a ground diamond (a tile, a field or a
building's base). This finds that diamond in each piece (its widest row is the
left and right corners) and frames the piece so the diamond is ART_DIAMOND of the
canvas wide with its corners ART_CENTRE down the canvas, the numbers the farm
screen draws with. "plain" sheets (animals, things to clear, goods) are framed
like any sprite, standing on the bottom.

Usage: python tools/cut_iso.py
Needs: pip install pillow numpy
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cut_sheet  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "source_sheets" / "farm_iso"
OUT = ROOT / "assets" / "farm"
ART_DIAMOND = 220 / 256
ART_CENTRE = 174 / 256

SHEETS = {
    "ground.jpg": ("iso", 256, [
        "ground/grass_1", "ground/grass_2", "ground/grass_3", "ground/grass_4", "ground/grass_flowers", "ground/grass_clover",
        "ground/path", "ground/path_pebbles", "ground/soil", "ground/sand", "ground/water", "ground/water_lily",
        "ground/edge_dirt_tl", "ground/edge_dirt_tr", "ground/edge_water_tl", "ground/edge_water_tr", "ground/grass_dark", "ground/fog",
        "plain:ground/fence_dr", "plain:ground/fence_dl", "plain:ground/fence_corner", "plain:ground/gate", "plain:ground/bridge", "plain:ground/sign_lock"]),
    "fields.jpg": ("iso", 256, [
        "fields/empty", "fields/seeds", "fields/wheat_sprout", "fields/wheat_ripe", "fields/corn_sprout", "fields/corn_ripe",
        "fields/carrot_sprout", "fields/carrot_ripe", "fields/tomato_sprout", "fields/tomato_ripe", "fields/coffee_sprout", "fields/coffee_ripe",
        "fields/apple_young", "fields/apple_ripe", "fields/orange_young", "fields/orange_ripe", "fields/strawberry_sprout", "fields/strawberry_ripe",
        "fields/sunflower_sprout", "fields/sunflower_ripe", "plain:tools/watering_can", "plain:tools/sickle", "plain:tools/seed_bag", "plain:tools/harvest_basket"]),
    "buildings.jpg": ("iso", 512, [
        "build/barn", "build/farmhouse", "build/coop", "build/cow_barn", "build/sheep_pen", "build/pig_pen",
        "build/feed_mill", "build/windmill", "build/dairy", "build/bakery", "build/sugar_mill", "build/juice_press",
        "build/fish_pond", "build/beehive", "build/order_board", "build/market_stall", "build/well", "build/greenhouse",
        "build/barn_2", "build/coop_2", "build/cow_barn_2", "build/feed_mill_2", "build/bakery_2", "build/dairy_2"]),
    "animals_goods.jpg": ("plain", 256, [
        "animals/chicken", "animals/chicken_walk", "animals/cow_stand", "animals/cow_walk", "animals/sheep", "animals/pig",
        "clear/tree_big", "clear/tree_small", "clear/bush", "clear/rock_big", "clear/rock_small", "clear/stump",
        "goods/chicken_feed", "goods/cow_feed", "goods/egg_basket", "goods/milk", "goods/wool", "goods/bread",
        "goods/cheese", "goods/butter", "goods/sugar", "goods/apple_juice", "goods/honey", "goods/crate"]),
}


def diamond(crop):
    """(corner row, centre x, width) of the piece's ground diamond."""
    a = crop[:, :, 3] > 40
    widths = []
    for y in range(a.shape[0]):
        xs = np.nonzero(a[y])[0]
        widths.append((xs.max() - xs.min() + 1, xs.min(), xs.max()) if len(xs) else (0, 0, 0))
    w = max(v[0] for v in widths)
    for y, (rw, x0, x1) in enumerate(widths):
        if rw >= 0.985 * w:
            return y, (x0 + x1) / 2.0, w
    return a.shape[0] // 2, a.shape[1] / 2.0, w


def frame_iso(crop, size):
    row, cx, w = diamond(crop)
    scale = size * ART_DIAMOND / w
    h, wid = crop.shape[:2]
    im = Image.fromarray(crop).resize((max(1, round(wid * scale)), max(1, round(h * scale))), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    x = round(size / 2 - cx * scale)
    y = round(size * ART_CENTRE - row * scale)
    canvas.alpha_composite(im, (max(0, x), max(0, y)), (max(0, -x), max(0, -y)))
    top_face = 2 * row / w      # how tall the diamond is for its width
    return canvas, y < 0, top_face


def frame_plain(crop, size):
    h, w = crop.shape[:2]
    scale = size * 0.86 / max(h, w)
    im = Image.fromarray(crop).resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(im, ((size - im.width) // 2, size - im.height - round(size * 0.04)))
    return canvas


def main():
    for name, (kind, size, dests) in SHEETS.items():
        im = cut_sheet.load_rgba(SRC / name)
        cells = cut_sheet.cells_from_sheet(im, 6, 4)
        ratios = []
        for crop, dest in zip(cells, dests):
            if crop is None:
                print(f"{name}: empty cell for {dest}")
                continue
            plain = kind == "plain" or dest.startswith("plain:")
            dest = dest.removeprefix("plain:")
            path = OUT / f"{dest}.png"
            path.parent.mkdir(parents=True, exist_ok=True)
            if plain:
                if name == "ground.jpg":   # fences and the bridge: the white between rails goes too
                    rgb = crop[:, :, :3].astype(np.int16)
                    white = (rgb.min(axis=2) > 228) & (rgb.max(axis=2) - rgb.min(axis=2) < 18)
                    crop = crop.copy()
                    crop[white, 3] = 0
                frame_plain(crop, 256).save(path)
            else:
                canvas, clipped, ratio = frame_iso(crop, size)
                canvas.save(path)
                if dest.startswith("ground/grass") or dest.startswith("ground/path") or dest.startswith("fields/empty"):
                    ratios.append(ratio)
                if clipped:
                    print(f"  {dest}: top cut off")
        if ratios:
            print(f"{name}: ground diamonds are {np.median(ratios):.2f} as tall as wide")
        print(f"{name}: done")


if __name__ == "__main__":
    main()
