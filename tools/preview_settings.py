"""SIMULATED render of the settings window from a dump of the REAL Options.lua.

tools/dump_layout.lua builds the window with the add-on's own code on the stub frames
and returns every widget: kind, parent, anchors, sizes, colours, texts, font sizes,
slider values, which tab is selected. This module solves the anchors (the same
TOPLEFT/BOTTOMRIGHT/RIGHT-of-another-widget rules the client applies) and paints.

SIMULATED: text is DejaVu Sans standing in for STANDARD_TEXT_FONT (Friz Quadrata in
the client), one UI unit = one pixel (1080p, UI scale 1.0), the GameTooltip skin is
an approximation (the code supplies only its lines and colours).
"""
from PIL import Image, ImageDraw

import preview_bridge as bridge
import preview_compose as compose

LAYER_ORDER = {"BACKGROUND": 0, "BORDER": 1, "ARTWORK": 2, "OVERLAY": 3}
STAND_IN = "text: DejaVu Sans, stand-in for STANDARD_TEXT_FONT"


class Window:
    def __init__(self, dump):
        self.objs = {o["id"]: o for o in dump["objects"]}
        self.dump = dump
        self.screen = dump["screen"]
        self.scroll_child = {p["content"]: p["scroll"] for p in dump["pages"]}
        self._rects = {}

    # ---- geometry ------------------------------------------------------
    def intrinsic(self, obj):
        if obj["kind"] == "fontstring" and obj.get("text") is not None and obj.get("font"):
            path = bridge.UI_FONT
            return (bridge.text_width(path, obj["font"]["size"], obj["text"]), bridge.line_height(path, obj["font"]["size"]))
        return 0, 0

    @staticmethod
    def anchor_xy(rect, point):
        left, top, right, bottom = rect
        x = {"L": left, "C": (left + right) / 2, "R": right}[_horizontal(point)]
        y = {"T": top, "M": (top + bottom) / 2, "B": bottom}[_vertical(point)]
        return x, y

    def rect(self, oid):
        if oid in self._rects:
            return self._rects[oid]
        obj = self.objs[oid]
        parent = self.rect(obj["parent"]) if obj.get("parent") else (0, 0, self.screen[0], self.screen[1])
        iw, ih = self.intrinsic(obj)
        w, h = obj["w"] or iw, obj["h"] or ih
        if oid in self.scroll_child:
            scroll = self.rect(self.scroll_child[oid])
            result = (scroll[0], scroll[1], scroll[0] + w, scroll[1] + h)
        elif obj["kind"] == "texture" and obj.get("parent") and self.objs[obj["parent"]].get("slider", {}).get("thumb") == oid:
            result = self._thumb_rect(self.objs[obj["parent"]], w, h)
        elif not obj["points"]:
            result = (parent[0], parent[1], parent[0] + w, parent[1] + h)
        elif obj["points"][0].get("all"):
            result = parent
        else:
            result = self._anchored(obj, parent, w, h)
        self._rects[oid] = result
        return result

    def _thumb_rect(self, slider_obj, w, h):
        left, top, right, bottom = self.rect(slider_obj["id"])
        spec = slider_obj["slider"]
        fraction = (spec["value"] - spec["min"]) / max(spec["max"] - spec["min"], 1e-9)
        x = left + fraction * ((right - left) - w)
        return (x, top + ((bottom - top) - h) / 2, x + w, top + ((bottom - top) - h) / 2 + h)

    def _anchored(self, obj, parent, w, h):
        xs, ys = {}, {}
        for p in obj["points"]:
            relative = self.rect(p["rel"]) if p.get("rel") else parent
            ax, ay = self.anchor_xy(relative, p.get("relPoint") or p["point"])
            xs[_horizontal(p["point"])] = ax + p["x"]
            ys[_vertical(p["point"])] = ay - p["y"]
        left, right = _span(xs, "L", "C", "R", w)
        top, bottom = _span(ys, "T", "M", "B", h)
        return (left, top, right, bottom)

    # ---- visibility ----------------------------------------------------
    def chain(self, oid):
        while oid:
            yield self.objs[oid]
            oid = self.objs[oid].get("parent")

    def visible(self, oid):
        return all(o["shown"] for o in self.chain(oid))

    def effective_alpha(self, oid):
        alpha = 1.0
        for o in self.chain(oid):
            alpha *= o["alpha"]
        return alpha

    def clip(self, oid):
        for o in self.chain(oid):
            if o.get("frameType") == "ScrollFrame":
                return self.rect(o["id"])
        return None

    def ancestors_include(self, oid, ancestor):
        return any(o["id"] == ancestor for o in self.chain(oid))


