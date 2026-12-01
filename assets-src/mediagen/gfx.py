"""Raster toolkit shared by the Zoner media generators (Pillow only, no numpy).

Everything here is deterministic (no randomness at all).
"""
import math
import re
import struct

from PIL import Image, ImageChops, ImageDraw

# ---------------------------------------------------------------------------
# TGA output
# ---------------------------------------------------------------------------

# Descriptor 0x28 = 8 alpha bits + top-left origin; identical to Baggler's
# shipped baggler-icon.tga, which is known to load in this client.
TGA_DESCRIPTOR = 0x28


def write_tga(path, image):
    """Write an RGBA image as an uncompressed 32-bit BGRA truecolor TGA (type 2)."""
    rgba = image.convert("RGBA")
    width, height = rgba.size
    header = struct.pack(
        "<BBBHHBHHHHBB",
        0, 0, 2,          # no image id, no colour map, uncompressed truecolor
        0, 0, 0,          # colour map spec (unused)
        0, 0,             # x / y origin
        width, height,
        32, TGA_DESCRIPTOR,
    )
    with open(path, "wb") as handle:
        handle.write(header)
        handle.write(rgba.tobytes("raw", "BGRA"))


def hex_rgb(value):
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


# ---------------------------------------------------------------------------
# Geometry helpers (all coordinates are floats in the caller's grid)
# ---------------------------------------------------------------------------

def cubic(p0, p1, p2, p3, steps=48):
    points = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        points.append((
            u ** 3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t ** 3 * p3[0],
            u ** 3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t ** 3 * p3[1],
        ))
    return points


def quadratic(p0, p1, p2, steps=32):
    points = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        points.append((
            u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
            u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1],
        ))
    return points


def parse_path(d, steps=48):
    """Flatten an absolute-coordinate SVG-style path (M L C Q Z) into one point list."""
    tokens = re.findall(r"[A-Za-z]|-?\d+(?:\.\d+)?", d)
    points, i, cmd = [], 0, None
    while i < len(tokens):
        if tokens[i].isalpha():
            cmd = tokens[i]
            i += 1
            if cmd == "Z":
                continue
        if cmd in ("M", "L"):
            points.append((float(tokens[i]), float(tokens[i + 1])))
            i += 2
        elif cmd == "C":
            ctrl = [(float(tokens[i + 2 * k]), float(tokens[i + 2 * k + 1])) for k in range(3)]
            points.extend(cubic(points[-1], *ctrl, steps=steps)[1:])
            i += 6
        elif cmd == "Q":
            ctrl = [(float(tokens[i + 2 * k]), float(tokens[i + 2 * k + 1])) for k in range(2)]
            points.extend(quadratic(points[-1], *ctrl, steps=steps)[1:])
            i += 4
        else:
            raise ValueError("unsupported path command %r" % cmd)
    return points


def scale_about(points, centre, factor):
    return [(centre[0] + (x - centre[0]) * factor, centre[1] + (y - centre[1]) * factor)
            for x, y in points]


def polar(centre, radius, degrees):
    a = math.radians(degrees)
    return (centre[0] + radius * math.cos(a), centre[1] + radius * math.sin(a))


def star_points(centre, tips, inner_radius, start_degrees=-90.0):
    """Star whose outer vertices sit at len(tips) equal angles; tips = radius per point."""
    count = len(tips)
    points = []
    for k in range(count):
        base = start_degrees + 360.0 * k / count
        points.append(polar(centre, tips[k], base))
        points.append(polar(centre, inner_radius, base + 180.0 / count))
    return points


def rounded_triangle(a, b, c, radius):
    """Return (inset_triangle, radius): fill + stroke 2*radius with round joins rounds the corners."""
    la = math.dist(b, c)
    lb = math.dist(a, c)
    lc = math.dist(a, b)
    perimeter = la + lb + lc
    incentre = ((la * a[0] + lb * b[0] + lc * c[0]) / perimeter,
                (la * a[1] + lb * b[1] + lc * c[1]) / perimeter)
    s = perimeter / 2
    area = math.sqrt(s * (s - la) * (s - lb) * (s - lc))
    inradius = area / s
    factor = (inradius - radius) / inradius
    return scale_about([a, b, c], incentre, factor)


# ---------------------------------------------------------------------------
# Supersampled mask sketching for the white/grey glyph textures
# ---------------------------------------------------------------------------

