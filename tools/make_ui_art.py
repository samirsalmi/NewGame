"""Draws the UI kit art (buttons, panels, tiles, icons) into assets/ui/.
The background, assets/ui/backdrop_village.jpg, is painted art and is left alone.

Everything is rendered at 4x and scaled down, so edges are smooth. Run from the
project folder:  python tools/make_ui_art.py
Needs Pillow and numpy.

Each nine-patch PNG gets an entry in scripts/ui_art.gd with its texture margins
(where it may stretch) and its shadow padding (how far the art reaches outside
the control). scripts/ui_kit.gd uses those.
"""
import json
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SS = 4  # supersampling
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "ui")
MANIFEST = {}


def hex_rgba(value, alpha=255):
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16), alpha)


def vgradient(w, h, stops):
    """RGBA image w x h with a vertical gradient. stops: [(t, '#rrggbb' or rgba)]."""
    t = np.linspace(0.0, 1.0, h)
    cols = []
    for k in range(4):
        xs = [s[0] for s in stops]
        ys = [(hex_rgba(s[1]) if isinstance(s[1], str) else s[1])[k] for s in stops]
        cols.append(np.interp(t, xs, ys))
    arr = np.stack(cols, axis=1)[:, None, :].repeat(w, axis=1)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def rgradient(size, centre, radius, inner, outer):
    """Radial gradient from inner colour at centre to outer colour at radius."""
    w, h = size
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.clip(np.hypot(xx - centre[0], yy - centre[1]) / radius, 0, 1)[..., None]
    a = np.array(hex_rgba(inner) if isinstance(inner, str) else inner, float)
    b = np.array(hex_rgba(outer) if isinstance(outer, str) else outer, float)
    return Image.fromarray((a + (b - a) * d).astype(np.uint8), "RGBA")


def rrect_mask(size, box, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius, fill=255)
    return m


def paste_masked(canvas, layer, mask):
    canvas.alpha_composite(Image.composite(layer, Image.new("RGBA", layer.size, (0, 0, 0, 0)), mask))


