"""Bridge between Pillow (text measurement) and tools/dump_layout.lua (the real add-on code).

SIMULATED-preview tooling, not shipped. The Lua side asks for string widths over a
pipe (see the header of dump_layout.lua); this module answers with the metrics of
the SAME TTF files the add-on ships, measured at a 1000 px em so the result is
linear in the font height and unaffected by hinting.
"""
import functools
import subprocess
from pathlib import Path

from PIL import ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT_DIR = ROOT / "addon" / "Zoner" / "Fonts"
UI_FONT = Path("/usr/share/fonts/TTF/DejaVuSans.ttf")
UI_FONT_BOLD = Path("/usr/share/fonts/TTF/DejaVuSans-Bold.ttf")
EM = 1000
US = "\x1f"


def font_path(face):
    """Map a face basename reported by the add-on to a real TTF file.

    STANDARD_TEXT_FONT (FRIZQT__.TTF in the client) is not available here, so
    DejaVu Sans stands in for it; every shipped face maps to the shipped file."""
    shipped = FONT_DIR / face.replace("\\", "/").rsplit("/", 1)[-1]
    return shipped if shipped.exists() else UI_FONT


@functools.lru_cache(maxsize=None)
def _em_font(path):
    return ImageFont.truetype(str(path), EM)


@functools.lru_cache(maxsize=512)
def render_font(path, size):
    return ImageFont.truetype(str(path), size)


def text_width(path, size, text):
    return _em_font(path).getlength(text) * size / EM


def line_height(path, size):
    ascent, descent = _em_font(path).getmetrics()
    return (ascent + descent) * size / EM


def ascent(path, size):
    return _em_font(path).getmetrics()[0] * size / EM


def ink_height(path, size, text):
    """Height of the glyph ink of `text` (what the eye reads as the letter height)."""
    top, bottom = _em_font(path).getbbox(text, anchor="ls")[1::2]
    return (bottom - top) * size / EM


def ink_extent(path, size, text):
    """(ink above the baseline, ink below it) of `text`, as positive numbers."""
    top, bottom = _em_font(path).getbbox(text, anchor="ls")[1::2]
    return -top * size / EM, bottom * size / EM


def wrap(path, size, text, max_width):
    """Greedy word wrap; a word wider than the box is split by characters."""
    if max_width <= 0:
        return [text]
    lines, current = [], ""
    for word in text.split(" "):
        candidate = word if not current else current + " " + word
        if text_width(path, size, candidate) <= max_width:
            current = candidate
            continue
        if current:
            lines.append(current)
            current = ""
        while text_width(path, size, word) > max_width and len(word) > 1:
            cut = len(word) - 1
            while cut > 1 and text_width(path, size, word[:cut]) > max_width:
                cut -= 1
            lines.append(word[:cut])
            word = word[cut:]
        current = word
    lines.append(current)
    return lines


def lua_literal(value):
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(value)
    if isinstance(value, str):
        return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(value, (list, tuple)):
        return "{" + ",".join(lua_literal(v) for v in value) + "}"
    if isinstance(value, dict):
        return "{" + ",".join("[%s]=%s" % (lua_literal(k), lua_literal(v)) for k, v in value.items()) + "}"
    raise TypeError(type(value))


class LayoutOracle:
    """A luajit process running tools/dump_layout.lua; `run(spec)` returns its JSON."""

    def __init__(self):
        self.proc = subprocess.Popen(
            ["luajit", str(ROOT / "tools" / "dump_layout.lua")],
            cwd=ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8", bufsize=1,
        )
        self.fonts_measured = set()

    def close(self):
        if self.proc.poll() is None:
            self.proc.stdin.write("QUIT\n")
            self.proc.stdin.flush()
            self.proc.wait(timeout=10)

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()

    def _answer_measure(self, request):
        face, size, wrap_width, text = request.split("\t", 3)
        path, size, wrap_width = font_path(face), float(size), float(wrap_width)
        self.fonts_measured.add(path.name)
        lines = wrap(path, size, text, wrap_width)
        width = max(text_width(path, size, line) for line in lines)
        self.proc.stdin.write("%.6f\t%.6f\t%s\n" % (width, line_height(path, size), US.join(lines)))
        self.proc.stdin.flush()

    def run(self, spec):
        import json

        self.proc.stdin.write("RUN\t" + lua_literal(spec) + "\n")
        self.proc.stdin.flush()
        while True:
            line = self.proc.stdout.readline()
            if not line:
                raise RuntimeError("dump_layout.lua exited (code %s)" % self.proc.poll())
            tag, _, rest = line.rstrip("\n").partition("\t")
            if tag == "M":
                self._answer_measure(rest)
            elif tag == "R":
                return json.loads(rest)
            elif tag == "E":
                raise RuntimeError("dump_layout.lua: " + json.loads(rest))
