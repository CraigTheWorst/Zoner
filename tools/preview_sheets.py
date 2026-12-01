"""Multi-image sheets: resolution/scale proof, legibility grid, animation filmstrips, INDEX.

Same rule as preview_compose: layout numbers come from the dump of the real code;
the only numbers computed here are unit conversions and the labelled
"DESIGN expectation" curve drawn next to the code's curve in the minimal filmstrip.
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

import preview_bridge as bridge
import preview_compose as compose

SHEET_W = 1920
CELL_W = 960


def _font(size, bold=False):
    return ImageFont.truetype(str(bridge.UI_FONT_BOLD if bold else bridge.UI_FONT), size)


def _pill(image, xy, text, size=18):
    font = _font(size, bold=True)
    draw = ImageDraw.Draw(image)
    left, top, right, bottom = draw.textbbox(xy, text, font=font)
    draw.rounded_rectangle([left - 8, top - 5, right + 8, bottom + 5], radius=5, fill=(8, 8, 12, 220))
    draw.text(xy, text, font=font, fill=(255, 255, 255, 255))


def _fit(image, width, height):
    ratio = min(width / image.width, height / image.height)
    return image.resize((max(1, round(image.width * ratio)), max(1, round(image.height * ratio))), Image.Resampling.LANCZOS)


# --------------------------------------------------------------------------
# Resolution and UI-scale proof
# --------------------------------------------------------------------------

RESOLUTIONS = [
    ("1280x720, UI scale 1.00", 1280, 720, 720),
    ("1920x1080, UI scale 1.00 (reference)", 1920, 1080, 1080),
    ("2560x1440, UI scale 1.00", 2560, 1440, 1440),
    ("3840x2160, UI scale 1.00", 3840, 2160, 2160),
    # UI scale s on a 1080p panel: UIParent covers 1/s as many units, one unit is s physical pixels.
    ("1920x1080, UI scale 0.64", 3000, 1687.5, 1080),
]
EXTRA_RESOLUTIONS = [
    ("3840x2160, UI scale 0.64", 6000, 3375, 2160),
    ("2560x1440, UI scale 0.64", 4000, 2250, 1440),
    ("7680x4320, UI scale 1.00", 7680, 4320, 4320),
]


def resolution_proof(oracle, out, measurements):
    import render_preview as rp

    overrides = dict(rp.ELWYNN)
    reference = None
    cells, rows = [], []
    for label, ui_w, ui_h, phys_h in RESOLUTIONS + EXTRA_RESOLUTIONS:
        spec = rp.spec_for(overrides, ("friendly", "Alliance"), {}, rp.HOLD_T, w=ui_w, h=ui_h, phys=phys_h)
        dump = oracle.run(spec)
        info = rp.measure(dump)
        name = next(p for p in dump["frames"][0]["parts"] if p["name"] == "name")
        row = dict(label=label, ui=[ui_w, ui_h], phys_h=phys_h, nameUnits=name["size"], namePx=name["size"] * phys_h / ui_h,
                   fraction=name["size"] / ui_h, ink=info["nameInk"] * phys_h / ui_h, fontRatio=info["fontRatio"],
                   welcomeUnits=info["lines"]["welcome"]["size"], rendered=(label, ui_w, ui_h, phys_h) in
                   [(r[0], r[1], r[2], r[3]) for r in RESOLUTIONS])
        if "1920x1080, UI scale 1.00" in label:
            reference = row["fraction"]
        rows.append(row)
        if row["rendered"]:
            phys_w = round(phys_h * ui_w / ui_h)
            image = rp.backdrop("forest", phys_w, phys_h)
            compose.draw_announcement(image, dump["frames"][0], dump["screen"])
            thumb = image.resize((CELL_W, 540), Image.Resampling.LANCZOS)
            _pill(thumb, (16, 14), label)
            cells.append(thumb)
    for row in rows:
        row["ratioToReference"] = row["fraction"] / reference
    measurements["14-resolution-scale-proof"] = {"reference_fraction": reference, "rows": rows}

    sheet = Image.new("RGBA", (SHEET_W, 540 * 3), (18, 20, 26, 255))
    for index, thumb in enumerate(cells):
        sheet.alpha_composite(thumb, ((index % 2) * CELL_W, (index // 2) * 540))
    _proof_table(sheet, rows, (CELL_W, 540 * 2), (CELL_W, 540))
    compose.add_caption(sheet, "name size is the CODE's number; thumbnails are downscaled from full physical-resolution renders")
    sheet.convert("RGB").save(out / "14-resolution-scale-proof.jpg", quality=90, optimize=True)
    print("wrote 14-resolution-scale-proof")


def _proof_table(sheet, rows, origin, size):
    draw = ImageDraw.Draw(sheet)
    x0, y0 = origin
    draw.rectangle([x0, y0, x0 + size[0], y0 + size[1]], fill=(16, 18, 24, 255))
    title, body, small = _font(19, True), _font(15), _font(13)
    draw.text((x0 + 18, y0 + 14), "Measured name height (Announcer.ComputeMetrics via luajit)", font=title, fill=(240, 201, 102, 255))
    draw.text((x0 + 18, y0 + 44), "green = name 100% of the 1080p proportion and name/Welcome >= 2.2 (DESIGN 11.3, 11.14); red = fails one of them",
              font=small, fill=(170, 170, 180, 255))
    y = y0 + 70
    for row in rows:
        ok = abs(row["ratioToReference"] - 1) < 0.005 and row["fontRatio"] >= 2.2
        colour = (110, 220, 150, 255) if ok else (255, 130, 110, 255)
        draw.text((x0 + 18, y), row["label"] + ("" if row["rendered"] else "   (measured only)"), font=body, fill=(235, 235, 240, 255))
        draw.text((x0 + 18, y + 19), "UI %gx%g | name %.1f u = %.1f px = %.2f%% of height (%.0f%% of ref) | name/Welcome %.2f"
                  % (row["ui"][0], row["ui"][1], row["nameUnits"], row["namePx"], row["fraction"] * 100, row["ratioToReference"] * 100,
                     row["fontRatio"]), font=small, fill=colour)
        y += 50


# --------------------------------------------------------------------------
# Legibility over the five backdrops
# --------------------------------------------------------------------------

LEGIBILITY = [
    ("snow", ("friendly", "Alliance"), "alliance"), ("forest", ("friendly", "Alliance"), "alliance"),
    ("sky", ("friendly", "Alliance"), "alliance"), ("desert", ("friendly", "Alliance"), "alliance"),
    ("city", ("friendly", "Alliance"), "alliance"), ("snow", ("hostile", "Horde"), "horde"),
    ("snow", ("sanctuary", None), "sanctuary"), ("sky", ("contested", None), "contested"),
]
CROP = (360, 150, 1560, 660)


def legibility_grid(oracle, out):
    import render_preview as rp

    sheet = Image.new("RGBA", (SHEET_W, 4 * 408), (18, 20, 26, 255))
    for index, (backdrop_name, pvp, theme) in enumerate(LEGIBILITY):
        spec = rp.spec_for(dict(rp.ELWYNN, danger=True, minLevel=40, maxLevel=50), pvp, {}, rp.HOLD_T)
        image, _ = rp.render_announcement(oracle, spec, backdrop_name, "", caption=False)
        cell = image.crop(CROP).resize((CELL_W, 408), Image.Resampling.LANCZOS)
        _pill(cell, (14, 12), "%s theme on %s" % (theme, backdrop_name), 17)
        sheet.alpha_composite(cell, ((index % 2) * CELL_W, (index // 2) * 408))
    compose.add_caption(sheet, "same announcement (with the danger line) on five backdrops, plus horde / sanctuary on snow and contested on sky; crops of 1920x1080 renders")
    sheet.convert("RGB").save(out / "15-legibility-backdrops.jpg", quality=90, optimize=True)
    print("wrote 15-legibility-backdrops")


# --------------------------------------------------------------------------
# Animation filmstrips
# --------------------------------------------------------------------------

CINEMATIC_TIMES = [0.2, 0.5, 0.9, 1.5, 4.4, 5.0, 5.6]
MINIMAL_TIMES = [0.1, 0.3, 0.52, 1.0, 1.5, 2.62, 3.0]
CURVES = [("welcome", (160, 190, 245)), ("name", (255, 255, 255)), ("arms", (240, 201, 102)), ("territory", (120, 220, 160)),
          ("level", (200, 160, 255)), ("danger", (255, 154, 60))]


def _density(oracle, variant, end):
    steps = [round(i * 0.02, 2) for i in range(int(end / 0.02) + 1)]
    return oracle.run(dict(type="timeline", variant=variant, F=0.8, D=3.5, O=1.2, ts=steps))["frames"]


def _graph(size, frames, marks, expected=None, notes=()):
    width, height = size
    image = Image.new("RGBA", size, (16, 18, 24, 255))
    draw = ImageDraw.Draw(image)
    left, top, right, bottom = 70, 60, width - 30, height - 70 - 18 * len(notes)
    end = frames[-1]["t"]
    to_x = lambda t: left + (right - left) * t / end
    to_y = lambda v: bottom - (bottom - top) * v
    small, body = _font(13), _font(15, True)
    draw.text((left, 16), "Alpha over time from Announcer.Timeline (F 0.8 s, D 3.5 s, O 1.2 s)", font=body, fill=(240, 201, 102, 255))
    for value in (0, 0.5, 1):
        draw.line([(left, to_y(value)), (right, to_y(value))], fill=(60, 64, 76, 255))
        draw.text((left - 34, to_y(value) - 8), "%.1f" % value, font=small, fill=(170, 170, 180, 255))
    step = 1 if end > 4 else 0.5
    for i in range(int(end / step) + 1):
        draw.text((to_x(i * step) - 8, bottom + 8), "%gs" % (i * step), font=small, fill=(170, 170, 180, 255))
    for t in marks:
        draw.line([(to_x(t), top), (to_x(t), bottom)], fill=(255, 230, 120, 120), width=1)
    for key, colour in CURVES:
        points = [(to_x(f["t"]), to_y(f[key]["alpha"])) for f in frames]
        if max(f[key]["alpha"] for f in frames) > 0:
            draw.line(points, fill=colour, width=2)
    if expected:
        points = [(to_x(t), to_y(v)) for t, v in expected]
        for a, b in zip(points[::2], points[1::2]):
            draw.line([a, b], fill=(255, 90, 90, 255), width=3)
    y = bottom + 30
    x = left
    for key, colour in CURVES:
        if max(f[key]["alpha"] for f in frames) > 0:
            draw.rectangle([x, y + 4, x + 14, y + 10], fill=colour)
            draw.text((x + 20, y), key, font=small, fill=(220, 220, 228, 255))
            x += 100
    for index, note in enumerate(notes):
        draw.text((left, y + 22 + 17 * index), note, font=small, fill=(255, 140, 120, 255))
    return image


def _filmstrip(oracle, out, name, backdrop_name, overrides, pvp, times, variant, crop, notes, expected=None, marks=()):
    import render_preview as rp

    spec = rp.spec_for(overrides, pvp, {}, times)
    spec["timelineVariant"] = variant
    dump = oracle.run(spec)
    phys_w, phys_h = 1920, 1080
    scale = CELL_W / (crop[2] - crop[0])
    cell_h = round((crop[3] - crop[1]) * scale)
    cell_total = cell_h + 34
    rows = math.ceil((len(times) + 1) / 2)
    sheet = Image.new("RGBA", (SHEET_W, rows * cell_total), (18, 20, 26, 255))
    for index, frame in enumerate(dump["frames"]):
        image = rp.backdrop(backdrop_name, phys_w, phys_h)
        compose.draw_announcement(image, frame, dump["screen"])
        cell = image.crop(crop).resize((CELL_W, cell_h), Image.Resampling.LANCZOS)
        tl = frame["timeline"]
        label = "t = %.2f s   alpha: " % frame["t"] + "  ".join(
            "%s %.2f" % (key[:4], tl[key]["alpha"]) for key in ("welcome", "name", "arms", "territory", "level", "danger")
            if variant == "cinematic" or key in ("name", "arms", "territory"))
        x, y = (index % 2) * CELL_W, (index // 2) * cell_total
        sheet.alpha_composite(cell, (x, y))
        ImageDraw.Draw(sheet).rectangle([x, y + cell_h, x + CELL_W, y + cell_total], fill=(10, 11, 15, 255))
        ImageDraw.Draw(sheet).text((x + 12, y + cell_h + 8), label, font=_font(15), fill=(235, 235, 240, 255))
    frames = _density(oracle, variant, dump["frames"][0]["timeline"]["total"] + 0.1)
    graph = _graph((CELL_W, cell_total), frames, times, expected, notes)
    slot = len(times)
    sheet.alpha_composite(graph, ((slot % 2) * CELL_W, (slot // 2) * cell_total))
    compose.add_caption(sheet, "alpha and drift are the Lua Timeline values at each t")
    sheet.convert("RGB").save(out / (name + ".jpg"), quality=90, optimize=True)
    print("wrote", name)
    return dump


def filmstrips(oracle, out, measurements):
    import render_preview as rp

    full = dict(rp.ELWYNN, danger=True, minLevel=40, maxLevel=50)
    dump = _filmstrip(oracle, out, "16-filmstrip-cinematic", "forest", full, ("friendly", "Alliance"), CINEMATIC_TIMES, "cinematic",
                      (360, 130, 1560, 660), (), marks=(0.92, 4.42, 5.62))
    measurements["16-filmstrip-cinematic"] = {
        "total": dump["frames"][0]["timeline"]["total"], "holdStart": dump["frames"][0]["timeline"]["holdStart"],
        "samples": [{"t": f["t"], **{k: f["timeline"][k] for k in ("welcome", "name", "arms", "centre", "territory", "level", "danger")}}
                    for f in dump["frames"]],
    }
    minimal = dict(zone="Loch Modan", mode="minimal")
    # DESIGN 7.2 (read from the text, not from the code): fade in over F' = 0.4, hold D' = 2.1 s from 1.3 F' = 0.52 s, fade out O' = 0.72 s.
    expected = []
    for i in range(0, 170):
        t = i * 0.02
        fade_in = 1 - (1 - min(t / 0.4, 1)) ** 3
        fade_out = 1 - (0.5 - 0.5 * math.cos(math.pi * min(max((t - 2.62) / 0.72, 0), 1)))
        expected.append((t, min(fade_in, fade_out)))
    timing = oracle.run(dict(type="timeline", variant="minimal", F=0.8, D=3.5, O=1.2, ts=[0.0]))["frames"][0]
    hold_start, total = timing["holdStart"], timing["total"]
    dump = _filmstrip(oracle, out, "17-filmstrip-minimal", "sky", minimal, ("friendly", "Alliance"), MINIMAL_TIMES, "minimal",
                      (560, 200, 1360, 460), ("RED dashes: name alpha that DESIGN 7.2 expects (full until 2.62 s, gone at 3.34 s).",
                                              "Coloured lines: the code. Fade-out starts at %.2f s and the name is gone at %.2f s (matches the red dashes)."
                                              % (hold_start, total)),
                      expected=expected, marks=(0.52, 2.62, 3.34))
    measurements["17-filmstrip-minimal"] = {
        "total": dump["frames"][0]["timeline"]["total"], "holdStart": dump["frames"][0]["timeline"]["holdStart"],
        "samples": [{"t": f["t"], "name": f["timeline"]["name"], "arms": f["timeline"]["arms"]} for f in dump["frames"]],
    }


# --------------------------------------------------------------------------
# Emblems at their real size (DESIGN 11 item 8)
# --------------------------------------------------------------------------

EMBLEM_CASES = [("alliance", ("friendly", "Alliance")), ("horde", ("hostile", "Horde")), ("contested", ("contested", None)),
                ("sanctuary", ("sanctuary", None)), ("neutral", (None, None)), ("ffa", ("arena", None))]


def emblem_sheet(oracle, out):
    import render_preview as rp

    width, row_h = SHEET_W, 300
    sheet = Image.new("RGBA", (width, row_h * 2), (0, 0, 0, 255))
    for row, backdrop_name in enumerate(("forest", "snow")):
        base = rp.backdrop(backdrop_name, width, row_h * 2).crop((0, 0, width, row_h))
        sheet.alpha_composite(base, (0, row * row_h))
    for index, (theme, pvp) in enumerate(EMBLEM_CASES):
        frame = oracle.run(rp.spec_for(dict(rp.ELWYNN), pvp, {}, rp.HOLD_T))["frames"][0]
        main, shadow = compose.part(frame, "centre"), compose.part(frame, "centreShadow")
        offset = (shadow["point"]["x"] - main["point"]["x"], shadow["point"]["y"] - main["point"]["y"])
        for row in range(2):
            cx = round((index + 0.5) * width / len(EMBLEM_CASES))
            for factor, cy in ((1, row * row_h + 70), (4, row * row_h + 195)):
                for source, is_shadow in ((shadow, True), (main, False)):
                    p = dict(source, w=source["w"] * factor, h=source["h"] * factor, alpha=1)
                    p["point"] = {"point": "CENTER", "x": offset[0] * factor if is_shadow else 0, "y": offset[1] * factor if is_shadow else 0}
                    compose._draw_texture(sheet, p, (cx, cy), 1.0, 1.0)
            _pill(sheet, (cx - 40, row * row_h + 12), theme, 16)
    compose.add_caption(sheet, "the five emblem TGAs (contested also serves ffa/combat) at 56 ru (1x) and enlarged 4x, tinted with the code's accent")
    sheet.convert("RGB").save(out / "21-emblems.jpg", quality=90, optimize=True)
    print("wrote 21-emblems")


# --------------------------------------------------------------------------
# Second announcement while one plays (DESIGN 7.3 / 11 item 12)
# --------------------------------------------------------------------------

def replace_dip(oracle, out, measurements):
    import render_preview as rp

    first = rp.payload_for(dict(rp.ELWYNN))
    second = rp.payload_for(dict(zone="Westfall", subzone="Sentinel Hill", minLevel=10, maxLevel=20))
    first["territory"], first["territoryLabel"] = "alliance", "Alliance Territory"
    second["territory"], second["territoryLabel"] = "alliance", "Alliance Territory"
    times = [round(i * 0.05, 2) for i in range(0, 21)]
    result = oracle.run(dict(type="replace", first=first, second=second, at=1.5, ts=times))
    measurements["22-replace-dip"] = result

    width, height = SHEET_W, 520
    image = Image.new("RGBA", (width, height), (16, 18, 24, 255))
    draw = ImageDraw.Draw(image)
    left, top, right, bottom = 90, 80, width - 40, height - 120
    to_x = lambda t: left + (right - left) * t / 1.0
    to_y = lambda v: bottom - (bottom - top) * v
    draw.text((left, 20), "Second Show() at t = 0 while the first announcement is held (Elwynn Forest -> Westfall): visible alpha of the zone name, from the real driver",
              font=_font(18, True), fill=(240, 201, 102, 255))
    for value in (0, 0.5, 1):
        draw.line([(left, to_y(value)), (right, to_y(value))], fill=(60, 64, 76, 255))
        draw.text((left - 40, to_y(value) - 8), "%.1f" % value, font=_font(14), fill=(170, 170, 180, 255))
    for tick in (0, 0.25, 0.5, 0.75, 1.0):
        draw.line([(to_x(tick), top), (to_x(tick), bottom)], fill=(60, 64, 76, 255))
        draw.text((to_x(tick) - 14, bottom + 8), "%.2fs" % tick, font=_font(14), fill=(170, 170, 180, 255))
    # The frame alpha returns to 1 when the new stack is laid out, but every part then starts at alpha 0,
    # so what the eye sees is the name's own alpha times the frame alpha.
    samples = [dict(t=0.0, alpha=result["before"]["alpha"] * result["before"]["frameAlpha"], text=result["before"]["text"])] + [
        dict(t=s["t"], alpha=s["alpha"] * s["frameAlpha"], text=s["text"]) for s in result["samples"]]
    draw.line([(to_x(s["t"]), to_y(s["alpha"])) for s in samples], fill=(255, 255, 255, 255), width=3)
    previous = None
    for s in samples:
        if s["text"] != previous:
            draw.line([(to_x(s["t"]), top - 10), (to_x(s["t"]), bottom)], fill=(255, 154, 60, 255), width=2)
            draw.text((to_x(s["t"]) + 6, top - 12 + (28 if previous else 0)), "name = %r" % s["text"], font=_font(15, True), fill=(255, 220, 150, 255))
            previous = s["text"]
    swap = next(s["t"] for s in samples if s["text"] != samples[0]["text"])
    draw.text((left, height - 72), "the old stack fades 1 -> 0 for %.2f s (DESIGN: 0.25 s), then the new one is laid out and starts at alpha 0; the two never overlap."
              % swap, font=_font(15), fill=(220, 220, 228, 255))
    measurements["22-replace-dip"]["swapAt"] = swap
    compose.add_caption(image, "name alpha x frame alpha sampled every 0.05 s from the running Announcer")
    image.convert("RGB").save(out / "22-replace-dip.jpg", quality=90, optimize=True)
    print("wrote 22-replace-dip")


# --------------------------------------------------------------------------
# INDEX contact sheet
# --------------------------------------------------------------------------

def index_sheet(out):
    files = sorted(p for p in out.glob("*.jpg") if p.name != "INDEX.jpg")
    cols, cell_w, cell_h, label_h = 4, SHEET_W // 4, 270, 24
    rows = math.ceil(len(files) / cols)
    sheet = Image.new("RGBA", (SHEET_W, rows * (cell_h + label_h)), (14, 15, 20, 255))
    draw = ImageDraw.Draw(sheet)
    font = _font(13, True)
    for index, path in enumerate(files):
        thumb = _fit(Image.open(path).convert("RGBA"), cell_w - 8, cell_h - 4)
        x, y = (index % cols) * cell_w, (index // cols) * (cell_h + label_h)
        sheet.alpha_composite(thumb, (x + 4 + (cell_w - 8 - thumb.width) // 2, y + 2))
        draw.text((x + 8, y + cell_h + 3), path.stem, font=font, fill=(225, 225, 232, 255))
    compose.add_caption(sheet, "contact sheet of docs/previews (every tile is simulated)")
    sheet.convert("RGB").save(out / "INDEX.jpg", quality=90, optimize=True)
    print("wrote INDEX")