def finish(img, name, margins, pad):
    """Scale down, save, and note its nine-patch margins (in final pixels)."""
    final = img.resize((img.width // SS, img.height // SS), Image.LANCZOS)
    final.save(os.path.join(OUT, name + ".png"))
    MANIFEST[name] = {"margins": margins, "pad": pad, "size": [final.width, final.height]}


def glossy(name, w, h, r, top, bottom, lip_colour, outline, lip=10, pad=14, gloss=0.38, pressed=False):
    """A raised, lit button or pill: gradient face, darker lip, gloss band, soft shadow."""
    S = SS
    W, H, P, R = w * S, h * S, pad * S, r * S
    shift = (lip - 3) * S if pressed else 0
    lip_px = (3 if pressed else lip) * S
    canvas = Image.new("RGBA", (W + 2 * P, H + 2 * P), (0, 0, 0, 0))
    x0, y0 = P, P + shift
    x1, y1 = P + W - 1, P + H - 1
    # Shadow
    sh = rrect_mask(canvas.size, (x0, y0 + 6 * S, x1, y1 + 6 * S), R)
    sh = sh.filter(ImageFilter.GaussianBlur(7 * S))
    shadow = Image.new("RGBA", canvas.size, (58, 20, 50, 0))
    shadow.putalpha(sh.point(lambda v: int(v * 0.42)))
    canvas.alpha_composite(shadow)
    # Outline + lip (whole shape)
    whole = rrect_mask(canvas.size, (x0, y0, x1, y1), R)
    paste_masked(canvas, Image.new("RGBA", canvas.size, hex_rgba(outline)), whole)
    o = 3 * S
    lipm = rrect_mask(canvas.size, (x0 + o, y0 + o, x1 - o, y1 - o), R - o)
    paste_masked(canvas, Image.new("RGBA", canvas.size, hex_rgba(lip_colour)), lipm)
    # Face
    fy1 = y1 - o - lip_px
    face_mask = rrect_mask(canvas.size, (x0 + o, y0 + o, x1 - o, fy1), R - o)
    face = vgradient(canvas.width, canvas.height, [(0, top), ((y0 + o) / canvas.height, top),
                                                   (fy1 / canvas.height, bottom), (1, bottom)])
    paste_masked(canvas, face, face_mask)
    # Gloss band on the upper part of the face
    gh = int((fy1 - y0) * 0.48)
    gloss_mask = rrect_mask(canvas.size, (x0 + o + 5 * S, y0 + o + 3 * S, x1 - o - 5 * S, y0 + o + gh), R - o - 4 * S)
    fade = vgradient(canvas.width, canvas.height, [(0, (255, 255, 255, int(255 * gloss))),
                                                   ((y0 + o) / canvas.height, (255, 255, 255, int(255 * gloss))),
                                                   ((y0 + o + gh) / canvas.height, (255, 255, 255, int(255 * gloss * 0.15))),
                                                   (1, (255, 255, 255, 0))])
    paste_masked(canvas, fade, Image.composite(gloss_mask, Image.new("L", canvas.size, 0), face_mask))
    margins = [r + pad + 2, r + pad + 2, r + pad + 2, r + pad + lip + 2]  # left, top, right, bottom
    finish(canvas, name, margins, pad)


def panel(name, w, h, r, top, bottom, outline, pad=22, inner_light=True, border=3, shadow=0.38):
    S = SS
    W, H, P, R = w * S, h * S, pad * S, r * S
    canvas = Image.new("RGBA", (W + 2 * P, H + 2 * P), (0, 0, 0, 0))
    x0, y0, x1, y1 = P, P, P + W - 1, P + H - 1
    if shadow > 0:
        sh = rrect_mask(canvas.size, (x0, y0 + 8 * S, x1, y1 + 8 * S), R).filter(ImageFilter.GaussianBlur(9 * S))
        layer = Image.new("RGBA", canvas.size, (58, 20, 50, 0))
        layer.putalpha(sh.point(lambda v: int(v * shadow)))
        canvas.alpha_composite(layer)
    paste_masked(canvas, Image.new("RGBA", canvas.size, hex_rgba(outline)), rrect_mask(canvas.size, (x0, y0, x1, y1), R))
    b = border * S
    face_mask = rrect_mask(canvas.size, (x0 + b, y0 + b, x1 - b, y1 - b), R - b)
    paste_masked(canvas, vgradient(canvas.width, canvas.height, [(0, top), (y0 / canvas.height, top),
                                                                 (y1 / canvas.height, bottom), (1, bottom)]), face_mask)
    if inner_light:
        ring = rrect_mask(canvas.size, (x0 + b, y0 + b, x1 - b, y1 - b), R - b)
        inner = rrect_mask(canvas.size, (x0 + b, y0 + b + 3 * S, x1 - b, y1 - b), R - b)
        hl = Image.new("L", canvas.size, 0)
        hl.paste(ring)
        hl = Image.composite(Image.new("L", canvas.size, 0), hl, inner)
        layer = Image.new("RGBA", canvas.size, (255, 255, 255, 0))
        layer.putalpha(hl.point(lambda v: int(v * 0.8)))
        canvas.alpha_composite(layer)
    m = r + pad + 4
    finish(canvas, name, [m, m, m, m], pad)


# --- Icons -------------------------------------------------------------------

def shine(canvas, box, alpha):
    """A soft white highlight blended over what is already there."""
    layer = Image.new("RGBA", canvas.size, (255, 255, 255, 0))
    m = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(m).ellipse(box, fill=alpha)
    layer.putalpha(m.filter(ImageFilter.GaussianBlur(SS)))
    canvas.alpha_composite(layer)


def icon_canvas(side=128):
    return Image.new("RGBA", (side * SS, side * SS), (0, 0, 0, 0)), side * SS


def disc(canvas, centre, radius, fill_img):
    m = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(m).ellipse((centre[0] - radius, centre[1] - radius, centre[0] + radius, centre[1] + radius), fill=255)
    paste_masked(canvas, fill_img, m)
    return m


def drop_shadow(canvas, mask, offset, blur, alpha):
    sh = Image.new("L", canvas.size, 0)
    sh.paste(mask, (0, offset))
    sh = sh.filter(ImageFilter.GaussianBlur(blur))
    layer = Image.new("RGBA", canvas.size, (58, 20, 50, 0))
    layer.putalpha(sh.point(lambda v: int(v * alpha)))
    canvas.alpha_composite(layer)


def star_points(cx, cy, outer, inner, n=5, rot=-math.pi / 2):
    pts = []
    for k in range(n * 2):
        rr = outer if k % 2 == 0 else inner
        a = rot + math.pi * k / n
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return pts


def icon_coin():
    img, W = icon_canvas()
    c = (W / 2, W / 2 - 3 * SS)
    R = W * 0.42
    base = Image.new("L", img.size, 0)
    ImageDraw.Draw(base).ellipse((c[0] - R, c[1] - R, c[0] + R, c[1] + R), fill=255)
    drop_shadow(img, base, 6 * SS, 4 * SS, 0.45)
    disc(img, (c[0], c[1] + 5 * SS), R, Image.new("RGBA", img.size, hex_rgba("#b96d05")))
    disc(img, c, R, rgradient(img.size, (c[0] - R * 0.3, c[1] - R * 0.4), R * 1.6, "#fff1a8", "#f0a51c"))
    disc(img, c, R * 0.72, rgradient(img.size, (c[0] + R * 0.3, c[1] + R * 0.4), R * 1.4, "#ffd966", "#e8961a"))
    d = ImageDraw.Draw(img)
    d.ellipse((c[0] - R * 0.72, c[1] - R * 0.72, c[0] + R * 0.72, c[1] + R * 0.72), outline=hex_rgba("#c27a0c"), width=3 * SS)
    d.polygon(star_points(c[0], c[1] + 2 * SS, R * 0.42, R * 0.19), fill=hex_rgba("#c27a0c"))
    d.polygon(star_points(c[0], c[1], R * 0.42, R * 0.19), fill=hex_rgba("#fff3b0"))
    shine(img, (c[0] - R * 0.66, c[1] - R * 0.72, c[0] - R * 0.28, c[1] - R * 0.42), 220)
    finish(img, "icon_coin", [0, 0, 0, 0], 0)


def icon_star():
    img, W = icon_canvas(160)
    c = (W / 2, W / 2 - 2 * SS)
    R = W * 0.47
    pts = star_points(c[0], c[1], R, R * 0.52)
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    m = m.filter(ImageFilter.MaxFilter(9))  # rounder points
    drop_shadow(img, m, 6 * SS, 4 * SS, 0.45)
    paste_masked(img, Image.new("RGBA", img.size, hex_rgba("#7d1626")), m)
    inner = Image.new("L", img.size, 0)
    ImageDraw.Draw(inner).polygon(star_points(c[0], c[1] - 2 * SS, R * 0.9, R * 0.47), fill=255)
    inner = inner.filter(ImageFilter.MaxFilter(5))
    paste_masked(img, vgradient(img.width, img.height, [(0, "#ff9aa3"), (0.45, "#ff4f62"), (1, "#c41f3a")]), inner)
    gloss = Image.new("L", img.size, 0)
    ImageDraw.Draw(gloss).ellipse((c[0] - R * 0.7, c[1] - R * 0.95, c[0] + R * 0.7, c[1] - R * 0.05), fill=255)
    gl = Image.new("RGBA", img.size, (255, 255, 255, 0))
    gl.putalpha(Image.composite(gloss.point(lambda v: int(v * 0.3)), Image.new("L", img.size, 0), inner))
    img.alpha_composite(gl)
    finish(img, "icon_star", [0, 0, 0, 0], 0)


def icon_check():
    img, W = icon_canvas(96)
    c = (W / 2, W / 2 - 2 * SS)
    R = W * 0.42
    base = Image.new("L", img.size, 0)
    ImageDraw.Draw(base).ellipse((c[0] - R, c[1] - R, c[0] + R, c[1] + R), fill=255)
    drop_shadow(img, base, 4 * SS, 3 * SS, 0.4)
    disc(img, c, R, Image.new("RGBA", img.size, (255, 255, 255, 255)))
    disc(img, c, R * 0.84, rgradient(img.size, (c[0] - R * 0.3, c[1] - R * 0.4), R * 1.5, "#c9f58a", "#4fa32a"))
    d = ImageDraw.Draw(img)
    pts = [(c[0] - R * 0.42, c[1] + R * 0.02), (c[0] - R * 0.1, c[1] + R * 0.34), (c[0] + R * 0.46, c[1] - R * 0.3)]
    d.line(pts, fill=hex_rgba("#2f6e17"), width=int(R * 0.3), joint="curve")
    d.line([(x, y - 2 * SS) for x, y in pts], fill=(255, 255, 255, 255), width=int(R * 0.24), joint="curve")
    finish(img, "icon_check", [0, 0, 0, 0], 0)


# --- Cards and tiles -----------------------------------------------------------


def card(name, w, h, r, ring, pad=18):
    """White order card with a coloured outer border and a white inner ring."""
    S = SS
    W, H, P, R = w * S, h * S, pad * S, r * S
    canvas = Image.new("RGBA", (W + 2 * P, H + 2 * P), (0, 0, 0, 0))
    x0, y0, x1, y1 = P, P, P + W - 1, P + H - 1
    sh = rrect_mask(canvas.size, (x0, y0 + 6 * S, x1, y1 + 6 * S), R).filter(ImageFilter.GaussianBlur(7 * S))
    layer = Image.new("RGBA", canvas.size, (20, 50, 80, 0))
    layer.putalpha(sh.point(lambda v: int(v * 0.35)))
    canvas.alpha_composite(layer)
    paste_masked(canvas, vgradient(canvas.width, canvas.height, [(0, ring), (1, ring)]), rrect_mask(canvas.size, (x0, y0, x1, y1), R))
    # a lighter band inside the border gives it a rounded, raised edge
    b1 = 3 * S
    light = tuple(min(255, int(c + (255 - c) * 0.45)) for c in hex_rgba(ring)[:3]) + (255,)
    paste_masked(canvas, Image.new("RGBA", canvas.size, light), rrect_mask(canvas.size, (x0 + b1, y0 + b1, x1 - b1, y1 - b1 - S), R - b1))
    b2 = 7 * S
    face = rrect_mask(canvas.size, (x0 + b2, y0 + b2, x1 - b2, y1 - b2), R - b2)
    paste_masked(canvas, vgradient(canvas.width, canvas.height, [(0, "#ffffff"), (0.5, "#f7fafc"), (1, "#e4edf3")]), face)
    m = r + pad + 4
    finish(canvas, name, [m, m, m, m], pad)


def flat_tile(name, side, r, colour, shade=None):
    """A plain tile with soft rounded corners: no rim, so the board reads as one grid."""
    S = SS
    W, R = side * S, r * S
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    face = rrect_mask(canvas.size, (0, 0, W - 1, W - 1), R)
    paste_masked(canvas, vgradient(W, W, [(0, colour), (1, shade or colour)]), face)
    m = r + 3
    finish(canvas, name, [m, m, m, m], 0)


def icon_lock():
    img, W = icon_canvas(112)
    c = W / 2
    body = (W * 0.2, W * 0.42, W * 0.8, W * 0.9)
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).rounded_rectangle(body, W * 0.1, fill=255)
    shackle = Image.new("L", img.size, 0)
    ImageDraw.Draw(shackle).arc((W * 0.3, W * 0.12, W * 0.7, W * 0.62), 180, 360, fill=255, width=int(W * 0.09))
    ImageDraw.Draw(shackle).line([(W * 0.345, W * 0.37), (W * 0.345, W * 0.46)], fill=255, width=int(W * 0.09))
    ImageDraw.Draw(shackle).line([(W * 0.655, W * 0.37), (W * 0.655, W * 0.46)], fill=255, width=int(W * 0.09))
    both = Image.composite(Image.new("L", img.size, 255), m, shackle)
    drop_shadow(img, both, 5 * SS, 4 * SS, 0.45)
    paste_masked(img, vgradient(img.width, img.height, [(0, "#f2f5f7"), (0.5, "#b9c3ca"), (1, "#8796a1")]), shackle)
    paste_masked(img, Image.new("RGBA", img.size, hex_rgba("#9a6a0e")), m)
    inner = Image.new("L", img.size, 0)
    ImageDraw.Draw(inner).rounded_rectangle((body[0] + 2 * SS, body[1] + 2 * SS, body[2] - 2 * SS, body[3] - 5 * SS), W * 0.09, fill=255)
    paste_masked(img, vgradient(img.width, img.height, [(0, "#ffe9a0"), (0.55, "#f6c343"), (1, "#d99a1e")]), inner)
    d = ImageDraw.Draw(img)
    d.ellipse((c - W * 0.06, W * 0.58, c + W * 0.06, W * 0.7), fill=hex_rgba("#7a4f08"))
    d.polygon([(c - W * 0.03, W * 0.66), (c + W * 0.03, W * 0.66), (c + W * 0.045, W * 0.79), (c - W * 0.045, W * 0.79)], fill=hex_rgba("#7a4f08"))
    shine(img, (body[0] + W * 0.05, body[1] + W * 0.04, body[0] + W * 0.22, body[1] + W * 0.12), 200)
    finish(img, "icon_lock", [0, 0, 0, 0], 0)


def icon_bolt():
    img, W = icon_canvas(128)
    c = (W / 2, W / 2)
    s = W
    bolt = [(0.1, -0.44), (-0.26, 0.06), (-0.03, 0.06), (-0.12, 0.44), (0.27, -0.09), (0.03, -0.09)]
    pts = [(c[0] + x * s, c[1] + y * s) for x, y in bolt]
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    m = m.filter(ImageFilter.MaxFilter(5))
    drop_shadow(img, m, 5 * SS, 4 * SS, 0.4)
    outline = m.filter(ImageFilter.MaxFilter(13))
    paste_masked(img, Image.new("RGBA", img.size, hex_rgba("#1d5f8a")), outline)
    paste_masked(img, vgradient(img.width, img.height, [(0, "#b8f4ff"), (0.45, "#3fc6f0"), (1, "#1a86c9")]), m)
    gl = Image.new("L", img.size, 0)
    ImageDraw.Draw(gl).polygon([pts[0], pts[1], (pts[1][0] + 0.1 * s, pts[1][1]), (pts[0][0] + 0.03 * s, pts[0][1] + 0.12 * s)], fill=150)
    layer = Image.new("RGBA", img.size, (255, 255, 255, 0))
    layer.putalpha(Image.composite(gl, Image.new("L", img.size, 0), m))
    img.alpha_composite(layer)
    finish(img, "icon_bolt", [0, 0, 0, 0], 0)



def main():
    os.makedirs(OUT, exist_ok=True)
    for old in os.listdir(OUT):  # start clean, so dropped pieces don't linger
        if old.endswith(".png"):
            os.remove(os.path.join(OUT, old))
    buttons = {
        "green": ("#6fe0b0", "#22a873", "#13784f", "#0c5236"),
        "blue": ("#7ab8f5", "#2f74c4", "#1d4f8f", "#123766"),
        "red": ("#ff9a92", "#e2463f", "#a6262a", "#6e1418"),
    }
    for name, (top, bottom, lip, outline) in buttons.items():
        glossy("button_" + name, 160, 80, 20, top, bottom, lip, outline, lip=8, pad=10)
        glossy("button_" + name + "_pressed", 160, 80, 20, top, bottom, lip, outline, lip=8, pad=10, pressed=True)
    panel("pill", 160, 72, 30, "#ffffff", "#d6e6f0", "#5f93b8", pad=10, border=3, shadow=0.3)
    panel("panel", 200, 200, 32, "#ffffff", "#e9f1f6", "#8fb3c6", pad=22, border=4)
    for name, ring in [("teal", "#3d9db3"), ("lavender", "#8a83d4"), ("blue", "#3f8bd0")]:
        card("card_" + name, 200, 200, 26, ring)
    panel("slot", 160, 160, 18, "#dfe9ef", "#e8f0f4", "#b5cdd8", pad=0, border=2, shadow=0, inner_light=False)
    panel("bar_track", 120, 40, 14, "#e3eef3", "#f4f8fa", "#6f9fb6", pad=0, border=3, shadow=0, inner_light=False)
    glossy("bar_fill", 120, 40, 14, "#9ff0a8", "#33b06a", "#22834c", "#1b6a3d", lip=3, pad=0, gloss=0.4)
    panel("board_frame", 240, 240, 30, "#c6dbe2", "#b8d0d9", "#86afbd", pad=22, border=4, shadow=0.4)
    flat_tile("tile_light", 132, 14, "#f3f7f9", "#edf2f5")
    flat_tile("tile_dark", 132, 14, "#e3ecf0", "#dbe5ea")
    flat_tile("tile_locked", 132, 14, "#3f818a", "#367480")
    icon_coin()
    icon_bolt()
    icon_star()
    icon_check()
    icon_lock()
    # The margins go into a script, so exports need no extra file filters.
    lines = ["extends RefCounted", "## Written by tools/make_ui_art.py. Do not edit by hand.",
             "## Per nine-patch: texture margins [left, top, right, bottom] and shadow padding.", "",
             "const ART := {"]
    for name in sorted(MANIFEST):
        info = MANIFEST[name]
        lines.append('\t"%s": {"margins": %s, "pad": %d},' % (name, json.dumps(info["margins"]), info["pad"]))
    lines.append("}")
    with open(os.path.join(HERE, "..", "scripts", "ui_art.gd"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("wrote", len(MANIFEST), "files to", os.path.normpath(OUT), "and scripts/ui_art.gd")


if __name__ == "__main__":
    main()
