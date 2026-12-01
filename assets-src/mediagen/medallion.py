"""Compose the Zoner medallion at 1024x1024 and derive the 128 icon and 64 header (DESIGN 6.8, 6.9)."""
from PIL import Image

from .icon_body import SIZE, paint_bronze_ring, paint_face, paint_iron_ring
from .icon_core import paint_bezel, paint_gem, paint_rose
from .icon_extras import paint_contact_shadow, paint_rim_light, paint_strap, paint_wisps


def render_master(with_strap_and_wisps=True):
    canvas = Image.new("RGBA", SIZE, (0, 0, 0, 0))
    paint_contact_shadow(canvas)
    if with_strap_and_wisps:
        paint_strap(canvas)
    paint_iron_ring(canvas)
    paint_bronze_ring(canvas)
    paint_face(canvas)
    paint_rose(canvas)
    paint_bezel(canvas)
    paint_gem(canvas)
    paint_rim_light(canvas)
    if with_strap_and_wisps:
        paint_wisps(canvas)
    return canvas


def fit_to_square(master, content_px, final_px):
    """Trim transparent margins, resize proportionally, centre on a transparent square (Baggler's recipe)."""
    box = master.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    trimmed = master.crop(box)
    scale = content_px / max(trimmed.size)
    size = (max(1, round(trimmed.width * scale)), max(1, round(trimmed.height * scale)))
    resized = trimmed.resize(size, Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (final_px, final_px), (0, 0, 0, 0))
    out.alpha_composite(resized, ((final_px - size[0]) // 2, (final_px - size[1]) // 2))
    return out
