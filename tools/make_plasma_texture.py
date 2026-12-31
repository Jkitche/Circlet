"""Writes the Lightning Shield orb (Rings/Health/Fx/Shield.lua): Textures/PlasmaOrb.tga, eight
frames of a ball of lightning in a 4 x 2 grid (128 px each), flipped through in game so it
crackles.

Each frame: a glowing blue shell; a white-hot heart; main bolts forking out from the heart to
the shell, each with a few side branches; a web of faint filaments over the sphere; and short
sparks leaping off the shell. The bolts are drawn thin and sharp, then a blurred copy is laid
under them for their glow. Drawn additively in game, so alpha is brightness; the colors (white
heart, pale cyan bolts, blue shell) are baked in.

    python tools/make_plasma_texture.py
"""

import math, os, random, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

F = 128  # a frame
COLS, ROWS = 4, 2
SS = 4  # supersampling
here = os.path.dirname(os.path.abspath(__file__))
out_dir = os.path.join(os.path.dirname(here), 'Textures')

SHELL = 0.40  # the sphere's radius, as a share of the frame


def tga(img, path):
    """32-bit uncompressed TGA, top-left origin."""
    img = img.convert('RGBA')
    w, h = img.size
    data = bytearray()
    for r, g, b, a in np.asarray(img).reshape(-1, 4).tolist():
        data += bytes((b, g, r, a))
    header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8 | 0x20)
    with open(path, 'wb') as f:
        f.write(header + data)


def walk(rng, x0, y0, angle, length, step, wander):
    """A jagged path: steps of `step`, the heading wandering by up to `wander` radians."""
    pts = [(x0, y0)]
    x, y, a, d = x0, y0, angle, 0.0
    while d < length:
        a += rng.uniform(-wander, wander)
        s = step * rng.uniform(0.6, 1.3)
        x, y = x + math.cos(a) * s, y + math.sin(a) * s
        d += s
        pts.append((x, y))
    return pts


def frame(seed):
    rng = random.Random(seed)
    B = F * SS
    c = B / 2
    R = SHELL * B
    bolts = Image.new('L', (B, B), 0)  # sharp lines, brightness
    web = Image.new('L', (B, B), 0)  # faint filaments
    db, dw = ImageDraw.Draw(bolts), ImageDraw.Draw(web)

    def line(draw, pts, width, value):
        draw.line([(round(x), round(y)) for x, y in pts], fill=value, width=max(1, round(width)), joint='curve')

    # The web: many faint wandering filaments inside the sphere.
    for _ in range(26):
        a = rng.uniform(0, 2 * math.pi)
        rr = R * math.sqrt(rng.uniform(0.05, 0.95))
        pts = walk(rng, c + math.cos(a) * rr, c + math.sin(a) * rr, rng.uniform(0, 2 * math.pi),
                   R * rng.uniform(0.3, 0.8), R * 0.06, 0.7)
        pts = [(x, y) for x, y in pts if (x - c) ** 2 + (y - c) ** 2 < (R * 0.98) ** 2]
        if len(pts) > 1:
            line(dw, pts, SS * 0.5, rng.randint(60, 120))

    # The main bolts: from the heart out to the shell, forking.
    n = rng.randint(7, 9)
    for k in range(n):
        a = (k + rng.uniform(-0.3, 0.3)) / n * 2 * math.pi
        pts = walk(rng, c, c, a, R * rng.uniform(0.95, 1.08), R * 0.08, 0.45)
        line(db, pts, SS * 1.6, 255)
        for _ in range(rng.randint(2, 4)):  # side branches
            i = rng.randint(1, max(1, len(pts) - 2))
            bx, by = pts[i]
            ba = a + rng.choice((-1, 1)) * rng.uniform(0.4, 1.1)
            bp = walk(rng, bx, by, ba, R * rng.uniform(0.15, 0.4), R * 0.06, 0.6)
            line(db, bp, SS * 0.7, 200)
    # Sparks off the shell.
    for _ in range(rng.randint(5, 8)):
        a = rng.uniform(0, 2 * math.pi)
        pts = walk(rng, c + math.cos(a) * R, c + math.sin(a) * R, a + rng.uniform(-0.5, 0.5),
                   R * rng.uniform(0.12, 0.28), R * 0.05, 0.8)
        line(db, pts, SS * 0.6, 190)

    # Down to size; the glow is a blurred copy of the bolts.
    bolts = bolts.resize((F, F), Image.LANCZOS)
    web = web.resize((F, F), Image.LANCZOS)
    glow = bolts.filter(ImageFilter.GaussianBlur(2.5))
    bo = np.asarray(bolts, np.float32) / 255
    we = np.asarray(web, np.float32) / 255
    gl = np.asarray(glow, np.float32) / 255

    yy, xx = np.mgrid[0:F, 0:F].astype(np.float32) + 0.5
    d = np.hypot(xx - F / 2, yy - F / 2) / F  # distance from the middle, in frames
    shell = np.exp(-((d - SHELL) / 0.014) ** 2) * 0.9  # the glowing edge
    fill = np.clip(1 - d / SHELL, 0, 1) ** 0.5 * (d < SHELL) * 0.28  # a faint body
    halo = np.exp(-((d - SHELL) / 0.05) ** 2) * 0.35 + np.exp(-(d / 0.13) ** 2) * 0.7  # haze
    heart = np.exp(-(d / 0.055) ** 2)  # the white-hot middle

    # Light per color: (white, cyan, blue) weights.
    white = np.clip(heart + bo * 0.55, 0, 1)
    cyan = np.clip(bo + gl * 0.9 + we * 0.5, 0, 1)
    blue = np.clip(shell + fill + halo + we * 0.3 + gl * 0.6, 0, 1)
    colors = {'white': (1.0, 1.0, 1.0), 'cyan': (0.62, 0.86, 1.0), 'blue': (0.25, 0.45, 1.0)}
    rgb = np.zeros((F, F, 3), np.float32)
    for w, (r, g, b) in ((white, colors['white']), (cyan, colors['cyan']), (blue, colors['blue'])):
        rgb[..., 0] = np.maximum(rgb[..., 0], w * r)
        rgb[..., 1] = np.maximum(rgb[..., 1], w * g)
        rgb[..., 2] = np.maximum(rgb[..., 2], w * b)
    alpha = np.clip(np.maximum.reduce([white, cyan, blue]), 0, 1)
    # Colors at full strength where there's any light; alpha carries how much.
    norm = np.maximum(alpha, 1e-4)[..., None]
    rgb = np.clip(rgb / norm, 0, 1)
    out = np.dstack([rgb * 255, alpha[..., None] * 255]).round().astype(np.uint8)
    return Image.fromarray(out, 'RGBA')


sheet = Image.new('RGBA', (F * COLS, F * ROWS), (0, 0, 0, 0))
for i in range(COLS * ROWS):
    sheet.paste(frame(1000 + i), ((i % COLS) * F, (i // COLS) * F))
tga(sheet, os.path.join(out_dir, 'PlasmaOrb.tga'))
print('wrote Textures/PlasmaOrb.tga')
