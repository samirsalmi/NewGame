"""Draws the UI kit art (buttons, panels, tiles, icons, background) into assets/ui/.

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


def tile(name, side, r, top, bottom, edge, locked=False):
    S = SS
    W, R = side * S, r * S
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    whole = rrect_mask(canvas.size, (0, 0, W - 1, W - 1), R)
    paste_masked(canvas, Image.new("RGBA", canvas.size, hex_rgba(edge)), whole)
    face_mask = rrect_mask(canvas.size, (0, 0, W - 1, W - 1 - 5 * S), R)
    paste_masked(canvas, vgradient(W, W, [(0, top), (1, bottom)]), face_mask)
    if locked:
        # Inset shadow at the top so it looks sunk into the frame
        inner = rrect_mask(canvas.size, (0, 7 * S, W - 1, W - 1 + 10 * S), R).filter(ImageFilter.GaussianBlur(4 * S))
        dark = Image.new("RGBA", canvas.size, (5, 40, 38, 0))
        dark.putalpha(Image.composite(Image.new("L", canvas.size, 0), Image.new("L", canvas.size, 150), inner))
        paste_masked(canvas, dark, face_mask)
    else:
        # Soft light in the middle and a bright top edge
        glow = rgradient(canvas.size, (W * 0.5, W * 0.38), W * 0.7, (255, 255, 255, 110), (255, 255, 255, 0))
        paste_masked(canvas, glow, face_mask)
        top_edge = rrect_mask(canvas.size, (2 * S, 2 * S, W - 1 - 2 * S, W * 0.4), R - 2 * S)
        cut = rrect_mask(canvas.size, (2 * S, 5 * S, W - 1 - 2 * S, W * 0.4 + 3 * S), R - 2 * S)
        rim = Image.composite(Image.new("L", canvas.size, 0), top_edge, cut)
        layer = Image.new("RGBA", canvas.size, (255, 255, 255, 0))
        layer.putalpha(rim.point(lambda v: int(v * 0.9)))
        canvas.alpha_composite(layer)
    m = r + 4
    finish(canvas, name, [m, m, m, m], 0)


def frame(name):
    """The board's frame: glossy teal crate with a dark recess for the tiles."""
    S = SS
    w = h = 240
    r, pad, lip, inset = 46, 22, 10, 14
    W, H, P, R = w * S, h * S, pad * S, r * S
    canvas = Image.new("RGBA", (W + 2 * P, H + 2 * P), (0, 0, 0, 0))
    x0, y0, x1, y1 = P, P, P + W - 1, P + H - 1
    sh = rrect_mask(canvas.size, (x0, y0 + 10 * S, x1, y1 + 10 * S), R).filter(ImageFilter.GaussianBlur(12 * S))
    layer = Image.new("RGBA", canvas.size, (58, 20, 50, 0))
    layer.putalpha(sh.point(lambda v: int(v * 0.5)))
    canvas.alpha_composite(layer)
    paste_masked(canvas, Image.new("RGBA", canvas.size, hex_rgba("#0a4a46")), rrect_mask(canvas.size, (x0, y0, x1, y1), R))
    o = 3 * S
    paste_masked(canvas, Image.new("RGBA", canvas.size, hex_rgba("#0d5f5a")), rrect_mask(canvas.size, (x0 + o, y0 + o, x1 - o, y1 - o), R - o))
    face = rrect_mask(canvas.size, (x0 + o, y0 + o, x1 - o, y1 - o - lip * S), R - o)
    paste_masked(canvas, vgradient(canvas.width, canvas.height, [(0, "#3cc4b8"), (y0 / canvas.height, "#3cc4b8"),
                                                                 (y1 / canvas.height, "#168a81"), (1, "#168a81")]), face)
    # Recess
    i = inset * S
    rec_box = (x0 + i, y0 + i, x1 - i, y1 - i - lip * S + 4 * S)
    rec = rrect_mask(canvas.size, rec_box, R - i)
    paste_masked(canvas, vgradient(canvas.width, canvas.height, [(0, "#0b5652"), (1, "#0f6a64")]), rec)
    inner = rrect_mask(canvas.size, (rec_box[0], rec_box[1] + 8 * S, rec_box[2], rec_box[3] + 12 * S), R - i).filter(ImageFilter.GaussianBlur(5 * S))
    dark = Image.new("RGBA", canvas.size, (3, 30, 28, 0))
    dark.putalpha(Image.composite(Image.new("L", canvas.size, 0), Image.new("L", canvas.size, 140), inner))
    paste_masked(canvas, dark, rec)
    # Light rim along the outer top edge
    rim = Image.composite(Image.new("L", canvas.size, 0), rrect_mask(canvas.size, (x0 + o, y0 + o, x1 - o, y1), R - o),
                          rrect_mask(canvas.size, (x0 + o, y0 + o + 4 * S, x1 - o, y1), R - o))
    layer = Image.new("RGBA", canvas.size, (255, 255, 255, 0))
    layer.putalpha(rim.point(lambda v: int(v * 0.55)))
    canvas.alpha_composite(layer)
    m = r + pad + 4
    finish(canvas, name, [m, m, m, m + lip], pad)


