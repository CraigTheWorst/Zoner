#!/usr/bin/env python3
"""Renders the SIMULATED previews in docs/previews/ from the REAL add-on code.

    /usr/bin/python3 tools/render_preview.py          (from the project root)

Layout numbers come from running addon/Zoner/{Design,Announcer,Options}.lua in
luajit (tools/dump_layout.lua); Pillow only rasterises them with the shipped TTFs
and TGAs over procedural backdrops. Every image carries the SIMULATED caption.
Also writes docs/previews/measurements.json, the numbers the review cites.
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import preview_backdrops as backdrops  # noqa: E402
import preview_bridge as bridge  # noqa: E402
import preview_compose as compose  # noqa: E402

OUT = bridge.ROOT / "docs" / "previews"
HOLD_T = 2.5  # cinematic: the name is fully shown from 0.92 s, fade-out starts at 4.42 s
MINIMAL_T = 1.5  # minimal holds the name fully visible from 0.52 s to 2.62 s: sample the middle of the hold

ELWYNN = dict(zone="Elwynn Forest", subzone="Goldshire", minLevel=1, maxLevel=10)
SCENES = [
    # file, backdrop, payload overrides, pvp (C_PvP.GetZonePVPInfo shape), settings, t
    ("01-cinematic-alliance", "forest", dict(ELWYNN), ("friendly", "Alliance"), {}, HOLD_T),
    ("02-cinematic-horde", "desert", dict(zone="Durotar", subzone="Razor Hill", minLevel=1, maxLevel=10), ("hostile", "Horde"), {}, HOLD_T),
    ("03-cinematic-contested", "sky", dict(zone="Hillsbrad Foothills", subzone="Southshore", minLevel=20, maxLevel=30), ("contested", None), {}, HOLD_T),
    ("04-cinematic-sanctuary", "city", dict(zone="Shattrath City", subzone="Terrace of Light"), ("sanctuary", None), {}, HOLD_T),
    ("05-cinematic-neutral", "desert", dict(zone="Ratchet", subzone="The Rusty Cog", minLevel=10, maxLevel=20), (None, None), {}, HOLD_T),
    ("06-cinematic-ffa", "forest", dict(zone="Gurubashi Arena", subzone="The Pit", minLevel=1, maxLevel=60), ("arena", None), {}, HOLD_T),
    ("07-cinematic-alliance-danger", "snow", dict(zone="Elwynn Forest", subzone="Goldshire", minLevel=40, maxLevel=50, danger=True),
     ("friendly", "Alliance"), {}, HOLD_T),
    ("07b-cinematic-horde-danger", "forest", dict(zone="Durotar", subzone="Razor Hill", minLevel=40, maxLevel=50, danger=True),
     ("hostile", "Horde"), {}, HOLD_T),
    ("08-minimal", "sky", dict(zone="Loch Modan", subzone="Thelsamar", mode="minimal"), ("friendly", "Alliance"), {}, MINIMAL_T),
    ("09-subzone-cinematic", "forest", dict(ELWYNN, kind="subzone"), ("friendly", "Alliance"), {"subzones": True}, 2.0),
    ("10-subzone-minimal", "snow", dict(ELWYNN, kind="subzone", mode="minimal"), ("friendly", "Alliance"), {"subzones": True}, MINIMAL_T),
    ("11-long-name-26-chars", "city", dict(zone="Blackrock Mountain Foundry", minLevel=55, maxLevel=60), ("contested", None), {}, HOLD_T),
    ("12-long-name-shrink", "sky", dict(zone="The Forgotten Reaches of Ashenvale", minLevel=20, maxLevel=30), ("contested", None), {}, HOLD_T),
    ("13-long-name-wrap", "snow", dict(zone="The Sunken Temple of the Forgotten Zoners and Lost Pilgrims", minLevel=50, maxLevel=60),
     ("hostile", "Horde"), {}, HOLD_T),
]


def payload_for(overrides):
    payload = dict(kind="zone", mode="cinematic", zone="", subzone="", preview=False)
    payload.update(overrides)
    return payload


def spec_for(overrides, pvp, settings, t, w=1920, h=1080, phys=None):
    return dict(type="announce", w=w, h=h, phys=phys or h, payload=payload_for(overrides), pvp=list(pvp) if pvp else [],
                settings=settings, ts=t if isinstance(t, list) else [t])


def describe(overrides):
    payload = payload_for(overrides)
    kind = "subzone" if payload["kind"] == "subzone" else "zone"
    return "%s | %s | %s" % (payload["mode"], kind, payload["zone"] if kind == "zone" else payload["subzone"])


_backdrops = {}


def backdrop(name, phys_w, phys_h):
    key = (name, phys_w, phys_h)
    if key not in _backdrops:
        _backdrops[key] = backdrops.make(name, phys_w, phys_h)
    return _backdrops[key].copy()


def render_announcement(oracle, scene_spec, backdrop_name, detail, caption=True):
    """Returns (image, dump). The image is the physical-resolution render of frames[0]."""
    dump = oracle.run(scene_spec)
    ui_w, ui_h, phys_h = dump["screen"]
    phys_w = round(phys_h * ui_w / ui_h)
    image = backdrop(backdrop_name, phys_w, phys_h)
    compose.draw_announcement(image, dump["frames"][0], dump["screen"])
    if caption:
        compose.add_caption(image, detail)
    return image, dump


def ink(face, size, text):
    return bridge.ink_height(bridge.font_path(face), size, text)


def measure(dump):
    """Numbers for the review, all derived from the dump of the real code."""
    snap = dump["frames"][0]
    shown = {p["name"]: p for p in snap["parts"] if p["shown"] and p["kind"] == "fontstring"}
    name = shown["name"]
    others = [p for key, p in shown.items() if key != "name"]
    ui_w, ui_h, phys_h = dump["screen"]
    result = {
        "screen": dump["screen"], "territory": dump.get("territory"), "territoryLabel": dump.get("territoryLabel"),
        "nameSize": name["size"], "nameLines": len(name["lines"]), "nameWidth": name["stringWidth"],
        "nameFraction": name["size"] / ui_h, "nameInk": ink(name["face"], name["size"], name["lines"][0]),
        "lines": {k: dict(size=p["size"], text=p["text"], face=p["face"]) for k, p in shown.items()},
    }
    if others:
        biggest = max(others, key=lambda p: p["size"])
        result["nextLine"] = biggest["name"]
        result["fontRatio"] = name["size"] / biggest["size"]
        result["inkRatio"] = result["nameInk"] / ink(biggest["face"], biggest["size"], biggest["lines"][0])
    arm = next((p for p in snap["parts"] if p["name"] == "armRight" and p["shown"]), None)
    if arm and arm["w"] > 1:
        # horizontal / vertical source-pixel scale of the divider arm (1.0 = undistorted beads)
        source_columns = (arm["texCoord"][1] - arm["texCoord"][0]) * 512
        result["armAspect"] = (arm["w"] / source_columns) / (arm["h"] / 16)
        result["armWidth"] = arm["w"]
    result["stack"] = vertical_stack(snap)
    return result


def vertical_stack(snap):
    """Ink top/bottom (UI units, y up, name centre = 0) of every element, top to bottom, and the gaps between them."""
    items = []
    for p in snap["parts"]:
        if not p["shown"] or p["name"] in ("armLeft", "armLeftShadow", "armRight", "armRightShadow", "centreShadow", "glyphShadow", "glyph"):
            continue
        if p["kind"] == "texture":  # the divider slot: emblem or centre ornament
            items.append((p["name"], p["point"]["y"] + p["h"] / 2, p["point"]["y"] - p["h"] / 2))
            continue
        path = bridge.font_path(p["face"])
        above, _ = bridge.ink_extent(path, p["size"], p["lines"][0])
        _, below = bridge.ink_extent(path, p["size"], p["lines"][-1])
        pitch = p["lineHeight"] + (p.get("spacing") or 0)
        box_top = p["point"]["y"] + p["stringHeight"] / 2
        first_baseline = box_top - bridge.ascent(path, p["size"])
        last_baseline = first_baseline - pitch * (len(p["lines"]) - 1)
        items.append((p["name"], first_baseline + above, last_baseline - below))
    items.sort(key=lambda item: -item[1])
    gaps = [{"from": a[0], "to": b[0], "gap": a[2] - b[1]} for a, b in zip(items, items[1:])]
    return {"items": [{"name": n, "top": t, "bottom": b} for n, t, b in items], "gaps": gaps}


def edge_cases(oracle):
    """Numbers (no images) for the review: locale font fallback, and the stack at the position slider's extremes."""
    result = {}
    full = dict(ELWYNN, danger=True, minLevel=40, maxLevel=50)
    for key, locale, zone in (("ruRU", "ruRU", "\u042d\u043b\u0432\u0438\u043d\u043d\u0441\u043a\u0438\u0439 \u043b\u0435\u0441"),
                              ("latin-with-unlisted-glyph", "enUS", "\u0141\u00f3d\u017a Marches"), ("latin-1", "deDE", "K\u00fcstenstra\u00dfe")):
        spec = spec_for(dict(full, zone=zone), ("friendly", "Alliance"), {}, HOLD_T)
        spec["locale"] = locale
        faces = {p["name"]: p["face"] for p in oracle.run(spec)["frames"][0]["parts"] if p["kind"] == "fontstring" and p["shown"]}
        result["faces-" + key] = faces
    for pos_y in (-45, 22, 45):
        dump = oracle.run(spec_for(full, ("friendly", "Alliance"), {"posY": pos_y}, HOLD_T))
        snap = dump["frames"][0]
        stack = vertical_stack(snap)["items"]
        half = dump["screen"][1] / 2
        result["posY=%d" % pos_y] = {"topMargin": half - (snap["anchor"]["y"] + stack[0]["top"]),
                                     "bottomMargin": snap["anchor"]["y"] + stack[-1]["bottom"] + half, "unit": "UI units, negative = off-screen"}
    return result


