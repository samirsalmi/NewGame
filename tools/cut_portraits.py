"""Cuts a sheet of customer portraits into round pictures for the order cards.

    python tools/cut_portraits.py assets/source_sheets/customers_24.jpg 6 4

Optional extra arguments nudge one portrait's crop down by a share of its size,
for a tall hat or hair bun that would push the face low.

The sheet is a grid (columns x rows) of head-and-shoulders portraits on a
transparent or white background (white joined to each cell's edge is cleared,
so white clothes stay). Each one is cropped to a square around the
person, masked to a circle and saved as assets/customers/guest_<n>.png
(512 x 512), numbered left to right, top to bottom. The whole figure, trimmed
and on a transparent background, is also saved as guest_<n>_full.png (512 tall)
for the big portrait on the order cards.
"""
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SIDE = 512
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "customers")


def person_box(cell):
    """Bounding box of the person: opaque pixels that are not near-white."""
    rgba = cell.convert("RGBA")
    alpha = rgba.getchannel("A").point(lambda v: 255 if v > 40 else 0)
    white = Image.new("RGB", cell.size, (255, 255, 255))
    diff = ImageChops.difference(rgba.convert("RGB"), white).convert("L").point(lambda v: 255 if v > 24 else 0)
    mask = ImageChops.multiply(alpha, diff)
    return mask.getbbox()


def clear_white_backdrop(cell):
    """Makes the white backdrop transparent: only near-white pixels joined to
    the cell's edge, so white shirts and the whites of eyes stay."""
    rgba = cell.convert("RGBA")
    if rgba.getchannel("A").getextrema()[0] < 255:
        return rgba  # already transparent
    diff = ImageChops.difference(rgba.convert("RGB"), Image.new("RGB", rgba.size, (255, 255, 255))).convert("L")
    marks = diff.point(lambda v: 255 if v <= 30 else 0)
    w, h = marks.size
    for x in range(w):
        for y in (0, h - 1):
            if marks.getpixel((x, y)) == 255:
                ImageDraw.floodfill(marks, (x, y), 128)
    for y in range(h):
        for x in (0, w - 1):
            if marks.getpixel((x, y)) == 255:
                ImageDraw.floodfill(marks, (x, y), 128)
    alpha = marks.point(lambda v: 0 if v == 128 else 255).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    rgba.putalpha(alpha)
    return rgba


def drop_stray_lines(figure):
    """Remove thin grid lines from the sheet that sit above the person's head."""
    alpha = figure.getchannel("A")
    w, h = figure.size
    counts = [sum(1 for x in range(w) if alpha.getpixel((x, y)) > 40) for y in range(min(h, 80))]
    start = 0
    for y in range(len(counts) - 8):
        if all(c > 3 for c in counts[y:y + 8]):
            start = y
            break
    return figure.crop((0, start, w, h)) if start else figure


def main():
    sheet_path, cols, rows = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    nudges = {int(a.split(":")[0]): float(a.split(":")[1]) for a in sys.argv[4:]}
    sheet = Image.open(sheet_path).convert("RGBA")
    os.makedirs(OUT, exist_ok=True)
    cw, ch = sheet.width / cols, sheet.height / rows
    n = 0
    for r in range(rows):
        for c in range(cols):
            n += 1
            box = (int(c * cw), int(r * ch), int((c + 1) * cw), int((r + 1) * ch))
            cell = clear_white_backdrop(sheet.crop(box))
            bb = person_box(cell) or (0, 0, cell.width, cell.height)
            # A square as wide as the person, from just above their head
            side = min(bb[2] - bb[0], cell.height - bb[1] + 4, cell.width)
            side = int(side * 0.98)
            cx = (bb[0] + bb[2]) / 2
            left = int(max(0, min(cell.width - side, cx - side / 2)))
            top = int(max(0, bb[1] - side * 0.04 + side * nudges.get(n, 0.0)))
            square = Image.new("RGBA", (side, side), (255, 255, 255, 0))
            square.alpha_composite(cell.crop((left, top, left + side, min(cell.height, top + side))), (0, 0))
            square = square.resize((SIDE, SIDE), Image.LANCZOS)
            # Soft background inside the circle, then the person on top
            back = Image.new("RGBA", (SIDE, SIDE), (226, 238, 244, 255))
            back.alpha_composite(square)
            mask = Image.new("L", (SIDE * 4, SIDE * 4), 0)
            ImageDraw.Draw(mask).ellipse((0, 0, SIDE * 4 - 1, SIDE * 4 - 1), fill=255)
            mask = mask.resize((SIDE, SIDE), Image.LANCZOS)
            back.putalpha(mask)
            back.save(os.path.join(OUT, "guest_%d.png" % n))
            # Whole figure, trimmed, transparent around it
            figure = cell.crop((bb[0], bb[1], bb[2], cell.height))
            figure = drop_stray_lines(figure)
            scale = 512 / figure.height
            figure = figure.resize((max(1, int(figure.width * scale)), 512), Image.LANCZOS)
            figure.save(os.path.join(OUT, "guest_%d_full.png" % n))
    print("wrote", n, "portraits to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