def plate(name, side=220):
    S = SS
    W = side * S
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    c = W / 2
    rad = W * 0.44
    sh = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(sh).ellipse((c - rad, c - rad * 0.86 + 12 * S, c + rad, c + rad * 0.86 + 16 * S), fill=255)
    sh = sh.filter(ImageFilter.GaussianBlur(8 * S))
    layer = Image.new("RGBA", canvas.size, (58, 20, 50, 0))
    layer.putalpha(sh.point(lambda v: int(v * 0.35)))
    canvas.alpha_composite(layer)
    outer = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(outer).ellipse((c - rad, c - rad * 0.86, c + rad, c + rad * 0.86), fill=255)
    paste_masked(canvas, vgradient(W, W, [(0, "#ffffff"), (0.6, "#f3ece4"), (1, "#d9cdbf")]), outer)
    well = Image.new("L", canvas.size, 0)
    rw = rad * 0.68
    ImageDraw.Draw(well).ellipse((c - rw, c - rw * 0.86, c + rw, c + rw * 0.86), fill=255)
    paste_masked(canvas, rgradient(canvas.size, (c, c - rw * 0.3), rw * 1.1, "#fbf7f2", "#e6dccf"), well)
    ImageDraw.Draw(canvas).ellipse((c - rw, c - rw * 0.86, c + rw, c + rw * 0.86), outline=(200, 186, 170, 160), width=2 * S)
    ImageDraw.Draw(canvas).arc((c - rad * 0.92, c - rad * 0.8, c + rad * 0.92, c + rad * 0.8), 200, 300, fill=(255, 255, 255, 230), width=4 * S)
    finish(canvas, name, [0, 0, 0, 0], 0)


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


def icon_energy():
    img, W = icon_canvas()
    c = (W / 2, W / 2 - 3 * SS)
    R = W * 0.42
    base = Image.new("L", img.size, 0)
    ImageDraw.Draw(base).ellipse((c[0] - R, c[1] - R, c[0] + R, c[1] + R), fill=255)
    drop_shadow(img, base, 6 * SS, 4 * SS, 0.45)
    disc(img, (c[0], c[1] + 5 * SS), R, Image.new("RGBA", img.size, hex_rgba("#0a4f4b")))
    disc(img, c, R, rgradient(img.size, (c[0] - R * 0.3, c[1] - R * 0.4), R * 1.6, "#7fe6dc", "#13807a"))
    s = R / 0.42 / 128 * 128
    bolt = [(0.06, -0.36), (-0.21, 0.05), (-0.02, 0.05), (-0.09, 0.36), (0.21, -0.07), (0.02, -0.07)]
    pts = [(c[0] + x * s, c[1] + y * s) for x, y in bolt]
    shadow_pts = [(x, y + 3 * SS) for x, y in pts]
    d = ImageDraw.Draw(img)
    d.polygon(shadow_pts, fill=hex_rgba("#08403c"))
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    paste_masked(img, vgradient(img.width, img.height, [(0, "#fffbd0"), (0.5, "#ffe14a"), (1, "#ffa81c")]), m)
    d.line(pts + [pts[0]], fill=hex_rgba("#7a4a05"), width=3 * SS, joint="curve")
    shine(img, (c[0] - R * 0.66, c[1] - R * 0.72, c[0] - R * 0.28, c[1] - R * 0.42), 170)
    finish(img, "icon_energy", [0, 0, 0, 0], 0)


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


