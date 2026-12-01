#!/usr/bin/env python3
"""Compares the settings-window copy and the chat strings with docs/DESIGN.md 8 and 9.

    /usr/bin/python3 tools/check_design_copy.py          (from the project root)

Rows, labels and tooltips come from the REAL Options.lua (dump_layout.lua builds the
window on stub frames); the expected text is parsed out of the DESIGN tables, not
retyped. Slash help is built by the real Slash.lua. Exit code 1 if anything differs.
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import preview_bridge as bridge  # noqa: E402

DESIGN = (bridge.ROOT / "docs" / "DESIGN.md").read_text(encoding="utf-8")
ADDON = bridge.ROOT / "addon" / "Zoner"
TAB_IDS = ["look", "timing", "behaviour"]
SECTIONS = ["### 8.1 Look tab", "### 8.2 Timing tab", "### 8.3 Behaviour tab"]


def table_rows(start, end):
    block = DESIGN.split(start, 1)[1].split(end, 1)[0]
    rows = []
    for line in block.splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) >= 4 and not set(line) <= set("|-: "):
            rows.append(cells)
    return rows[1:]  # header


def expected_for_tab(index):
    end = SECTIONS[index + 1] if index + 1 < len(SECTIONS) else "## 9."
    expected = []
    for cells in table_rows(SECTIONS[index], end):
        label = cells[0]
        control, tip = cells[1], cells[3]
        if label.startswith("(button)"):
            found = re.search(r'"(.*)"', label)
            label = found.group(1) if found else label
        expected.append((label, control, tip.strip('"')))
    return expected


def check_palette(oracle):
    """DESIGN 4 table (hex and 3-place floats) against Design.THEMES as loaded by luajit."""
    code = oracle.run(dict(type="themes"))
    section = DESIGN.split("## 4. Palette", 1)[1].split("Danger overlay is NOT", 1)[0]
    failures, checked = [], 0
    for line in section.splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        theme = re.match(r"(alliance|horde|contested|sanctuary|neutral|ffa)", cells[0]) if cells else None
        if not theme or len(cells) < 5:
            continue
        for role, cell in zip(("primary", "secondary", "accent", "shadow"), cells[1:5]):
            wanted = [float(v) for v in re.findall(r"(\d\.\d{3})", cell)]
            actual = [round(v, 3) for v in code["themes"][theme.group(1)][role]]
            checked += 1
            if actual != wanted:
                failures.append("palette %s.%s: code %s, DESIGN %s" % (theme.group(1), role, actual, wanted))
    return checked, failures


def main():
    failures, checked = [], 0
    with bridge.LayoutOracle() as oracle:
        palette_checked, palette_failures = check_palette(oracle)
        checked += palette_checked
        failures += palette_failures
        for index, tab_id in enumerate(TAB_IDS):
            dump = oracle.run(dict(type="options", w=1920, h=1080, tab=index + 1))
            rows = [r for r in dump["rows"] if r["tab"] == tab_id]
            expected = expected_for_tab(index)
            if len(rows) != len(expected):
                failures.append("%s: %d rows in code, %d in DESIGN" % (tab_id, len(rows), len(expected)))
                continue
            for row, (label, control, tip) in zip(rows, expected):
                checked += 1
                is_caption = row["kind"] == "caption"
                code_label = row["label"].upper() if is_caption else row["label"]
                if code_label != label:
                    failures.append("%s label: code %r, DESIGN %r" % (tab_id, code_label, label))
                if not is_caption and (row.get("tip") or "") != tip:
                    failures.append("%s tooltip for %r:\n    code   %r\n    DESIGN %r" % (tab_id, label, row.get("tip"), tip))
    section = DESIGN.split("## 9. Strings", 1)[1].split("Slash help", 1)[0]
    source = "\n".join(p.read_text(encoding="utf-8") for p in sorted(list(ADDON.glob("*.lua")) + list(ADDON.glob("*.toc"))))
    for key, text in re.findall(r"^\| (.+?) \| (.+?) \|$", section, re.M):
        literal = re.fullmatch(r"`([^`]+)`", text)  # only cells that are exactly one literal string
        if not literal or "%s%s" in literal.group(1):
            continue
        checked += 1
        wanted = literal.group(1)
        if wanted not in source and wanted.replace('"', '\\"') not in source:
            failures.append("DESIGN 9 %r: %r not found in addon/*.lua or the .toc" % (key, wanted))
    print("checked %d items against DESIGN 8/9" % checked)
    for failure in failures:
        print("DIFF", failure)
    print("RESULT:", "all matched" if not failures else "%d difference(s)" % len(failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
