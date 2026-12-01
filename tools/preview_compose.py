"""Composites one dump of the REAL Announcer layout (tools/dump_layout.lua) with Pillow.

Nothing is re-derived here: font face and height, text, wrapped lines, colours,
shadow colour and offset, anchor points, texture sizes, texture coordinates and
alpha are what the add-on code decided. This module only converts UI units to
pixels (px = unit * physicalH / UIParentH) and rasterises.

SIMULATED: Pillow's FreeType rasteriser, a 1-pixel-at-1080p stroke standing in for
the client's OUTLINE flag, and the font's hhea ascent+descent as line height.
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

import preview_bridge as bridge

MEDIA = bridge.ROOT / "addon" / "Zoner" / "Media"
CAPTION = "SIMULATED PREVIEW \u2014 not an in-game screenshot"
LAYER_ORDER = {"BACKGROUND": 0, "BORDER": 1, "ARTWORK": 2, "OVERLAY": 3}

_texture_cache = {}


def _texture(name):
    if name not in _texture_cache:
        _texture_cache[name] = Image.open(MEDIA / name).convert("RGBA")
    return _texture_cache[name]


def outline_width(phys_h):
    """OUTLINE flag stand-in: one physical pixel at 1080p and below, scaled above."""
    return max(1.0, phys_h / 1080)


def _scaled_alpha(layer, factor):
    if factor >= 0.9999:
        return layer
    alpha = layer.getchannel("A").point(lambda value: round(value * factor))
    layer.putalpha(alpha)
    return layer


def _paste(canvas, layer, left, top):
    left, top = round(left), round(top)
    crop_left, crop_top = max(0, -left), max(0, -top)
    right, bottom = min(layer.width, canvas.width - left), min(layer.height, canvas.height - top)
    if right <= crop_left or bottom <= crop_top:
        return
    canvas.alpha_composite(layer.crop((crop_left, crop_top, right, bottom)), (left + crop_left, top + crop_top))


def _anchored_origin(point, x, y, w, h):
    """Top-left of a w x h box whose `point` sits at (x, y); y grows downward."""
    horizontal = {"LEFT": 0, "TOPLEFT": 0, "BOTTOMLEFT": 0, "RIGHT": 1, "TOPRIGHT": 1, "BOTTOMRIGHT": 1}.get(point, 0.5)
    vertical = {"TOP": 0, "TOPLEFT": 0, "TOPRIGHT": 0, "BOTTOM": 1, "BOTTOMLEFT": 1, "BOTTOMRIGHT": 1}.get(point, 0.5)
    return x - w * horizontal, y - h * vertical


def _draw_texture(canvas, part, centre, k, frame_alpha):
    width, height = part["w"] * k, part["h"] * k
    if width < 0.5 or height < 0.5:
        return
    left, right, top, bottom = part["texCoord"]
    source = _texture(part["file"])
    sw, sh = source.size
    box = (min(left, right) * sw, min(top, bottom) * sh, max(left, right) * sw, max(top, bottom) * sh)
    piece = source.crop((round(box[0]), round(box[1]), max(round(box[2]), round(box[0]) + 1), max(round(box[3]), round(box[1]) + 1)))
    if left > right:
        piece = piece.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    if top > bottom:
        piece = piece.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    piece = piece.resize((max(1, round(width)), max(1, round(height))), Image.Resampling.LANCZOS)
    r, g, b, a = part["vertex"] or [1, 1, 1, 1]
    tint = Image.new("RGBA", piece.size, (round(r * 255), round(g * 255), round(b * 255), 255))
    piece = ImageChops.multiply(piece, tint)
    piece = _scaled_alpha(piece, a * part["alpha"] * frame_alpha)
    px, py = centre[0] + part["point"]["x"] * k, centre[1] - part["point"]["y"] * k
    origin = _anchored_origin(part["point"]["point"], px, py, piece.width, piece.height)
    _paste(canvas, piece, *origin)


SUPERSAMPLE = 4  # text is rasterised at 4x and averaged down, so advances match the unhinted metrics the Lua layout used


def _draw_text(canvas, part, centre, k, phys_h, frame_alpha):
    path = bridge.font_path(part["face"])
    size = part["size"] * k
    ss = SUPERSAMPLE
    font = bridge.render_font(path, size * ss)
    stroke = outline_width(phys_h) * ss if part["flags"] and "OUTLINE" in part["flags"] else 0
    line_h = part["lineHeight"] * k
    pitch = line_h + (part.get("spacing") or 0) * k
    box_h = part["stringHeight"] * k
    px, py = centre[0] + part["point"]["x"] * k, centre[1] - part["point"]["y"] * k
    top = py - box_h / 2
    ascent = bridge.ascent(path, size)
    shadow_dx, shadow_dy = part["shadowOffset"][0] * k, -part["shadowOffset"][1] * k
    pad = int(stroke / ss + abs(shadow_dx) + abs(shadow_dy) + 4)
    widest = max(font.getlength(line) for line in part["lines"]) / ss
    layer_w, layer_h = round(widest) + 2 * pad, round(box_h) + 2 * pad
    layer = Image.new("RGBA", (layer_w * ss, layer_h * ss), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    sr, sg, sb, sa = part["shadowColour"]
    shadow = (round(sr * 255), round(sg * 255), round(sb * 255), round(sa * 255))
    cr, cg, cb = part["colour"][:3]
    fill = (round(cr * 255), round(cg * 255), round(cb * 255), 255)
    for index, line in enumerate(part["lines"]):
        x = pad + (widest - font.getlength(line) / ss) / 2
        baseline = pad + ascent + index * pitch
        draw.text(((x + shadow_dx) * ss, (baseline + shadow_dy) * ss), line, font=font, fill=shadow, anchor="ls",
                  stroke_width=stroke, stroke_fill=shadow)
    for index, line in enumerate(part["lines"]):
        x = pad + (widest - font.getlength(line) / ss) / 2
        baseline = pad + ascent + index * pitch
        draw.text((x * ss, baseline * ss), line, font=font, fill=fill, anchor="ls", stroke_width=stroke,
                  stroke_fill=(0, 0, 0, 255))
    layer = layer.resize((layer_w, layer_h), Image.Resampling.BOX)
    layer = _scaled_alpha(layer, part["alpha"] * frame_alpha)
    _paste(canvas, layer, px - layer.width / 2, top - pad)


def draw_announcement(canvas, snapshot, screen):
    """Draw one snapshot (a frame of the dump) onto `canvas` in place."""
    ui_w, ui_h, phys_h = screen
    k = phys_h / ui_h
    centre = (canvas.width / 2 + snapshot["anchor"]["x"] * k, canvas.height / 2 - snapshot["anchor"]["y"] * k)
    parts = [p for p in snapshot["parts"] if p["shown"] and p["alpha"] > 0.002]
    parts.sort(key=lambda p: LAYER_ORDER.get(p["layer"], 3) if p["kind"] == "texture" else 3)
    for part in parts:
        if part["kind"] == "texture":
            _draw_texture(canvas, part, centre, k, snapshot["frameAlpha"])
        else:
            _draw_text(canvas, part, centre, k, phys_h, snapshot["frameAlpha"])


def part(snapshot, name):
    return next(p for p in snapshot["parts"] if p["name"] == name)


def add_caption(image, detail=""):
    """The mandatory caption strip, bottom-left, legible at any canvas size."""
    scale = max(image.width / 1920, 0.65)
    font = ImageFont.truetype(str(bridge.UI_FONT_BOLD), round(15 * scale))
    text = CAPTION + (("   |   " + detail) if detail else "")
    pad = round(8 * scale)
    width = round(font.getlength(text)) + 2 * pad
    height = round(26 * scale)
    strip = Image.new("RGBA", (width, height), (8, 8, 12, 215))
    ImageDraw.Draw(strip).text((pad, height / 2), text, font=font, fill=(255, 232, 160, 255), anchor="lm")
    image.alpha_composite(strip, (0, image.height - height))
    return image
