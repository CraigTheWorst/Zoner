"""Validate the generated TGAs in addon/Zoner/Media/ (stdlib only).

Run from the project root:  /usr/bin/python3 assets-src/check_media.py
Exit status 0 when every check passes.
"""
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(HERE, "..", "addon", "Zoner", "Media")
BAGGLER_ICON = "~/Documents/WoW Addons/Baggler/addons/Baggler/Assets/baggler-icon.tga"

EXPECTED = {
    "divider-arm": ((512, 16), "white"),
    "divider-centre": ((128, 32), "white"),
    "emblem-alliance": ((128, 128), "grey"),
    "emblem-horde": ((128, 128), "grey"),
    "emblem-contested": ((128, 128), "grey"),
    "emblem-sanctuary": ((128, 128), "grey"),
    "emblem-neutral": ((128, 128), "grey"),
    "danger-mark": ((64, 64), "grey"),
    "zoner-icon": ((128, 128), "colour"),
    "zoner-header": ((64, 64), "colour"),
}
GREY_TOLERANCE = 1


def read_tga(path):
    data = open(path, "rb").read()
    id_len, cmap_type, image_type = data[0], data[1], data[2]
    x0, y0, width, height, bpp, descriptor = struct.unpack("<HHHHBB", data[8:18])
    return {"id_len": id_len, "cmap": cmap_type, "type": image_type, "w": width, "h": height,
            "bpp": bpp, "desc": descriptor, "header": data[:18], "pixels": data[18 + id_len:]}


def pixel(tga, x, y):
    i = (y * tga["w"] + x) * 4
    b, g, r, a = tga["pixels"][i:i + 4]
    return r, g, b, a


def is_pow2(n):
    return n > 0 and n & (n - 1) == 0


def check_file(name, size, kind, reference_descriptor, failures):
    tga = read_tga(os.path.join(MEDIA, name + ".tga"))

    def check(label, ok, detail=""):
        if not ok:
            failures.append("%s: %s %s" % (name, label, detail))
        return "ok" if ok else "FAIL"

    w, h = tga["w"], tga["h"]
    res = {
        "type2": check("image type 2", tga["type"] == 2 and tga["cmap"] == 0 and tga["id_len"] == 0),
        "32bpp": check("32 bpp", tga["bpp"] == 32),
        "8alpha": check("8 alpha bits", tga["desc"] & 0x0F == 8, hex(tga["desc"])),
        "origin": check("descriptor equals Baggler's", tga["desc"] == reference_descriptor, hex(tga["desc"])),
        "size": check("dimensions", (w, h) == size, "%dx%d" % (w, h)),
        "pow2": check("power of two", is_pow2(w) and is_pow2(h)),
        "bytes": check("pixel byte count", len(tga["pixels"]) == w * h * 4),
    }
    corners = [pixel(tga, x, y)[3] for x in (0, w - 1) for y in (0, h - 1)]
    res["corners"] = check("corner alpha 0", all(a == 0 for a in corners), str(corners))
    alphas = [tga["pixels"][i] for i in range(3, len(tga["pixels"]), 4)]
    soft = sum(1 for a in alphas if 1 < a < 254)
    res["soft"] = check("soft alpha edges", soft > 0, "soft=%d" % soft)
    if name == "divider-arm":
        tip = max(pixel(tga, w - 1, y)[3] for y in range(h))
        root = max(pixel(tga, 0, y)[3] for y in range(h))
        res["taper"] = check("arm taper (tip~0, root~1)", tip <= 8 and root >= 250, "tip=%d root=%d" % (tip, root))
    max_spread = 0
    for i in range(0, len(tga["pixels"]), 4):
        b, g, r, a = tga["pixels"][i:i + 4]
        if a:
            spread = max(r, g, b) - min(r, g, b)
            max_spread = max(max_spread, spread)
    if kind in ("white", "grey"):
        res["grey"] = check("R==G==B where alpha>0", max_spread <= GREY_TOLERANCE, "max spread %d" % max_spread)
    else:
        res["colour"] = check("full colour", max_spread > 60, "max spread %d" % max_spread)
    corner_text = ",".join(str(a) for a in corners)
    print("%-18s %4dx%-4d desc=%s corners=[%s] soft=%d  %s" % (
        name + ".tga", w, h, hex(tga["desc"]), corner_text, soft,
        " ".join("%s:%s" % kv for kv in res.items())))


def main():
    reference = read_tga(BAGGLER_ICON)
    print("Baggler baggler-icon.tga header (read-only): %s" % reference["header"].hex(" "))
    failures = []
    for name, (size, kind) in EXPECTED.items():
        check_file(name, size, kind, reference["desc"], failures)
    extra = sorted(set(f[:-4] for f in os.listdir(MEDIA) if f.endswith(".tga")) - set(EXPECTED))
    if extra:
        failures.append("unexpected files: %s" % extra)
    if failures:
        print("\nFAILED:\n  " + "\n  ".join(failures))
        sys.exit(1)
    print("\nALL CHECKS PASSED (%d files)" % len(EXPECTED))


if __name__ == "__main__":
    main()