def _horizontal(point):
    return "L" if "LEFT" in point else "R" if "RIGHT" in point else "C"


def _vertical(point):
    return "T" if "TOP" in point else "B" if "BOTTOM" in point else "M"


def _span(anchors, low, mid, high, size):
    if low in anchors and high in anchors:
        return anchors[low], anchors[high]
    if low in anchors:
        return anchors[low], anchors[low] + size
    if high in anchors:
        return anchors[high] - size, anchors[high]
    centre = anchors[mid]
    return centre - size / 2, centre + size / 2


# ---- painting ---------------------------------------------------------------

def _round_rect(rect):
    left, top, right, bottom = rect
    return round(left), round(top), max(round(right), round(left)), max(round(bottom), round(top))


def _composite(canvas, layer, left, top, clip, origin):
    if clip:
        c = _round_rect(clip)
        c = (c[0] - origin[0], c[1] - origin[1], c[2] - origin[0], c[3] - origin[1])
        box = (max(left, c[0]), max(top, c[1]), min(left + layer.width, c[2]), min(top + layer.height, c[3]))
        if box[2] <= box[0] or box[3] <= box[1]:
            return
        layer = layer.crop((box[0] - left, box[1] - top, box[2] - left, box[3] - top))
        left, top = box[0], box[1]
    compose._paste(canvas, layer, left, top)


def _paint_texture(win, canvas, obj, origin, alpha):
    left, top, right, bottom = _round_rect(win.rect(obj["id"]))
    width, height = right - left, bottom - top
    if width <= 0 or height <= 0:
        return
    if obj.get("colour"):
        r, g, b, a = (obj["colour"] + [1])[:4]
        layer = Image.new("RGBA", (width, height), (round(r * 255), round(g * 255), round(b * 255), round(255 * (a if a is not None else 1) * alpha)))
    elif obj.get("texture"):
        layer = compose._texture(obj["texture"]).resize((width, height), Image.Resampling.LANCZOS)
        layer = compose._scaled_alpha(layer, alpha)
    else:
        return
    _composite(canvas, layer, left - origin[0], top - origin[1], win.clip(obj["id"]), origin)


def _paint_text(win, canvas, obj, origin, alpha):
    font_spec = obj.get("font")
    if not font_spec or not obj.get("text"):
        return
    from PIL import ImageFont

    left, top, right, bottom = win.rect(obj["id"])
    font = ImageFont.truetype(str(bridge.UI_FONT), font_spec["size"] * 4)
    text_w = font.getlength(obj["text"]) / 4
    justify = obj.get("justify") or "CENTER"
    x = left if justify == "LEFT" else right - text_w if justify == "RIGHT" else (left + right) / 2 - text_w / 2
    colour = obj.get("textColour") or [1, 1, 1]
    fill = (round(colour[0] * 255), round(colour[1] * 255), round(colour[2] * 255), 255)
    layer_w, layer_h = round(text_w) + 8, round(font_spec["size"] * 1.6) + 8
    layer = Image.new("RGBA", (layer_w * 4, layer_h * 4), (0, 0, 0, 0))
    ImageDraw.Draw(layer).text((4 * 4, layer_h * 2), obj["text"], font=font, fill=fill, anchor="lm")
    layer = layer.resize((layer_w, layer_h), Image.Resampling.BOX)
    layer = compose._scaled_alpha(layer, alpha)
    cy = (top + bottom) / 2
    _composite(canvas, layer, round(x) - 4 - origin[0], round(cy - layer_h / 2) - origin[1], win.clip(obj["id"]), origin)


