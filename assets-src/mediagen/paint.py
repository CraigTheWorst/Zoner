"""Painterly raster toolkit for the full-colour icon (Pillow only, seeded noise)."""
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter


_RAMP_PAD = 4096


def linear_ramp(size, p0, p1):
    """L image: 0 at p0, 255 at p1, clamped, linear along p0->p1."""
    (x0, y0), (x1, y1) = p0, p1
    dx, dy = x1 - x0, y1 - y0
    length2 = dx * dx + dy * dy
    source = Image.new("L", (256, _RAMP_PAD + 512), 0)
    source.paste(Image.linear_gradient("L"), (0, _RAMP_PAD))
    source.paste(255, (0, _RAMP_PAD + 256, 256, _RAMP_PAD + 512))
    coeffs = (0, 0, 128,
              255 * dx / length2, 255 * dy / length2,
              _RAMP_PAD - 255 * (x0 * dx + y0 * dy) / length2)
    return source.transform(size, Image.Transform.AFFINE, coeffs, Image.Resampling.BILINEAR, fillcolor=255)


def radial_ramp(size, centre, radius_x, radius_y=None):
    """L image: 0 at centre, 255 at the ellipse radius, clamped."""
    radius_y = radius_y or radius_x
    source = Image.radial_gradient("L")  # 0 at centre, ~180 on the inscribed circle
    kx, ky = 128.0 / radius_x, 128.0 / radius_y
    coeffs = (kx, 0, 128 - centre[0] * kx, 0, ky, 128 - centre[1] * ky)
    ramp = source.transform(size, Image.Transform.AFFINE, coeffs, Image.Resampling.BILINEAR, fillcolor=255)
    return ramp.point(lambda v: min(255, int(round(v * 255 / 180.3))))


def colorize(ramp, stops):
    """Map an L ramp to RGBA through [(t 0..1, (r,g,b[,a])), ...] colour stops."""
    stops = sorted(stops, key=lambda s: s[0])
    lut = [[], [], [], []]
    for v in range(256):
        t = v / 255.0
        for i in range(len(stops) - 1):
            (t0, c0), (t1, c1) = stops[i], stops[i + 1]
            if t <= t1 or i == len(stops) - 2:
                f = 0.0 if t1 == t0 else min(1.0, max(0.0, (t - t0) / (t1 - t0)))
                c0 = tuple(c0) + (255,) * (4 - len(c0))
                c1 = tuple(c1) + (255,) * (4 - len(c1))
                for ch in range(4):
                    lut[ch].append(int(round(c0[ch] + (c1[ch] - c0[ch]) * f)))
                break
    return Image.merge("RGBA", [ramp.point(lut[ch]) for ch in range(4)])


def solid(size, rgb, alpha=255):
    return Image.new("RGBA", size, tuple(rgb) + (alpha,))


