# Makes the ends of the party rings' name line (Rings/Health/NameLine.lua): white shapes that
# bulge to the right from a full-height left edge, tinted and flipped in game.
#   CapRound.tga  a half circle    CapPoint.tga  a triangle
# Run: python tools/make_cap_textures.py
import os
import struct

W, H, SS = 32, 64, 8  # half as wide as tall, as they're drawn
out_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Textures')


def inside_round(x, y):
    return x * x + y * y <= 1


def inside_point(x, y):
    return x + abs(y) <= 1


for name, inside in (('CapRound', inside_round), ('CapPoint', inside_point)):
    data = bytearray()
    for row in range(H):
        for col in range(W):
            n = 0
            for j in range(SS):
                for i in range(SS):
                    # x: 0 at the flat edge, 1 at the tip; y: -1..1
                    n += inside((col + (i + 0.5) / SS) / W, 2 * (row + (j + 0.5) / SS) / H - 1)
            data += bytes((255, 255, 255, round(255 * n / (SS * SS))))
    header = struct.pack('<BBBHHBHHHHBB', 0, 0, 2, 0, 0, 0, 0, 0, W, H, 32, 8)
    with open(os.path.join(out_dir, name + '.tga'), 'wb') as f:
        f.write(header + data)
