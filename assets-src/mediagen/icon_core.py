"""Compass rose, bronze bezel and faceted cyan gem (DESIGN 6.9 layers 5 and 6)."""
import math

from PIL import ImageChops

from .gfx import hex_rgb, polar, star_points
from .icon_body import CENTRE, SIZE
from .paint import (bevel_maps, blur, colorize, disc_mask, grain, lay, linear_ramp, mask_and,
                    mask_minus, polygon_mask, radial_ramp, screen_lay, solid, stroke_mask)

LIGHT = (-0.7071, -0.7071)  # light comes from the top-left


def _closed(points):
    return list(points) + [points[0]]


def _is_lit(inner, tip):
    """True when the half-point whose base vertex is `inner` faces the light."""
    ax, ay = tip[0] - CENTRE[0], tip[1] - CENTRE[1]
    sx, sy = inner[0] - CENTRE[0], inner[1] - CENTRE[1]
    length2 = ax * ax + ay * ay
    along = (sx * ax + sy * ay) / length2
    side = (sx - ax * along, sy - ay * along)
    return side[0] * LIGHT[0] + side[1] * LIGHT[1] > 0


def paint_rose(cv):
    star = star_points(CENTRE, [250, 160] * 4, 46, -90.0)
    body = polygon_mask(SIZE, star)
    lay(cv, solid(SIZE, (0, 0, 0)), ImageChops.offset(blur(body, 9), 8, 10), 0.55)
    lay(cv, solid(SIZE, hex_rgb("#D9A441")), body)
    ramp = radial_ramp(SIZE, CENTRE, 250)
    lit_paint = colorize(ramp, [(0, hex_rgb("#F0C966")), (1, (255, 226, 140))])
    dark_paint = colorize(ramp, [(0, hex_rgb("#8A5F24")), (1, (96, 64, 22))])
    for k in range(8):
        tip, before, after = star[2 * k], star[2 * k - 1], star[(2 * k + 1) % 16]
        for inner in (before, after):
            facet = polygon_mask(SIZE, [CENTRE, tip, inner])
            lay(cv, lit_paint if _is_lit(inner, tip) else dark_paint, facet)
        ridge = stroke_mask(SIZE, [polar(CENTRE, 60, -90 + 45 * k), tip], 2.2)
        lay(cv, solid(SIZE, (255, 238, 186)), ridge, 0.55)
    grain(cv, body, seed=41, amount=0.35)
    lay(cv, solid(SIZE, (38, 22, 6)), mask_and(stroke_mask(SIZE, _closed(star), 3.5), body), 0.8)


def _hexagon(radius):
    return [polar(CENTRE, radius, -90 + 60 * k) for k in range(6)]


def paint_bezel(cv):
    glow = ImageChops.invert(radial_ramp(SIZE, CENTRE, 260)).point(lambda v: v * v // 255)
    screen_lay(cv, (94, 200, 255), glow, 0.38)
    bezel = polygon_mask(SIZE, _hexagon(104))
    shadow = ImageChops.offset(blur(bezel, 8), 6, 9)
    lay(cv, solid(SIZE, (0, 0, 0)), mask_minus(shadow, bezel), 0.6)
    ramp = linear_ramp(SIZE, (CENTRE[0] - 100, CENTRE[1] - 100), (CENTRE[0] + 100, CENTRE[1] + 100))
    lay(cv, colorize(ramp, [(0, hex_rgb("#D9A05A")), (1, hex_rgb("#6E4520"))]), bezel)
    grain(cv, bezel, seed=51, amount=0.5)
    lit, dark = bevel_maps(bezel, 4, 4)
    lay(cv, solid(SIZE, (255, 232, 180)), lit, 0.7)
    lay(cv, solid(SIZE, (20, 10, 2)), dark, 0.6)
    for vertex in _hexagon(98):
        prong = disc_mask(SIZE, vertex, 13)
        prong_ramp = radial_ramp(SIZE, (vertex[0] - 4, vertex[1] - 4), 18)
        lay(cv, colorize(prong_ramp, [(0, (240, 200, 130)), (0.6, (176, 122, 60)), (1, (70, 40, 14))]), prong)
        lay(cv, solid(SIZE, (20, 10, 2)), mask_minus(prong, disc_mask(SIZE, vertex, 10.5)), 0.7)


def _facet_colour(angle):
    dot = math.cos(math.radians(angle + 135))
    base, light, deep = (94, 200, 255), (191, 235, 255), (44, 143, 208)
    target, amount = (light, dot) if dot > 0 else (deep, -dot)
    return tuple(round(b + (t - b) * amount) for b, t in zip(base, target))


def paint_gem(cv):
    outer, table = _hexagon(78), _hexagon(38)
    gem = polygon_mask(SIZE, outer)
    lay(cv, solid(SIZE, hex_rgb("#5EC8FF")), gem)
    for k in range(6):
        quad = [outer[k], outer[(k + 1) % 6], table[(k + 1) % 6], table[k]]
        lay(cv, solid(SIZE, _facet_colour(-90 + 60 * k + 30)), polygon_mask(SIZE, quad))
    t0, t1 = (CENTRE[0] - 38, CENTRE[1] - 38), (CENTRE[0] + 38, CENTRE[1] + 38)
    table_paint = colorize(linear_ramp(SIZE, t0, t1), [(0, (200, 240, 255)), (0.5, (94, 200, 255)), (1, (44, 143, 208))])
    lay(cv, table_paint, polygon_mask(SIZE, table))
    sheen = linear_ramp(SIZE, (CENTRE[0] - 70, CENTRE[1] - 70), (CENTRE[0] + 70, CENTRE[1] + 70))
    lay(cv, colorize(sheen, [(0, (255, 255, 255, 90)), (0.5, (255, 255, 255, 0)), (1, (0, 40, 90, 80))]), gem)
    edge_colour = solid(SIZE, hex_rgb("#0B3C5C"))
    for a, b in zip(outer, table):
        lay(cv, edge_colour, stroke_mask(SIZE, [a, b], 3), 0.55)
    lay(cv, edge_colour, mask_minus(gem, polygon_mask(SIZE, _hexagon(74))))
    lay(cv, edge_colour, mask_minus(polygon_mask(SIZE, table), polygon_mask(SIZE, _hexagon(35))), 0.5)
    glint = star_points((CENTRE[0] - 22, CENTRE[1] - 17), [21] * 4, 4.5, -90.0)
    lay(cv, solid(SIZE, (255, 255, 255)), polygon_mask(SIZE, glint), 0.85)