def main():
    import preview_settings
    import preview_sheets as sheets

    OUT.mkdir(parents=True, exist_ok=True)
    measurements = {}
    with bridge.LayoutOracle() as oracle:
        for file, backdrop_name, overrides, pvp, settings, t in SCENES:
            image, dump = render_announcement(oracle, spec_for(overrides, pvp, settings, t), backdrop_name,
                                              describe(overrides) + " | t=%.2f s | 1920x1080" % t)
            image.convert("RGB").save(OUT / (file + ".jpg"), quality=90, optimize=True)
            measurements[file] = measure(dump)
            print("wrote", file)
        sheets.resolution_proof(oracle, OUT, measurements)
        sheets.legibility_grid(oracle, OUT)
        sheets.filmstrips(oracle, OUT, measurements)
        sheets.emblem_sheet(oracle, OUT)
        sheets.replace_dip(oracle, OUT, measurements)
        preview_settings.render_all(oracle, OUT, measurements)
        sheets.index_sheet(OUT)
        measurements["23-edge-cases"] = edge_cases(oracle)
        measurements["_meta"] = {"fonts_measured_by_pillow": sorted(oracle.fonts_measured),
                                 "backdrops": list(backdrops.NAMES)}
    (OUT / "measurements.json").write_text(json.dumps(measurements, indent=2, sort_keys=True) + "\n")
    print("wrote measurements.json")


if __name__ == "__main__":
    main()