class Brush:
    """A 1-channel mask being drawn in final-pixel coordinates at supersampled resolution."""

    def __init__(self, sketch, mask=None):
        self.sketch = sketch
        self.mask = mask if mask is not None else Image.new("L", sketch.canvas.size, 0)
        self._draw = ImageDraw.Draw(self.mask)

    def _p(self, point):
        s = self.sketch.scale
        return (point[0] * s, point[1] * s)

    def polygon(self, points, value=255):
        self._draw.polygon([self._p(p) for p in points], fill=value)
        return self

    def disc(self, centre, radius, value=255):
        s = self.sketch.scale
        cx, cy = self._p(centre)
        self._draw.ellipse((cx - radius * s, cy - radius * s, cx + radius * s, cy + radius * s), fill=value)
        return self

    def ring(self, centre, radius, width, value=255):
        s = self.sketch.scale
        cx, cy = self._p(centre)
        r_out, r_in = (radius + width / 2) * s, (radius - width / 2) * s
        self._draw.ellipse((cx - r_out, cy - r_out, cx + r_out, cy + r_out), fill=value)
        self._draw.ellipse((cx - r_in, cy - r_in, cx + r_in, cy + r_in), fill=0)
        return self

    def stroke(self, points, width, round_ends=True, closed=False, value=255):
        """Polyline with constant width (float) or a per-point width list; round joins."""
        widths = width if isinstance(width, (list, tuple)) else [width] * len(points)
        pts = list(points) + ([points[0]] if closed else [])
        wds = list(widths) + ([widths[0]] if closed else [])
        for i in range(len(pts) - 1):
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            length = math.hypot(x1 - x0, y1 - y0)
            if length == 0:
                continue
            nx, ny = -(y1 - y0) / length, (x1 - x0) / length
            h0, h1 = wds[i] / 2, wds[i + 1] / 2
            self.polygon([(x0 + nx * h0, y0 + ny * h0), (x1 + nx * h1, y1 + ny * h1),
                          (x1 - nx * h1, y1 - ny * h1), (x0 - nx * h0, y0 - ny * h0)], value)
        if round_ends or closed:
            for p, w in zip(pts, wds):
                self.disc(p, w / 2, value)
        return self

    def clipped_to(self, other):
        return Brush(self.sketch, ImageChops.multiply(self.mask, other.mask))

    def scaled(self, factor):
        """Mask with every value multiplied by factor (0..1)."""
        return Brush(self.sketch, self.mask.point(lambda v: int(round(v * factor))))

    def faded_x(self, x0, a0, x1, a1):
        """Multiply by an alpha ramp that runs linearly from a0 at x0 to a1 at x1 (clamped)."""
        s = self.sketch
        width = self.mask.size[0]
        row = bytes(
            max(0, min(255, int(round(255 * (a0 + (a1 - a0) * min(1.0, max(0.0, ((px + 0.5) / s.scale - x0) / (x1 - x0))))))))
            for px in range(width))
        ramp = Image.frombytes("L", (width, 1), row).resize(self.mask.size, Image.Resampling.NEAREST)
        return Brush(self.sketch, ImageChops.multiply(self.mask, ramp))


class Sketch:
    """RGBA canvas in final-pixel units, drawn at `scale`x and reduced with a box filter."""

    def __init__(self, width, height, scale=8):
        self.width, self.height, self.scale = width, height, scale
        self.canvas = Image.new("RGBA", (width * scale, height * scale), (0, 0, 0, 0))

    def brush(self):
        return Brush(self)

    def fill(self, brush, value, alpha=1.0):
        """Paint grey level `value` (0-255) through the brush mask, composited over what exists."""
        mask = brush.mask if alpha == 1.0 else brush.scaled(alpha).mask
        layer = Image.new("RGBA", self.canvas.size, (value, value, value, 0))
        layer.putalpha(mask)
        self.canvas.alpha_composite(layer)

    def cut(self, brush):
        """Punch the brush shape out of the canvas (alpha 0)."""
        r, g, b, a = self.canvas.split()
        a = ImageChops.multiply(a, ImageChops.invert(brush.mask))
        self.canvas = Image.merge("RGBA", (r, g, b, a))

    def render(self):
        # Pillow reduces RGBA through premultiplied alpha, so no dark fringes appear.
        return self.canvas.resize((self.width, self.height), Image.Resampling.BOX)
