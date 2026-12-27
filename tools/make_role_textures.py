# Makes the party rings' role badges (Rings/Health/Fx/Effects.lua, Role): a colored disc with a
# black rim and a white shape on it.
#   RoleTank.tga  a shield, blue    RoleHealer.tga  a cross, green    RoleDamage.tga  a sword, red
# Needs Pillow. Run: python tools/make_role_textures.py
import math
import os
import struct

from PIL import Image, ImageDraw

SIZE, SS = 64, 8
N = SIZE * SS
out_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Textures')


def tga(image, path):
    r, g, b, a = image.split()
    header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    with open(path, 'wb') as f:
        f.write(header + Image.merge('RGBA', (b, g, r, a)).tobytes())


def disc(color):
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([N * 0.02, N * 0.02, N * 0.98, N * 0.98], fill=(0, 0, 0, 255))
    d.ellipse([N * 0.09, N * 0.09, N * 0.91, N * 0.91], fill=color + (255,))
    return im, d


def poly(d, points, fill=(255, 255, 255, 255)):
    d.polygon([(x * N, y * N) for x, y in points], fill=fill)


def shield():
    im, d = disc((40, 95, 190))
    pts = [(0.5, 0.22), (0.72, 0.29)]
    for i in range(21):  # the right side, curving in to the point
        t = i / 20
        pts.append((0.5 + 0.22 * math.cos(t * math.pi / 2) ** 0.8, 0.46 + 0.34 * math.sin(t * math.pi / 2)))
    poly(d, pts + [(1 - x, y) for x, y in reversed(pts)])
    return im


def cross():
    im, d = disc((35, 150, 60))
    a, b = 0.095, 0.27
    poly(d, [(0.5 - a, 0.5 - b), (0.5 + a, 0.5 - b), (0.5 + a, 0.5 + b), (0.5 - a, 0.5 + b)])
    poly(d, [(0.5 - b, 0.5 - a), (0.5 + b, 0.5 - a), (0.5 + b, 0.5 + a), (0.5 - b, 0.5 + a)])
    return im


def sword():
    im, d = disc((180, 40, 35))

    def turn(points):  # drawn upright, turned to point up and to the right
        c = math.cos(math.pi / 4)
        return [(0.5 + (x - 0.5) * c - (y - 0.5) * c, 0.5 + (x - 0.5) * c + (y - 0.5) * c) for x, y in points]

    poly(d, turn([(0.5, 0.13), (0.565, 0.21), (0.565, 0.62), (0.435, 0.62), (0.435, 0.21)]))
    poly(d, turn([(0.34, 0.62), (0.66, 0.62), (0.66, 0.70), (0.34, 0.70)]))
    poly(d, turn([(0.46, 0.70), (0.54, 0.70), (0.54, 0.86), (0.46, 0.86)]))
    return im


for name, make in (('RoleTank', shield), ('RoleHealer', cross), ('RoleDamage', sword)):
    tga(make().resize((SIZE, SIZE), Image.LANCZOS), os.path.join(out_dir, name + '.tga'))
