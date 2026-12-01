"""Procedural, deliberately illustrative game-like backdrops for the SIMULATED previews.

Pillow only (no numpy). Everything is drawn in proportions of the canvas, so any
resolution works, and seeded, so the output is reproducible. They are stand-ins
for "bright snow", "dark forest", "bright sky", "mid-tone desert" and "busy city"
behind the text (DESIGN 4 contrast notes), not screenshots of anything.
"""
import math
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

NAMES = ("snow", "forest", "sky", "desert", "city")


def _mix(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def _vertical_gradient(w, h, stops):
    """stops: [(position 0-1, (r, g, b)), ...] ascending."""
    img = Image.new("RGB", (w, h))
    draw = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(h - 1, 1)
        for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
            if t <= p1:
                colour = _mix(c0, c1, (t - p0) / max(p1 - p0, 1e-9))
                break
        else:
            colour = stops[-1][1]
        draw.line([(0, y), (w, y)], fill=colour)
    return img


def _ridge(rng, w, base, amplitude, roughness=0.55, points=9):
    """Midpoint-displacement skyline as a list of (x, y) in pixels."""
    heights = [rng.uniform(-1, 1), rng.uniform(-1, 1)]
    spread = 1.0
    for _ in range(points):
        spread *= roughness
        refined = []
        for left, right in zip(heights, heights[1:]):
            refined += [left, (left + right) / 2 + rng.uniform(-spread, spread)]
        heights = refined + [heights[-1]]
    n = len(heights) - 1
    return [(w * i / n, base - amplitude * heights[i]) for i in range(n + 1)]


def _fill_ridge(img, ridge, colour, bottom):
    ImageDraw.Draw(img).polygon(ridge + [(ridge[-1][0], bottom), (ridge[0][0], bottom)], fill=colour)


def _grain(img, rng, strength):
    w, h = img.size
    noise = Image.effect_noise((w, h), 48).convert("RGB")
    noise = ImageChops.add(noise, Image.new("RGB", (w, h), (0, 0, 0)))
    return Image.blend(img, ImageChops.overlay(img, noise), strength)


def _glow(size, centre, radius, colour, strength):
    """Soft radial light as an RGB layer to ImageChops.add onto an image."""
    layer = Image.new("RGB", size, (0, 0, 0))
    ImageDraw.Draw(layer).ellipse([centre[0] - radius, centre[1] - radius, centre[0] + radius, centre[1] + radius],
                                  fill=tuple(round(c * strength) for c in colour))
    return layer.filter(ImageFilter.GaussianBlur(radius * 0.55))


def _conifer(draw, x, base, height, colour):
    tiers = 5
    for tier in range(tiers):
        y_bottom = base - height * 0.06 - tier * height * 0.17
        half = height * 0.20 * (1 - tier / tiers * 0.85)
        draw.polygon([(x, y_bottom - height * 0.28), (x - half, y_bottom), (x + half, y_bottom)], fill=colour)
    draw.rectangle([x - height * 0.012, base - height * 0.07, x + height * 0.012, base], fill=colour)


def snow(w, h, seed=1):
    rng = random.Random(seed)
    img = _vertical_gradient(w, h, [(0, (176, 200, 226)), (0.5, (214, 227, 240)), (0.62, (236, 242, 248))])
    for base, amp, lit, shaded in [(0.52, 0.22, (206, 219, 236), (160, 180, 210)), (0.60, 0.15, (226, 234, 245), (188, 203, 226)),
                                   (0.68, 0.09, (240, 245, 250), (214, 224, 238))]:
        ridge = _ridge(rng, w, h * base, h * amp, 0.62, 8)
        top = int(min(y for _, y in ridge))
        mountain = img.copy()
        mountain.paste(_vertical_gradient(w, h - top, [(0, lit), (1, shaded)]), (0, top))  # light peaks, hazy feet
        cut = Image.new("L", (w, h), 0)
        ImageDraw.Draw(cut).polygon(ridge + [(w, h), (0, h)], fill=255)
        img.paste(mountain, (0, 0), cut)
    snowfield = _ridge(rng, w, h * 0.78, h * 0.035, 0.5, 7)
    _fill_ridge(img, snowfield, (240, 245, 250), h)
    draw = ImageDraw.Draw(img, "RGBA")
    for x in rng.sample(range(int(w * 0.05), int(w * 0.95)), 9):
        _conifer(draw, x, h * rng.uniform(0.80, 0.97), h * rng.uniform(0.06, 0.16), (36, 62, 58, 255))
    for _ in range(int(w * h / 9000)):
        x, y, r = rng.uniform(0, w), rng.uniform(0, h), rng.uniform(1, 2.6) * h / 1080
        draw.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, 190))
    return _grain(img, rng, 0.18)