def paint_window(win):
    """Returns (canvas, origin) with the window and its shadow rings painted 1 unit = 1 px."""
    window_id = win.dump["window"]
    left, top, right, bottom = _round_rect(win.rect(window_id))
    origin = (left - 20, top - 20)
    canvas = Image.new("RGBA", (right - left + 40, bottom - top + 48), (0, 0, 0, 0))
    members = [o for o in win.dump["objects"] if o["kind"] == "frame" and win.ancestors_include(o["id"], window_id)]
    members.sort(key=lambda o: (o["level"], o["id"]))
    children = {}
    for o in win.dump["objects"]:
        children.setdefault(o.get("parent"), []).append(o)
    for frame in members:
        regions = [o for o in children.get(frame["id"], []) if o["kind"] in ("texture", "fontstring")]
        regions.sort(key=lambda o: (o["kind"] == "fontstring", LAYER_ORDER.get(o.get("layer"), 2), o.get("sublevel") or 0, o["id"]))
        if frame.get("slider"):
            regions.append(win.objs[frame["slider"]["thumb"]])
        for region in regions:
            if not win.visible(region["id"]):
                continue
            alpha = win.effective_alpha(region["id"])
            if alpha <= 0.002:
                continue
            if region["kind"] == "texture":
                _paint_texture(win, canvas, region, origin, alpha)
            else:
                _paint_text(win, canvas, region, origin, alpha)
    return canvas, origin


def _wrap_lines(text, width, font):
    words, lines, current = text.split(" "), [], ""
    for word in words:
        candidate = word if not current else current + " " + word
        if font.getlength(candidate) <= width or not current:
            current = candidate
        else:
            lines.append(current)
            current = word
    lines.append(current)
    return lines


def paint_tooltip(win, image):
    """GameTooltip approximation at ANCHOR_RIGHT of the hovered row: lines and colours come from the code."""
    from PIL import ImageFont

    tip = win.dump.get("tooltip")
    if not tip:
        return
    left, top, right, bottom = win.rect(tip["owner"])
    title = ImageFont.truetype(str(bridge.UI_FONT_BOLD), 14)
    body = ImageFont.truetype(str(bridge.UI_FONT), 12)
    wrap_width = 260
    entries = []
    for line in tip["lines"]:
        font = title if line.get("title") else body
        wrapped = _wrap_lines(line["text"], wrap_width, font) if line.get("wrap") else [line["text"]]
        entries.append((font, wrapped, line["colour"]))
    width = max(font.getlength(text) for font, lines, _ in entries for text in lines) + 20
    height = sum(len(lines) * (18 if font is title else 16) for font, lines, _ in entries) + 16
    box = Image.new("RGBA", (round(width), round(height)), (18, 20, 30, 238))
    draw = ImageDraw.Draw(box)
    draw.rectangle([0, 0, box.width - 1, box.height - 1], outline=(90, 94, 110, 255))
    y = 8
    for font, lines, colour in entries:
        for text in lines:
            draw.text((10, y), text, font=font, fill=(round(colour[0] * 255), round(colour[1] * 255), round(colour[2] * 255), 255))
            y += 18 if font is title else 16
    image.alpha_composite(box, (round(right), round(top - box.height)))


TABS = [("18-settings-look", 1, "textSize"), ("19-settings-timing", 2, "frequency"), ("20-settings-behaviour", 3, "hideNativeZoneText")]


