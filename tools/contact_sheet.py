"""Render all generated textures, tinted per DESIGN section 4, over snow / forest / sky (SIMULATED).

Usage (project root):  /usr/bin/python3 tools/contact_sheet.py
Output: assets-src/media-contact-sheet-SIMULATED.png  (2x)
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
MEDIA = os.path.join(ROOT, "addon", "Zoner", "Media")
OUT = os.path.join(ROOT, "assets-src", "media-contact-sheet-SIMULATED.png")
ZOOM = 2

BACKGROUNDS = [("snow", "#EEF3F8"), ("dark forest", "#14231A"), ("sky", "#6FA6DC")]
# (theme, accent hex, emblem file)
THEMES = [
    ("alliance", "#E6BE55", "emblem-alliance"),
    ("horde", "#CF8A4A", "emblem-horde"),
    ("contested", "#E6B94A", "emblem-contested"),
    ("sanctuary", "#D8E0E9", "emblem-sanctuary"),
    ("neutral", "#C9B05F", "emblem-neutral"),
    ("ffa/combat", "#D9382E", "emblem-contested"),
]
DANGER = "#FF9A3C"
DANGER_SHADOW = "#6B120C"


def rgb(hex_value):
    h = hex_value.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def load(name):
    return Image.open(os.path.join(MEDIA, name + ".tga")).convert("RGBA")


def tint(image, hex_value):
    r, g, b, a = image.split()
    cr, cg, cb = rgb(hex_value)
    return Image.merge("RGBA", (r.point(lambda v: v * cr // 255), g.point(lambda v: v * cg // 255),
                                b.point(lambda v: v * cb // 255), a))


def paste_over(canvas, image, xy, shadow=None):
    if shadow:
        under = tint(image, shadow)
        under.putalpha(image.getchannel("A").point(lambda v: v * 6 // 10))
        canvas.alpha_composite(under, (xy[0] + 2, xy[1] + 2))
    canvas.alpha_composite(image, xy)


def band(label, colour, font):
    arm, centre = load("divider-arm"), load("divider-centre")
    width, height = 1750, 300
    canvas = Image.new("RGBA", (width, height), rgb(colour) + (255,))
    label_colour = (20, 20, 20, 255) if colour == "#EEF3F8" else (235, 235, 235, 255)
    ImageDraw.Draw(canvas).text((8, 4), label, fill=label_colour, font=font)
    x = 20
    for _, accent, emblem in THEMES:
        e = load(emblem)
        paste_over(canvas, tint(e, accent), (x, 28), "#000000")
        paste_over(canvas, tint(e.resize((56, 56), Image.Resampling.LANCZOS), accent), (x + 136, 28), "#000000")
        x += 200
    danger = load("danger-mark")
    paste_over(canvas, tint(danger, DANGER), (x, 28), DANGER_SHADOW)
    paste_over(canvas, tint(danger.resize((22, 22), Image.Resampling.LANCZOS), DANGER), (x + 76, 28), DANGER_SHADOW)
    icon, header = load("zoner-icon"), load("zoner-header")
    canvas.alpha_composite(icon, (x + 120, 28))
    canvas.alpha_composite(header.resize((24, 24), Image.Resampling.LANCZOS), (x + 120, 168))
    canvas.alpha_composite(header, (x + 150, 168))
    for row, (_, accent, _e) in enumerate((THEMES[0], THEMES[1])):
        y = 176 + row * 60
        centre_x = 600
        paste_over(canvas, tint(arm.transpose(Image.Transpose.FLIP_LEFT_RIGHT), accent),
                   (centre_x - 64 - 512, y), "#000000")
        paste_over(canvas, tint(centre, accent), (centre_x - 64, y - 8), "#000000")
        paste_over(canvas, tint(arm, accent), (centre_x + 64, y), "#000000")
    return canvas


def main():
    font = ImageFont.load_default(14)
    bands = [band(name, colour, font) for name, colour in BACKGROUNDS]
    sheet = Image.new("RGBA", (bands[0].width, sum(b.height for b in bands)))
    y = 0
    for b in bands:
        sheet.alpha_composite(b, (0, y))
        y += b.height
    sheet = sheet.resize((sheet.width * ZOOM, sheet.height * ZOOM), Image.Resampling.LANCZOS)
    sheet.convert("RGB").save(OUT)
    print("wrote", os.path.relpath(OUT, ROOT), sheet.size)


if __name__ == "__main__":
    main()