def forest(w, h, seed=2):
    rng = random.Random(seed)
    img = _vertical_gradient(w, h, [(0, (24, 44, 40)), (0.55, (20, 38, 30)), (1, (10, 20, 14))])
    for layer in range(6):
        depth = layer / 5
        tone = _mix((34, 62, 52), (8, 18, 12), depth)
        base = h * (0.52 + 0.075 * layer)
        for _ in range(26 + layer * 6):
            _conifer(ImageDraw.Draw(img), rng.uniform(-0.03, 1.03) * w, base + rng.uniform(0, h * 0.03),
                     h * (0.20 + 0.075 * layer) * rng.uniform(0.75, 1.15), tone)
        if layer < 4:  # mist between the layers
            mist = Image.new("RGB", (w, h), (0, 0, 0))
            ImageDraw.Draw(mist).rectangle([0, base - h * 0.05, w, base + h * 0.07], fill=(24, 40, 38))
            img = ImageChops.add(img, mist.filter(ImageFilter.GaussianBlur(h * 0.05)))
    for k in range(5):  # light shafts
        x = w * (0.18 + 0.17 * k)
        shaft = Image.new("RGB", (w, h), (0, 0, 0))
        ImageDraw.Draw(shaft).polygon([(x, 0), (x + w * 0.05, 0), (x + w * 0.16, h), (x - w * 0.02, h)], fill=(20, 28, 22))
        img = ImageChops.add(img, shaft.filter(ImageFilter.GaussianBlur(h * 0.03)))
    return _grain(img, rng, 0.16)


def sky(w, h, seed=3):
    rng = random.Random(seed)
    img = _vertical_gradient(w, h, [(0, (88, 142, 208)), (0.5, (120, 172, 226)), (0.85, (190, 222, 246)), (1, (214, 234, 248))])
    img = ImageChops.add(img, _glow((w, h), (w * 0.72, h * 0.22), h * 0.30, (255, 244, 214), 0.55))
    clouds = Image.new("L", (w, h), 0)
    cd = ImageDraw.Draw(clouds)
    for _ in range(46):
        cx, cy = rng.uniform(0, w), rng.uniform(h * 0.12, h * 0.85)
        size = rng.uniform(0.025, 0.07) * h
        for _ in range(8):
            ox, oy = rng.uniform(-2.2, 2.2) * size, rng.uniform(-0.3, 0.3) * size
            r = size * rng.uniform(0.5, 1.0)
            cd.ellipse([cx + ox - r * 1.4, cy + oy - r, cx + ox + r * 1.4, cy + oy + r], fill=rng.randint(170, 245))
    clouds = clouds.filter(ImageFilter.GaussianBlur(h * 0.006))
    shade = _vertical_gradient(w, h, [(0, (255, 255, 255)), (1, (190, 208, 232))])
    img = Image.composite(shade, img, clouds)
    return _grain(img, rng, 0.10)


def desert(w, h, seed=4):
    rng = random.Random(seed)
    img = _vertical_gradient(w, h, [(0, (214, 160, 104)), (0.42, (242, 206, 148)), (0.5, (236, 196, 134))])
    img = ImageChops.add(img, _glow((w, h), (w * 0.3, h * 0.42), h * 0.34, (255, 214, 140), 0.5))
    for base, amp, tone in [(0.48, 0.07, (186, 128, 92)), (0.52, 0.05, (168, 112, 80))]:
        mesa = _ridge(rng, w, h * base, h * amp, 0.3, 6)
        flat = [(x, max(y, h * (base - amp * 0.8))) for x, y in mesa]  # flat-topped mesas
        _fill_ridge(img, flat, tone, h)
    for k, (base, tone, shade) in enumerate([(0.62, (222, 184, 126), (196, 150, 98)), (0.72, (232, 196, 138), (206, 160, 106)),
                                              (0.84, (218, 178, 120), (184, 140, 92)), (0.96, (206, 164, 108), (170, 126, 84))]):
        dune = _ridge(rng, w, h * base, h * 0.05, 0.5, 6)
        _fill_ridge(img, dune, tone, h)
        draw = ImageDraw.Draw(img, "RGBA")
        for (x0, y0), (x1, y1) in zip(dune, dune[1:]):
            draw.polygon([(x0, y0), (x1, y1), (x1, y1 + h * 0.07), (x0, y0 + h * 0.07)], fill=shade + (60,))
    draw = ImageDraw.Draw(img, "RGBA")
    for _ in range(3):  # cacti silhouettes
        x, base = rng.uniform(0.1, 0.9) * w, h * rng.uniform(0.80, 0.95)
        s = h * rng.uniform(0.08, 0.14)
        draw.rounded_rectangle([x - s * 0.06, base - s, x + s * 0.06, base], radius=s * 0.05, fill=(70, 80, 50, 255))
        draw.rounded_rectangle([x - s * 0.3, base - s * 0.6, x - s * 0.18, base - s * 0.3], radius=s * 0.05, fill=(70, 80, 50, 255))
        draw.rounded_rectangle([x + s * 0.18, base - s * 0.75, x + s * 0.3, base - s * 0.4], radius=s * 0.05, fill=(70, 80, 50, 255))
    return _grain(img, rng, 0.2)


