"""Medallion body for the icon: iron ring, bronze bezel and dark face (DESIGN 6.9 layers 2-4)."""
import math
import random

from .gfx import hex_rgb, polar
from .paint import (bevel_maps, blur, colorize, disc_mask, grain, lay, linear_ramp, mask_and,
                    mask_minus, mask_union, radial_ramp, scaled_mask, screen_lay, solid, stroke_mask)

SIZE = (1024, 1024)
CENTRE = (512, 610)


def diagonal_ramp(stops, reach=255):
    cx, cy = CENTRE
    return colorize(linear_ramp(SIZE, (cx - reach, cy - reach), (cx + reach, cy + reach)),
                    [(t, hex_rgb(c)) for t, c in stops])


def _bevel(cv, mask, radius, offset, light=(236, 242, 255), shade=(4, 5, 9), strength=(0.6, 0.6)):
    lit, dark = bevel_maps(mask, radius, offset)
    lay(cv, solid(SIZE, light), lit, strength[0])
    lay(cv, solid(SIZE, shade), dark, strength[1])


def _scratches(cv, mask, seed, count, colour, opacity):
    rng = random.Random(seed)
    marks = []
    for _ in range(count):
        angle = rng.uniform(0, 360)
        radius = rng.uniform(300, 355)
        start = polar(CENTRE, radius, angle)
        end = polar(CENTRE, radius + rng.uniform(-6, 6), angle + rng.uniform(2.5, 7))
        marks.append(stroke_mask(SIZE, [start, end], rng.uniform(1.5, 3)))
    lay(cv, solid(SIZE, colour), mask_and(mask_union(*marks), mask), opacity)


def _rivets(cv):
    for k in range(8):
        centre = polar(CENTRE, 339, 22.5 + 45 * k)
        stud = disc_mask(SIZE, centre, 16)
        ramp = radial_ramp(SIZE, (centre[0] - 6, centre[1] - 6), 24)
        lay(cv, colorize(ramp, [(0, (214, 217, 228)), (0.55, (124, 127, 140)), (1, (30, 31, 38))]), stud)
        rim = mask_minus(stud, disc_mask(SIZE, centre, 13))
        lay(cv, solid(SIZE, (11, 11, 13)), rim, 0.8)
        lay(cv, solid(SIZE, (255, 255, 255)), disc_mask(SIZE, (centre[0] - 6, centre[1] - 7), 3.5), 0.7)


def paint_iron_ring(cv):
    outer, inner = disc_mask(SIZE, CENTRE, 360), disc_mask(SIZE, CENTRE, 318)
    ring = mask_minus(outer, inner)
    lay(cv, diagonal_ramp([(0, "#7C7F8C"), (1, "#3A3C44")], 380), ring)
    grain(cv, ring, seed=11, amount=0.7)
    _bevel(cv, ring, 7, 5)
    _scratches(cv, ring, 3, 26, (226, 230, 242), 0.30)
    lay(cv, solid(SIZE, (11, 11, 13)), mask_minus(outer, disc_mask(SIZE, CENTRE, 354)), 0.9)
    lay(cv, solid(SIZE, (11, 11, 13)), mask_minus(disc_mask(SIZE, CENTRE, 321), inner), 0.85)
    _rivets(cv)
    return ring


def paint_bronze_ring(cv):
    ring = mask_minus(disc_mask(SIZE, CENTRE, 318), disc_mask(SIZE, CENTRE, 296))
    lay(cv, diagonal_ramp([(0, "#B07A3C"), (1, "#6E4520")], 330), ring)
    grain(cv, ring, seed=21, amount=0.6)
    _bevel(cv, ring, 3.5, 3, light=(255, 226, 170), strength=(0.7, 0.55))
    ticks = []
    for k in range(48):
        long_tick = k % 4 == 0
        a, b = polar(CENTRE, 298 if long_tick else 306, 7.5 * k), polar(CENTRE, 316, 7.5 * k)
        ticks.append(stroke_mask(SIZE, [a, b], 5 if long_tick else 3.5))
    notch = mask_and(mask_union(*ticks), ring)
    lay(cv, solid(SIZE, (40, 22, 8)), notch, 0.75)
    lay(cv, solid(SIZE, (10, 8, 6)), mask_minus(disc_mask(SIZE, CENTRE, 298), disc_mask(SIZE, CENTRE, 294)), 0.85)
    return ring


def paint_face(cv):
    face = disc_mask(SIZE, CENTRE, 296)
    centre = (CENTRE[0] - 40, CENTRE[1] - 50)
    ramp = radial_ramp(SIZE, centre, 330)
    lay(cv, colorize(ramp, [(0, (44, 50, 62)), (0.55, (28, 31, 39)), (1, (14, 15, 19))]), face)
    grain(cv, face, seed=31, amount=0.35)
    vignette = mask_minus(face, blur(disc_mask(SIZE, CENTRE, 262), 22))
    lay(cv, solid(SIZE, (0, 0, 0)), vignette, 0.6)
    for radius, width, opacity in ((268, 3, 0.55), (205, 2, 0.28), (132, 2, 0.28)):
        engraved = mask_minus(disc_mask(SIZE, CENTRE, radius + width / 2), disc_mask(SIZE, CENTRE, radius - width / 2))
        lay(cv, solid(SIZE, hex_rgb("#B07A3C")), engraved, opacity)
    for k in range(32):
        a, b = polar(CENTRE, 276, 11.25 * k), polar(CENTRE, 288, 11.25 * k)
        lay(cv, solid(SIZE, hex_rgb("#B07A3C")), stroke_mask(SIZE, [a, b], 2.5), 0.45)
    return face
