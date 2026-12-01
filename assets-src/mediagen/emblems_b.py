"""Contested, sanctuary and neutral emblems plus the danger mark, DESIGN sections 6.3 and 6.7."""
import math

from .gfx import Sketch, parse_path, rounded_triangle, scale_about, star_points

CENTRE = (64, 64)


def _inset_diamond(points, distance):
    """Shrink a centred diamond so every edge moves `distance` px inwards."""
    (x0, y0), (x1, y1) = points[0], points[1]
    ex, ey = x1 - x0, y1 - y0
    apothem = abs(ex * (y0 - CENTRE[1]) - ey * (x0 - CENTRE[0])) / math.hypot(ex, ey)
    return scale_about(points, CENTRE, (apothem - distance) / apothem)


def draw_contested():
    sk = Sketch(128, 128)
    diamond = [(64, 8), (118, 64), (64, 120), (10, 64)]
    zigzag = [(64 + (8 if i % 2 == 0 else -8), 8 + 20 * i) for i in range(6)] + [(64, 120)]
    inside = sk.brush().polygon(diamond)
    left = sk.brush().polygon([(0, 0)] + zigzag + [(0, 128)]).clipped_to(inside)
    right = sk.brush().polygon([(128, 0)] + zigzag + [(128, 128)]).clipped_to(inside)
    sk.fill(left, 255)
    sk.fill(right, 140)
    sk.cut(sk.brush().stroke(zigzag, 3, round_ends=False))
    sk.cut(sk.brush().stroke(_inset_diamond(diamond, 14), 2, closed=True))
    return sk.render()


def draw_sanctuary():
    sk = Sketch(128, 128)
    sk.fill(sk.brush().ring(CENTRE, 52, 6), 255)
    sk.fill(sk.brush().ring(CENTRE, 40, 2), 200)
    tips = [34, 22, 34, 22, 34, 22, 34, 22]
    star = star_points(CENTRE, tips, 8, start_degrees=0.0)
    sk.fill(sk.brush().polygon(star), 255)
    for k in range(8):
        tip, after = star[2 * k], star[2 * k + 1]  # clockwise neighbour = the "right" half
        sk.fill(sk.brush().polygon([CENTRE, tip, after]), 200)
    sk.cut(sk.brush().disc(CENTRE, 5))
    return sk.render()


def draw_neutral():
    sk = Sketch(128, 128)
    sk.fill(sk.brush().ring(CENTRE, 52, 5), 255)
    leaf = parse_path("M64,100 C30,84 30,40 64,22 C98,40 98,84 64,100 Z")
    sk.fill(sk.brush().polygon(leaf), 255)
    sk.fill(sk.brush().stroke([(64, 100), (64, 112)], 4, round_ends=False), 255)
    sk.cut(sk.brush().stroke([(64, 100), (64, 34)], 3))
    for y in (80, 66, 52):
        for side in (-1, 1):
            tip = (64 + side * 18 * math.cos(math.radians(52)), y - 18 * math.sin(math.radians(52)))
            sk.cut(sk.brush().stroke([(64, y), tip], 2.5))
    return sk.render()


def draw_danger():
    sk = Sketch(64, 64)
    inset = rounded_triangle((32, 6), (60, 54), (4, 54), 4)
    shape = sk.brush().polygon(inset).stroke(inset, 8, closed=True)
    sk.fill(shape, 255)
    sk.cut(sk.brush().stroke([(32, 23), (32, 37)], 6))
    sk.cut(sk.brush().disc((32, 47), 3.5))
    return sk.render()
