"""Divider textures (DESIGN section 6.1 and 6.2): tinted arm and centre ornament."""
from .gfx import Sketch, cubic


def diamond(centre, half_diagonal):
    x, y = centre
    return [(x, y - half_diagonal), (x + half_diagonal, y),
            (x, y + half_diagonal), (x - half_diagonal, y)]


def draw_arm():
    """512x16 right arm: inner end x=0, outer needle tip x=511, centre line y=8."""
    sk = Sketch(512, 16)
    stroke = sk.brush().polygon([(0, 8 - 2.0), (511, 8 - 0.5), (511, 8 + 0.5), (0, 8 + 2.0)])
    sk.fill(stroke.faded_x(256, 1.0, 511, 0.0), 255)
    sk.fill(sk.brush().polygon(diamond((96, 8), 4.5)), 255)
    sk.fill(sk.brush().polygon(diamond((224, 8), 3)), 255, alpha=0.9)
    # Hairline occupies pixel row 13 exactly so it stays crisp after the downscale.
    hairline = sk.brush().polygon([(40, 13), (360, 13), (360, 14), (40, 14)])
    sk.fill(hairline.faded_x(40, 0.45, 360, 0.0), 255)
    return sk.render()


def _mirrored(points, centre_x=64):
    return [(2 * centre_x - x, y) for x, y in points]


def draw_centre():
    """128x32 centre ornament, symmetrical about x=64."""
    sk = Sketch(128, 32)
    cx, cy = 64, 16
    main = sk.brush().polygon(diamond((cx, cy), 10))
    sk.fill(main, 255)
    sk.cut(sk.brush().polygon(diamond((cx, cy), 4)))
    for side in (-1, 1):
        sk.fill(sk.brush().polygon(diamond((cx + side * 24, cy), 4)), 255)
        for x0, x1, fades in ((14, 20, False), (28, 46, True)):
            a, b = sorted((cx + side * x0, cx + side * x1))
            bar = sk.brush().polygon([(a, cy - 1.2), (b, cy - 1.2), (b, cy + 1.2), (a, cy + 1.2)])
            if fades:
                near, far = (a, b) if side > 0 else (b, a)
                bar = bar.faded_x(near, 1.0, far, 0.0)
            sk.fill(bar, 255)
        p0 = (cx + side * 46, 16)
        hook = cubic(p0, (cx + side * 54, 16), (cx + side * 58, 8), (cx + side * 52, 5))
        hook += [(cx + side * 50, 9)]
        sk.fill(sk.brush().stroke(hook, 1.6), 255, alpha=0.8)
    return sk.render()
