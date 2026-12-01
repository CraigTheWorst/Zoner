"""Alliance ("Ward") and horde ("Blade crest") emblems, DESIGN section 6.3."""
import math

from .gfx import Sketch, parse_path, polar, quadratic, scale_about, star_points

CENTRE = (64, 64)
SHIELD = "M64,10 L104,22 L104,62 C104,88 86,108 64,118 C42,108 24,88 24,62 L24,22 Z"


def draw_alliance():
    sk = Sketch(128, 128)
    outer = parse_path(SHIELD)
    inset = scale_about(outer, CENTRE, 0.78)
    sk.fill(sk.brush().polygon(outer), 255)
    # 4 px stroke on the inset outline, then the inset repainted: leaves a 2 px gap outside it.
    sk.cut(sk.brush().stroke(inset, 4, round_ends=False, closed=True))
    inset_brush = sk.brush().polygon(inset)
    sk.fill(inset_brush, 140)
    band = sk.brush().polygon([(58, 24), (70, 24), (70, 104), (58, 104)]).clipped_to(inset_brush)
    sk.fill(band, 200)
    star = star_points((64, 46), [17] * 4, 5.5)
    sk.fill(sk.brush().polygon(star), 255)
    return sk.render()


def _blade(origin, degrees, tip_radius):
    """Kite from base width 14 at radius 14 to the tip, edges bowed 4 px outward."""
    ux, uy = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    nx, ny = -uy, ux
    tip = polar(origin, tip_radius, degrees)
    left = (origin[0] + ux * 14 + nx * 7, origin[1] + uy * 14 + ny * 7)
    right = (origin[0] + ux * 14 - nx * 7, origin[1] + uy * 14 - ny * 7)
    mid_radius = (14 + tip_radius) / 2
    mid = polar(origin, mid_radius, degrees)
    ctrl_left = (mid[0] + nx * (3.5 + 4), mid[1] + ny * (3.5 + 4))
    ctrl_right = (mid[0] - nx * (3.5 + 4), mid[1] - ny * (3.5 + 4))
    outline = quadratic(left, ctrl_left, tip) + quadratic(tip, ctrl_right, right)[1:]
    midrib_end = polar(origin, 14 + 0.8 * (tip_radius - 14), degrees)
    return outline, (polar(origin, 14, degrees), midrib_end)


def draw_horde():
    sk = Sketch(128, 128)
    boss = (64, 88)
    blades = [_blade(boss, -90, 74), _blade(boss, -128, 62), _blade(boss, -52, 62)]
    for outline, _ in blades:
        sk.fill(sk.brush().polygon(outline), 255)
    sk.fill(sk.brush().ring(boss, 22, 3), 140)
    sk.fill(sk.brush().disc(boss, 14), 255)
    for _, (start, end) in blades:
        sk.fill(sk.brush().stroke([start, end], 1.5, round_ends=False), 140)
    bar = [(34, 110), (42, 106), (86, 106), (94, 110), (86, 114), (42, 114)]
    sk.fill(sk.brush().polygon(bar), 200)
    return sk.render()
