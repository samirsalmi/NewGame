"""Cut the crop buildings sheet (3 x 3 on white, one building per crop, each on its own
ground tile) into 512 px farm building pictures framed like the others: the ground
diamond ART_DIAMOND wide with its side corners ART_CENTRE down.

Order: carrot, apple, corn / wheat, tomato, coffee / strawberry, orange, sunflower.
Usage: python tools/cut_crop_buildings.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import cut_sheet  # noqa: E402
import cut_market  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "source_sheets" / "farm_crops" / "crop_buildings.jpg"
OUT = ROOT / "assets" / "farm" / "build"
CROPS = ["carrot", "apple", "corn", "wheat", "tomato", "coffee", "strawberry", "orange", "sunflower"]


def clear_paper(img, least=60):
    """Takes out pure white paper showing through gaps (between the coffee shed's rafters):
    patches of plain white of at least `least` pixels become see-through."""
    from collections import deque
    px = img.load()
    w, h = img.size

    def paper(p):
        return p[3] > 0 and min(p[:3]) >= 244 and max(p[:3]) - min(p[:3]) <= 10

    seen = set()
    clear = set()
    for y0 in range(h):
        for x0 in range(w):
            if (x0, y0) in seen or not paper(px[x0, y0]):
                continue
            comp = []
            q = deque([(x0, y0)])
            seen.add((x0, y0))
            while q:
                x, y = q.popleft()
                comp.append((x, y))
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h and (nx, ny) not in seen and paper(px[nx, ny]):
                        seen.add((nx, ny))
                        q.append((nx, ny))
            if len(comp) >= least:
                clear.update(comp)
    rim = set()
    for x, y in clear:   # and a pixel round each, the paper's soft edge
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h:
                rim.add((nx, ny))
    for x, y in clear | rim:
        r, g, b, _ = px[x, y]
        px[x, y] = (r, g, b, 0)
    return img


def main():
    im = cut_sheet.load_rgba(SRC)
    cells = cut_sheet.cells_from_sheet(im, 3, 3)
    for crop, cell in zip(CROPS, cells):
        if cell is None:
            print("missing", crop)
            continue
        pic = cut_market.frame_iso(cell, 512)
        if crop == "coffee":
            pic = clear_paper(pic)
        pic.save(OUT / f"crop_{crop}.png")
        print("cut", crop)


if __name__ == "__main__":
    main()