def city(w, h, seed=5):
    rng = random.Random(seed)
    img = _vertical_gradient(w, h, [(0, (70, 62, 84)), (0.4, (150, 112, 100)), (0.62, (222, 168, 116))])
    draw = ImageDraw.Draw(img, "RGBA")
    # Two rows of buildings leaning towards a vanishing point; windows, roofs, banners.
    vx, vy = w * 0.5, h * 0.55
    for row, (x_start, step, tone) in enumerate([(0.0, 1, (64, 52, 60)), (1.0, -1, (58, 48, 56))]):
        x = w * x_start
        width_total = 0
        while width_total < w * 0.46:
            bw = rng.uniform(0.07, 0.13) * w
            bh = rng.uniform(0.35, 0.78) * h
            left, right = (x, x + bw * step) if step > 0 else (x - bw, x)
            colour = _mix(tone, (88, 72, 76), rng.random() * 0.6)
            top = h * 0.62 - bh
            draw.rectangle([left, top, right, h * 0.72], fill=colour + (255,))
            draw.polygon([(left - bw * 0.04, top), ((left + right) / 2, top - bh * 0.14), (right + bw * 0.04, top)], fill=_mix(colour, (120, 56, 50), 0.5) + (255,))
            cols, rows = max(2, int(bw / (h * 0.045))), int(bh / (h * 0.06))
            for cx in range(cols):
                for cy in range(rows):
                    wx = left + bw * (cx + 0.5) / cols - h * 0.012
                    wy = top + h * 0.02 + cy * h * 0.06
                    lit = rng.random() < 0.55
                    draw.rectangle([wx, wy, wx + h * 0.024, wy + h * 0.034], fill=(255, 210, 120, 230) if lit else (30, 28, 40, 255))
            x = x + bw * step
            width_total += bw
    draw.polygon([(0, h * 0.72), (w, h * 0.72), (w, h), (0, h)], fill=(96, 84, 84, 255))  # street
    for _ in range(260):  # cobbles
        cx, cy = rng.uniform(0, w), rng.uniform(h * 0.73, h)
        s = h * (0.006 + 0.04 * (cy / h - 0.72))
        draw.ellipse([cx - s * 1.5, cy - s, cx + s * 1.5, cy + s], fill=(rng.randint(70, 130),) * 3 + (200,))
    for _ in range(46):  # crowd silhouettes and stalls
        px, py = rng.uniform(0.04, 0.96) * w, rng.uniform(0.76, 0.98) * h
        s = h * (0.04 + 0.12 * (py / h - 0.72))
        colour = (rng.randint(20, 90), rng.randint(20, 70), rng.randint(20, 70), 255)
        draw.ellipse([px - s * 0.18, py - s * 1.0, px + s * 0.18, py - s * 0.64], fill=colour)
        draw.polygon([(px - s * 0.3, py), (px - s * 0.22, py - s * 0.66), (px + s * 0.22, py - s * 0.66), (px + s * 0.3, py)], fill=colour)
    for k in range(5):  # market awnings
        ax, ay = w * (0.1 + 0.2 * k), h * rng.uniform(0.70, 0.76)
        draw.polygon([(ax, ay), (ax + w * 0.12, ay), (ax + w * 0.13, ay + h * 0.04), (ax - w * 0.01, ay + h * 0.04)],
                     fill=rng.choice([(180, 58, 52, 255), (62, 94, 160, 255), (196, 160, 60, 255)]))
    for k in range(7):  # lamps
        lx, ly = w * (0.06 + 0.14 * k), h * 0.62
        img = ImageChops.add(img, _glow((w, h), (lx, ly), h * 0.07, (255, 190, 100), 0.6))
        draw = ImageDraw.Draw(img, "RGBA")
        draw.line([(lx, ly), (lx, h * 0.76)], fill=(30, 26, 30, 255), width=max(2, h // 300))
    return _grain(img, rng, 0.16)


def make(name, w, h):
    return {"snow": snow, "forest": forest, "sky": sky, "desert": desert, "city": city}[name](w, h).convert("RGBA")
