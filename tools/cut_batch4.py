"""Cuts the menu button, cutting board and panel frame out of the fourth juice
batch (assets/source_sheets/juice_batch4/menu_board_frame.jpg, a JPEG on flat
grey) into transparent PNGs in assets/ui/juice/.

The grey around each picture is found by flooding in from the crop's edge over
grey pixels (every picture has a dark outline, so the flood stops there). Grey
that is darker than the background becomes a soft brown shadow; the outline's
anti-aliased edge is un-blended from the grey. The frame is doubled in size and
its red side clips are cut out (the wood under them patched from just above),
so it stretches as a nine-patch; the clip is saved on its own.

    python3 tools/cut_batch4.py
"""
from collections import deque
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SHEET = ROOT / "assets/source_sheets/juice_batch4/menu_board_frame.jpg"
OUT = ROOT / "assets/ui/juice"
BG = 218
SHADOW = (74, 44, 26)
BOXES = {   # left, top, right, bottom in the sheet, with room for the shadow
    "button_menu": (85, 200, 385, 512),
    "station_board": (492, 210, 892, 512),
    "panel_frame": (945, 200, 1372, 512),
}


def greyish(p) -> bool:
    return max(p) - min(p) < 36 and max(p) > 130 and min(p) > 110


def cut(box, shadow = True) -> Image.Image:
    src = Image.open(SHEET).convert("RGB").crop(box)
    w, h = src.size
    px = src.load()
    bg = [[False] * h for _ in range(w)]
    todo = deque()
    for x in range(w):
        todo.extend([(x, 0), (x, h - 1)])
    for y in range(h):
        todo.extend([(0, y), (w - 1, y)])
    while todo:
        x, y = todo.popleft()
        if x < 0 or y < 0 or x >= w or y >= h or bg[x][y] or not greyish(px[x, y]):
            continue
        bg[x][y] = True
        todo.extend([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)])
    out = Image.new("RGBA", (w, h))
    o = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            if bg[x][y]:
                lum = (r + g + b) / 3.0
                a = max(0.0, min(1.0, (BG - 6 - lum) / BG * 2.6))
                o[x, y] = SHADOW + (int(a * 160) if shadow else 0,)
                continue
            edge = any(0 <= x + dx < w and 0 <= y + dy < h and bg[x + dx][y + dy]
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                # un-blend the grey that the anti-aliased edge picked up
                a = 0.7
                c = [max(0, min(255, int((v - (1 - a) * BG) / a))) for v in (r, g, b)]
                o[x, y] = tuple(c) + (int(a * 255),)
            else:
                o[x, y] = (r, g, b, 255)
    return out.crop(out.getbbox())


def frame(img: Image.Image) -> tuple[Image.Image, Image.Image]:
    """Removes the red clips from the frame's sides; returns (frame, clip)."""
    img = img.resize((img.width * 2, img.height * 2), Image.LANCZOS)
    w, h = img.size
    px = img.load()
    def red(p):
        return p[3] > 200 and p[0] > 170 and p[1] < 95 and p[2] < 95 and p[0] - p[1] > 100
    # rows holding red at the left edge band
    rows = [y for y in range(h) if any(red(px[x, y]) for x in range(0, 60))]
    top, bottom = min(rows) - 8, max(rows) + 8
    right = max(x for x in range(0, w // 3) for y in range(top, bottom) if red(px[x, y])) + 6
    clip = img.crop((0, top, right, bottom))
    # The side wood's grain runs up and down, so the row just above the clip,
    # repeated down over it, gives plain wood again.
    for xs in (range(0, right), range(w - right, w)):
        row = img.crop((xs.start, top - 3, xs.stop, top - 2))
        for y in range(top, bottom):
            img.paste(row, (xs.start, y))
    return img, clip


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    cut(BOXES["button_menu"]).save(OUT / "button_menu.png")
    cut(BOXES["station_board"]).save(OUT / "station_board.png")
    f, clip = frame(cut(BOXES["panel_frame"], shadow=False))
    f.save(OUT / "panel_frame.png")
    clip.save(OUT / "panel_clip.png")
    for name in ("button_menu", "station_board", "panel_frame", "panel_clip"):
        print(name, Image.open(OUT / f"{name}.png").size)


if __name__ == "__main__":
    main()