def _overlap_with_preview(oracle, rp):
    """How far the settings window reaches into the live preview (DESIGN 8: 'not covered'), per screen size and name."""
    rows = []
    for ui_w, ui_h in ((1920, 1080), (1280, 720), (2560, 1440)):
        dump = oracle.run(dict(type="options", w=ui_w, h=ui_h, phys=ui_h, tab=1))
        window_right = Window(dump).rect(dump["window"])[2]
        for zone in ("Elwynn Forest", "Blackrock Mountain Foundry"):
            snap = oracle.run(rp.spec_for(dict(zone=zone), ("friendly", "Alliance"), {}, rp.HOLD_T, w=ui_w, h=ui_h))["frames"][0]
            name = next(p for p in snap["parts"] if p["name"] == "name")
            left = ui_w / 2 - name["stringWidth"] / 2
            rows.append({"screen": "%dx%d" % (ui_w, ui_h), "zone": zone, "windowRight": window_right, "nameLeft": left,
                         "overlapUnits": max(0.0, window_right - left)})
    rows.extend(_overlap_after_posx_change(oracle, rp))
    return rows


def _overlap_after_posx_change(oracle, rp):
    """The window is placed when it opens. The player then drags Horizontal position to -30: the announcement moves
    under the window that already opened on the left (reopened, it would be on the right)."""
    rows = []
    for ui_w, ui_h in ((1920, 1080),):
        opened_at_zero = oracle.run(dict(type="options", w=ui_w, h=ui_h, phys=ui_h, tab=1))
        reopened = oracle.run(dict(type="options", w=ui_w, h=ui_h, phys=ui_h, tab=1, settings={"posX": -30}))
        snap = oracle.run(rp.spec_for(dict(zone="Elwynn Forest"), ("friendly", "Alliance"), {"posX": -30}, rp.HOLD_T,
                                      w=ui_w, h=ui_h))["frames"][0]
        name = next(p for p in snap["parts"] if p["name"] == "name")
        centre = ui_w / 2 + snap["anchor"]["x"]
        left, right = centre - name["stringWidth"] / 2, centre + name["stringWidth"] / 2
        for label, dump in (("window opened at posX 0, then posX set to -30", opened_at_zero),
                            ("window reopened with posX -30", reopened)):
            win_left, _, win_right, _ = Window(dump).rect(dump["window"])
            covered = max(0.0, min(right, win_right) - max(left, win_left))
            rows.append({"screen": "%dx%d" % (ui_w, ui_h), "zone": "Elwynn Forest", "case": label, "windowLeft": win_left,
                         "windowRight": win_right, "nameLeft": left, "nameRight": right, "coveredUnits": covered,
                         "nameWidth": name["stringWidth"]})
    return rows


def render_all(oracle, out, measurements):
    import render_preview as rp

    announce_spec = rp.spec_for(dict(rp.ELWYNN), ("friendly", "Alliance"), {}, rp.HOLD_T)
    announce = oracle.run(announce_spec)
    measurements["settings-vs-live-preview"] = _overlap_with_preview(oracle, rp)
    for name, tab, hover in TABS:
        dump = oracle.run(dict(type="options", w=1920, h=1080, phys=1080, tab=tab, hoverKey=hover))
        image = rp.backdrop("forest", 1920, 1080)
        compose.draw_announcement(image, announce["frames"][0], announce["screen"])
        win = Window(dump)
        canvas, origin = paint_window(win)
        image.alpha_composite(canvas, origin)
        paint_tooltip(win, image)
        compose.add_caption(image, "settings window: real Options.lua geometry, colours and strings | " + STAND_IN)
        image.convert("RGB").save(out / (name + ".jpg"), quality=90, optimize=True)
        window_rect = win.rect(dump["window"])
        measurements[name] = {
            "window": [round(v, 2) for v in window_rect], "tab": tab, "tooltip": dump.get("tooltip"),
            "rows": [{k: r.get(k) for k in ("kind", "key", "label")} for r in dump["rows"] if r["tab"] == ["look", "timing", "behaviour"][tab - 1]],
        }
        print("wrote", name)
