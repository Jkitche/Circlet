# Makes CrackBar.tga: the cracks on a dead unit's name line (Rings/Health/NameLine.lua), white on
# clear and tinted in game. A strip 8 times as long as it's tall that repeats end to end.
# Needs Pillow. Run: python tools/make_crack_texture.py
import os
import random
import struct

from PIL import Image, ImageDraw

W, H, SS = 256, 32, 4
random.seed(7)
im = Image.new('L', (W * SS, H * SS), 0)
d = ImageDraw.Draw(im)


def crack(points, width):
    for shift in (-W, 0, W):  # so one over the end carries on at the start
        d.line([((x + shift) * SS, y * SS) for x, y in points], fill=255, width=round(width * SS), joint='curve')


COUNT = 6
for i in range(COUNT):
    x = (i + 0.5) * W / COUNT + random.uniform(-9, 9)
    down = i % 2 == 0
    reach = 1.05 if i % 3 != 1 else random.uniform(0.55, 0.7)  # some only go part of the way across
    lean = random.uniform(-7, 7)
    pts = []
    steps = 5
    for s in range(steps + 1):
        u = s / steps * reach
        y = (u if down else 1 - u) * H
        pts.append((x + lean * u + (0 if s == 0 else random.uniform(-4.5, 4.5)), y))
    for s in range(steps):  # thinning toward its end
        crack(pts[s : s + 2], 4.6 - 2.2 * s / steps)
    bx, by = pts[2]
    side = random.choice((-1, 1))
    crack([(bx, by), (bx + side * 6, by + 3 * (1 if down else -1)), (bx + side * 11, by + 2)], 2.2)

a = im.resize((W, H), Image.LANCZOS).tobytes()
data = b''.join(bytes((255, 255, 255, v)) for v in a)
header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, W, H, 32, 0x28)
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Textures', 'CrackBar.tga')
with open(path, 'wb') as f:
    f.write(header + data)