# --- Background ----------------------------------------------------------------

def backdrop(w=1080, h=2400):
    """A warm market at dusk, out of focus behind the game, with glowing lights
    and a wooden counter at the bottom."""
    rng = random.Random(11)
    img = vgradient(w, h, [(0, "#f7b46a"), (0.18, "#ef8f5e"), (0.42, "#c9606a"), (0.75, "#7c3a5e"), (1, "#4a2443")])
    far = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(far)
    # Stalls along the street: awnings, posts and crates of produce
    x = -60
    awning_colours = ["#1d8f87", "#e8573f", "#f2b33d", "#2a6f9e", "#c2457a"]
    while x < w + 60:
        sw = rng.randint(260, 360)
        top = rng.randint(330, 430)
        colour = awning_colours[rng.randrange(len(awning_colours))]
        for k in range(0, sw, 52):
            fill = colour if (k // 52) % 2 == 0 else "#f6e7cf"
            d.polygon([(x + k, top), (x + k + 52, top), (x + k + 60, top + 120), (x + k + 8, top + 120)], fill=fill)
        d.rectangle((x + 10, top + 120, x + 24, top + 640), fill="#5a2f2a")
        d.rectangle((x + sw - 24, top + 120, x + sw - 10, top + 640), fill="#5a2f2a")
        d.rectangle((x, top + 470, x + sw, top + 660), fill="#7a4026")
        for _ in range(26):
            fx = x + rng.randint(10, sw - 10)
            fy = top + rng.randint(410, 500)
            fr = rng.randint(16, 28)
            d.ellipse((fx - fr, fy - fr, fx + fr, fy + fr),
                      fill=rng.choice(["#ff6a3d", "#ffb52e", "#8fd14f", "#e63946", "#ffd23f", "#f4845f"]))
        x += sw + rng.randint(20, 60)
    far = far.filter(ImageFilter.GaussianBlur(14))
    far.putalpha(far.getchannel("A").point(lambda v: int(v * 0.72)))
    img.alpha_composite(far)
    # Warm haze over the far stalls
    img.alpha_composite(vgradient(w, h, [(0, (255, 200, 140, 90)), (0.25, (255, 170, 120, 40)), (0.45, (255, 150, 120, 0)), (1, (0, 0, 0, 0))]))
    # String lights and bokeh
    lights = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lights)
    for row, (y, sag) in enumerate([(170, 70), (300, 60)]):
        pts = [(t * w / 40, y + sag * 4 * (t / 40) * (1 - t / 40)) for t in range(41)]
        ld.line(pts, fill=(60, 25, 40, 140), width=3)
        for t in range(1 + row, 40, 3):
            px, py = pts[t]
            ld.ellipse((px - 26, py - 26, px + 26, py + 26), fill=(255, 210, 120, 70))
            ld.ellipse((px - 9, py - 6, px + 9, py + 12), fill=(255, 240, 190, 255))
    lights = lights.filter(ImageFilter.GaussianBlur(2.5))
    img.alpha_composite(lights)
    bokeh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bokeh)
    for _ in range(46):
        bx, by = rng.randint(0, w), rng.randint(0, int(h * 0.75))
        br = rng.randint(18, 60)
        col = rng.choice([(255, 225, 150), (255, 190, 130), (255, 160, 170), (255, 240, 200)])
        bd.ellipse((bx - br, by - br, bx + br, by + br), fill=col + (rng.randint(30, 70),))
    bokeh = bokeh.filter(ImageFilter.GaussianBlur(5))
    img.alpha_composite(bokeh)
    # Wooden counter at the bottom
    top = h - 430
    wood = vgradient(w, h - top, [(0, "#b8693a"), (1, "#7a3b1f")])
    grain = np.array(wood).astype(float)
    noise = np.random.default_rng(3).normal(0, 1, (h - top, w // 8 + 1))
    noise = np.repeat(noise, 8, axis=1)[:, :w]
    noise = np.array(Image.fromarray(((noise + 3) * 40).clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur((12, 1)))).astype(float)
    grain[..., :3] *= (0.9 + (noise[..., None] / 255.0) * 0.2)
    wood = Image.fromarray(grain.clip(0, 255).astype(np.uint8), "RGBA")
    wd = ImageDraw.Draw(wood)
    for y in range(70, h - top, 72):
        wd.rectangle((0, y, w, y + 4), fill=(90, 40, 20, 255))
        wd.rectangle((0, y + 5, w, y + 7), fill=(255, 200, 150, 40))
    img.alpha_composite(wood, (0, top))
    edge = vgradient(w, 40, [(0, "#e7a066"), (0.4, "#c97a45"), (1, "#8e4a26")])
    img.alpha_composite(edge, (0, top - 20))
    shade = vgradient(w, 60, [(0, (40, 10, 20, 120)), (1, (40, 10, 20, 0))])
    img.alpha_composite(shade, (0, top + 20))
    # Vignette
    yy, xx = np.mgrid[0:h, 0:w]
    v = np.hypot((xx - w / 2) / (w * 0.75), (yy - h * 0.45) / (h * 0.7))
    vig = (np.clip(v - 0.55, 0, 1) * 230).astype(np.uint8)
    layer = Image.new("RGBA", (w, h), (30, 8, 25, 0))
    layer.putalpha(Image.fromarray(vig))
    img.alpha_composite(layer)
    img.convert("RGB").save(os.path.join(OUT, "backdrop.jpg"), quality=88)


def main():
    os.makedirs(OUT, exist_ok=True)
    buttons = {
        "tangerine": ("#ffb15c", "#f2701f", "#b84a0d", "#7a2e06"),
        "teal": ("#4fd1c5", "#14877f", "#0a5752", "#063b38"),
        "coral": ("#ff8f9a", "#e8434f", "#a8202e", "#6e1420"),
        "lime": ("#c3f07a", "#5fae2c", "#3c7a17", "#244d0c"),
    }
    for name, (top, bottom, lip, outline) in buttons.items():
        glossy("button_" + name, 160, 80, 20, top, bottom, lip, outline, lip=8, pad=10)
        glossy("button_" + name + "_pressed", 160, 80, 20, top, bottom, lip, outline, lip=8, pad=10, pressed=True)
    glossy("pill", 160, 72, 26, "#6d3a63", "#3a1e3b", "#24101f", "#fff4de", lip=5, pad=10, gloss=0.22)
    panel("panel", 200, 200, 40, "#fffaf0", "#ffe6c4", "#d9a66f")
    panel("card", 200, 200, 32, "#fffaf0", "#ffe9cc", "#d9a66f", pad=18)
    panel("bubble", 160, 160, 26, "#ffffff", "#f6efe6", "#e3d3c0", pad=0, border=2, shadow=0)
    panel("slot", 160, 160, 24, "#f7dcb8", "#fbe8cf", "#d9a66f", pad=0, border=3, shadow=0, inner_light=False)
    panel("bar_track", 120, 40, 14, "#24101f", "#4a2743", "#fff4de", pad=0, border=3, shadow=0, inner_light=False)
    glossy("bar_fill", 120, 40, 14, "#d4f78f", "#5fae2c", "#3c7a17", "#244d0c", lip=3, pad=0, gloss=0.45)
    tile("tile_light", 132, 24, "#fffaf1", "#fbe9cf", "#e2c39a")
    tile("tile_dark", 132, 24, "#fde9cb", "#f5d4a6", "#d8b07c")
    tile("tile_locked", 132, 24, "#0e5a56", "#127068", "#0a4744", locked=True)
    frame("board_frame")
    plate("plate")
    icon_coin()
    icon_energy()
    icon_star()
    icon_check()
    backdrop()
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
    print("wrote", len(MANIFEST) + 1, "files to", os.path.normpath(OUT), "and scripts/ui_art.gd")


if __name__ == "__main__":
    main()
