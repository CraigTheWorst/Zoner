"""Generate every Zoner texture into addon/Zoner/Media/ (DESIGN section 6).

Run from the project root:  /usr/bin/python3 assets-src/make_media.py
Deterministic: the same Pillow version in gives the same bytes out.
"""
import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from mediagen.divider import draw_arm, draw_centre  # noqa: E402
from mediagen.emblems_a import draw_alliance, draw_horde  # noqa: E402
from mediagen.emblems_b import draw_contested, draw_danger, draw_neutral, draw_sanctuary  # noqa: E402
from mediagen.gfx import write_tga  # noqa: E402
from mediagen.medallion import fit_to_square, render_master  # noqa: E402

OUT_DIR = os.path.join(HERE, "..", "addon", "Zoner", "Media")
MASTER_PNG = os.path.join(HERE, "zoner-icon-master.png")

GLYPHS = {
    "divider-arm": draw_arm,
    "divider-centre": draw_centre,
    "emblem-alliance": draw_alliance,
    "emblem-horde": draw_horde,
    "emblem-contested": draw_contested,
    "emblem-sanctuary": draw_sanctuary,
    "emblem-neutral": draw_neutral,
    "danger-mark": draw_danger,
}


def write(name, image):
    write_tga(os.path.join(OUT_DIR, name + ".tga"), image)
    print("wrote", name + ".tga", image.size)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, draw in GLYPHS.items():
        write(name, draw())
    master = render_master()
    master.save(MASTER_PNG, optimize=False, compress_level=9)
    write("zoner-icon", fit_to_square(master, 120, 128))
    # Header mark: the medallion alone (no strap, no wisps), trimmed, scaled to 60, padded to 64.
    write("zoner-header", fit_to_square(render_master(with_strap_and_wisps=False), 60, 64))


if __name__ == "__main__":
    main()