def noise(size, seed, cells=(6, 14, 34, 90), weights=(0.45, 0.30, 0.17, 0.08)):
    """Seeded multi-octave value noise as an L image centred on mid grey."""
    rng = random.Random(seed)
    result = Image.new("L", size, 128)
    for cell, weight in zip(cells, weights):
        small = (max(2, size[0] // cell), max(2, size[1] // cell))
        octave = Image.frombytes("L", small, rng.randbytes(small[0] * small[1]))
        result = Image.blend(result, octave.resize(size, Image.Resampling.BICUBIC), weight + 0.0)
    return result


def blur(image, radius):
    return image.filter(ImageFilter.GaussianBlur(radius))


def scaled_mask(mask, factor):
    return mask.point(lambda v: max(0, min(255, int(round(v * factor)))))


def mask_union(*masks):
    result = masks[0]
    for other in masks[1:]:
        result = ImageChops.lighter(result, other)
    return result


def mask_minus(a, b):
    return ImageChops.subtract(a, b)


def mask_and(a, b):
    return ImageChops.multiply(a, b)


def shape_mask(size, draw_fn, supersample=2):
    """Draw with draw_fn(ImageDraw, k) where k scales coordinates; returns an antialiased L mask."""
    big = Image.new("L", (size[0] * supersample, size[1] * supersample), 0)
    draw_fn(ImageDraw.Draw(big), supersample)
    return big.resize(size, Image.Resampling.BOX)


def bevel_maps(mask, radius, offset, gain=2.2):
    """(light, shade) L maps for a top-left lit raised edge of `mask`, confined to the mask."""
    height = blur(mask, radius)
    shifted = ImageChops.offset(height, -offset, -offset)
    light = scaled_mask(mask_minus(shifted, height), gain)
    shade = scaled_mask(mask_minus(height, shifted), gain)
    return mask_and(light, mask), mask_and(shade, mask)


def lay(canvas, source, mask=None, opacity=1.0):
    """Composite an RGBA/RGB source over canvas through an optional mask (in place)."""
    layer = source.convert("RGBA")
    alpha = layer.getchannel("A")
    if mask is not None:
        alpha = ImageChops.multiply(alpha, mask)
    if opacity != 1.0:
        alpha = scaled_mask(alpha, opacity)
    layer.putalpha(alpha)
    canvas.alpha_composite(layer)


def screen_lay(canvas, rgb, mask, opacity=1.0):
    """Additive-looking glow: screen-blend a colour through mask onto the canvas colour, keep alpha growing."""
    mask = scaled_mask(mask, opacity)
    colour = Image.new("RGB", canvas.size, tuple(rgb))
    base = canvas.convert("RGB")
    screened = ImageChops.screen(base, colour)
    mixed = Image.composite(screened, base, mask)
    r, g, b = mixed.split()
    alpha = ImageChops.lighter(canvas.getchannel("A"), mask)
    canvas.paste(Image.merge("RGBA", (r, g, b, alpha)))


def tint_multiply(canvas, rgb, mask, opacity=1.0):
    """Darken/tint canvas colour under mask by multiplying with rgb (alpha untouched)."""
    mask = scaled_mask(mask, opacity)
    base = canvas.convert("RGB")
    multiplied = ImageChops.multiply(base, Image.new("RGB", canvas.size, tuple(rgb)))
    mixed = Image.composite(multiplied, base, ImageChops.multiply(mask, canvas.getchannel("A")))
    r, g, b = mixed.split()
    canvas.paste(Image.merge("RGBA", (r, g, b, canvas.getchannel("A"))))


def grain(canvas, mask, seed, amount=0.5, cells=(3, 8, 20, 60)):
    """Soft-light a seeded noise texture into the canvas colour under `mask` (alpha untouched)."""
    texture = noise(canvas.size, seed, cells=cells, weights=(0.5, 0.3, 0.15, 0.05)).convert("RGB")
    base = canvas.convert("RGB")
    lit = ImageChops.soft_light(base, texture)
    mixed = Image.composite(lit, base, scaled_mask(mask, amount))
    r, g, b = mixed.split()
    canvas.paste(Image.merge("RGBA", (r, g, b, canvas.getchannel("A"))))


def disc_mask(size, centre, radius):
    def draw(d, k):
        d.ellipse(((centre[0] - radius) * k, (centre[1] - radius) * k,
                   (centre[0] + radius) * k, (centre[1] + radius) * k), fill=255)
    return shape_mask(size, draw)


def polygon_mask(size, points):
    return shape_mask(size, lambda d, k: d.polygon([(x * k, y * k) for x, y in points], fill=255))


def stroke_mask(size, points, width):
    def draw(d, k):
        d.line([(x * k, y * k) for x, y in points], fill=255, width=max(1, round(width * k)), joint="curve")
        for x, y in (points[0], points[-1]):
            d.ellipse(((x - width / 2) * k, (y - width / 2) * k, (x + width / 2) * k, (y + width / 2) * k), fill=255)
    return shape_mask(size, draw)
