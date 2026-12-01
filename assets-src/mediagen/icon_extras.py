"""Strap, wisps, sparks, contact shadow and rim light (DESIGN 6.9 layers 1, 7, 8)."""
import math
import random

from PIL import Image, ImageChops, ImageDraw

from .gfx import cubic, hex_rgb
from .icon_body import CENTRE, SIZE
from .paint import (bevel_maps, blur, colorize, disc_mask, grain, lay, linear_ramp, mask_and, mask_minus,
                    mask_union, polygon_mask, screen_lay, solid, stroke_mask)

WISPS = [
    ((506, 262), (380, 190), (640, 150), (500, 56)),
    ((452, 270), (330, 220), (520, 140), (396, 80)),
    ((566, 270), (700, 210), (500, 150), (624, 74)),
]


def paint_contact_shadow(cv):
    shadow = ImageChops.offset(blur(disc_mask(SIZE, CENTRE, 360), 10), 0, 14)
    lay(cv, solid(SIZE, (0, 0, 0)), shadow, 0.35)


def _band(top, bottom, top_half, bottom_half):
    dx, dy = bottom[0] - top[0], bottom[1] - top[1]
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    return [(top[0] + nx * top_half, top[1] + ny * top_half), (bottom[0] + nx * bottom_half, bottom[1] + ny * bottom_half),
            (bottom[0] - nx * bottom_half, bottom[1] - ny * bottom_half), (top[0] - nx * top_half, top[1] - ny * top_half)]


def _stitches(top, bottom, offset_px, dash=20, gap=13):
    dx, dy = bottom[0] - top[0], bottom[1] - top[1]
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    nx, ny = -uy, ux
    marks, d = [], 26.0
    while d + dash < length:
        a = (top[0] + ux * d + nx * offset_px, top[1] + uy * d + ny * offset_px)
        b = (top[0] + ux * (d + dash) + nx * offset_px, top[1] + uy * (d + dash) + ny * offset_px)
        marks.append(stroke_mask(SIZE, [a, b], 4))
        d += dash + gap
    return marks


def _bronze_bevel(cv, mask):
    lit, dark = bevel_maps(mask, 4, 3)
    lay(cv, solid(SIZE, (255, 232, 180)), lit, 0.7)
    lay(cv, solid(SIZE, (20, 10, 2)), dark, 0.6)


def paint_strap(cv):
    for seed, bottom in enumerate(((400, 330), (624, 330))):
        top = (512, 44)
        band = mask_union(polygon_mask(SIZE, _band(top, bottom, 34, 58)), disc_mask(SIZE, top, 34))
        ramp = linear_ramp(SIZE, (512, 40), (512, 330))
        lay(cv, colorize(ramp, [(0, hex_rgb("#6B4023")), (1, hex_rgb("#3E2412"))]), band)
        grain(cv, band, seed=60 + seed, amount=0.9)
        lit, dark = bevel_maps(band, 4, 3)
        lay(cv, solid(SIZE, (255, 214, 160)), lit, 0.5)
        lay(cv, solid(SIZE, (10, 4, 0)), dark, 0.7)
        for side in (-1, 1):
            stitches = mask_union(*_stitches(top, bottom, side * 18))
            lay(cv, solid(SIZE, (20, 8, 0)), ImageChops.offset(stitches, 1, 2), 0.5)
            lay(cv, solid(SIZE, hex_rgb("#C99A62")), stitches, 0.9)
    loop = mask_minus(disc_mask(SIZE, (512, 70), 36), disc_mask(SIZE, (512, 70), 19))
    ramp = linear_ramp(SIZE, (480, 36), (544, 104))
    lay(cv, colorize(ramp, [(0, hex_rgb("#D9A05A")), (1, hex_rgb("#6E4520"))]), loop)
    _bronze_bevel(cv, loop)


def _wisp_masks(curve):
    big = [Image.new("L", (SIZE[0] * 2, SIZE[1] * 2), 0) for _ in range(3)]
    draws = [ImageDraw.Draw(m) for m in big]
    for i, (x, y) in enumerate(curve):
        t = i / (len(curve) - 1)
        fade = (0.55 + 0.45 * min(1.0, t * 4)) * (1 - t ** 2.2) ** 0.8
        radius = 12 + 12 * math.sin(math.pi * min(1.0, t * 1.3))
        for draw, spread, level in zip(draws, (2.2, 1.0, 0.38), (0.55, 1.0, 1.0)):
            r = radius * spread * 2
            draw.ellipse((2 * x - r, 2 * y - r, 2 * x + r, 2 * y + r), fill=round(255 * fade * level))
    return [m.resize(SIZE, Image.Resampling.BOX) for m in big]


def paint_wisps(cv):
    layers = [_wisp_masks(cubic(*points, steps=90)) for points in WISPS]
    halo, body, core = ([layer[i] for layer in layers] for i in range(3))
    lay(cv, solid(SIZE, (143, 191, 240)), blur(mask_union(*halo), 12), 0.7)
    lay(cv, solid(SIZE, hex_rgb("#CFE9FF")), blur(mask_union(*body), 6), 0.8)
    lay(cv, solid(SIZE, (244, 250, 255)), blur(mask_union(*core), 2), 0.9)
    rng = random.Random(77)
    sparks = [disc_mask(SIZE, (rng.uniform(380, 650), rng.uniform(70, 290)), rng.uniform(1.6, 3.6)) for _ in range(30)]
    lay(cv, solid(SIZE, (255, 226, 150)), blur(mask_union(*sparks), 0.8), 0.85)


def paint_rim_light(cv):
    outer = disc_mask(SIZE, CENTRE, 360)
    crescent = mask_minus(outer, ImageChops.offset(outer, -14, 4))
    screen_lay(cv, (94, 200, 255), mask_and(blur(crescent, 4), outer), 0.65)
