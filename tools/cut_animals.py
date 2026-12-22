"""Cuts the hens and cows sheet (4 x 4 on white) into 256 px sprites, feet at the bottom.

Rows: hens (stand, walk, walk, peck / sit, stand, walk, walk), cows (stand, walk, walk,
eat / lie, stand, walk, walk). The white around each animal goes by a flood from the
cell's edge through near-white pixels, so the white inside the outlines stays."""
import sys
from collections import deque
from PIL import Image, ImageFilter

SRC = sys.argv[1] if len(sys.argv) > 1 else "assets/source_sheets/animals/hens_cows.jpg"
OUT = "assets/farm/animals/"
NAMES = [["hen_stand", "hen_walk_1", "hen_walk_2", "hen_peck"],
         ["hen_sit", "hen_stand_2", "hen_walk_3", "hen_walk_4"],
         ["cow_stand", "cow_walk_1", "cow_walk_2", "cow_eat"],
         ["cow_lie", "cow_stand_2", "cow_walk_3", "cow_walk_4"]]
SIDE = 256
FOOT_MARGIN = 6


def white(p):
    return min(p) >= 228 and max(p) - min(p) <= 16


def paper(p):
    return min(p) >= 247 and max(p) - min(p) <= 6


def cut(cell):
    w, h = cell.size
    px = cell.load()
    outside = [[False] * w for _ in range(h)]
    q = deque()
    for x in range(w):
        q.append((x, 0)); q.append((x, h - 1))
    for y in range(h):
        q.append((0, y)); q.append((w - 1, y))
    while q:
        x, y = q.popleft()
        if outside[y][x] or not white(px[x, y]):
            continue
        outside[y][x] = True
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and not outside[ny][nx]:
                q.append((nx, ny))
    # paper showing through closed gaps (between legs): pure white pockets inside
    seen = [[False] * w for _ in range(h)]
    for y0 in range(h):
        for x0 in range(w):
            if outside[y0][x0] or seen[y0][x0] or not paper(px[x0, y0]):
                continue
            comp = []
            q = deque([(x0, y0)])
            seen[y0][x0] = True
            while q:
                x, y = q.popleft()
                comp.append((x, y))
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny][nx] and not outside[ny][nx] and white(px[nx, ny]):
                        seen[ny][nx] = True
                        q.append((nx, ny))
            if len(comp) >= 25:
                for x, y in comp:
                    outside[y][x] = True
    mask = Image.new("L", (w, h), 0)
    m = mask.load()
    for y in range(h):
        for x in range(w):
            if not outside[y][x]:
                m[x, y] = 255
    # keep the biggest piece only (specks of the sheet go)
    mask = mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    # soft edge: the light fringe along the outline fades
    soft = mask.filter(ImageFilter.GaussianBlur(0.8))
    out = cell.convert("RGBA")
    out.putalpha(soft)
    return out


def main():
    sheet = Image.open(SRC).convert("RGB")
    cw, ch = sheet.width // 4, sheet.height // 4
    pieces = {}
    for r in range(4):
        for c in range(4):
            cell = sheet.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch))
            sprite = cut(cell)
            box = sprite.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
            pieces[NAMES[r][c]] = sprite.crop(box)
    for kind in ("hen", "cow"):
        mine = {n: p for n, p in pieces.items() if n.startswith(kind)}
        biggest = max(max(p.width, p.height) for p in mine.values())
        scale = (SIDE - 16) / biggest
        for name, p in mine.items():
            p = p.resize((round(p.width * scale), round(p.height * scale)), Image.LANCZOS)
            canvas = Image.new("RGBA", (SIDE, SIDE), (0, 0, 0, 0))
            canvas.alpha_composite(p, ((SIDE - p.width) // 2, SIDE - FOOT_MARGIN - p.height))
            canvas.save(OUT + name + ".png")
            print(name, p.size)


main()
