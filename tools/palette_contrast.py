"""WCAG contrast of candidate palette colours versus black outline and the three reference scenes."""
def lin(c):
    c /= 255
    return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
def L(h):
    h = h.lstrip("#"); r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
def cr(a, b):
    la, lb = sorted((L(a), L(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)
def fl(h):
    h = h.lstrip("#"); return tuple(round(int(h[i:i + 2], 16) / 255, 3) for i in (0, 2, 4))

SCENES = {"snow #EEF3F8": "#EEF3F8", "forest #14231A": "#14231A", "sky #6FA6DC": "#6FA6DC", "desert #D9B97C": "#D9B97C"}
OUTLINE = "#000000"
THEMES = {
 "alliance":  ("#C9DDFF", "#9CC0F5", "#E6BE55", "#040A1A"),
 "horde":     ("#F08A78", "#E0A468", "#CF8A4A", "#1A0604"),
 "contested": ("#FFC247", "#F2DFA4", "#E6B94A", "#1A1004"),
 "sanctuary": ("#F4F7FA", "#BCC8D4", "#D8E0E9", "#070B12"),
 "neutral":   ("#B4D8A0", "#D6C687", "#C9B05F", "#06100A"),
 "ffa":       ("#FF4A3D", "#F2B5AE", "#D9382E", "#1C0403"),
 "danger":    ("#FF9A3C", "#FF9A3C", "#B3261E", "#4A0C07"),
}
print("%-10s %-8s %-7s vs outline | %s" % ("theme", "role", "hex", " | ".join(SCENES)))
for t, (p, s, a, sh) in THEMES.items():
    for role, h in (("primary", p), ("second", s), ("accent", a)):
        print("%-10s %-8s %-7s %5.1f:1     | %s" % (t, role, h, cr(h, OUTLINE), " | ".join("%4.1f" % cr(h, v) for v in SCENES.values())))
print()
for t, (p, s, a, sh) in THEMES.items():
    print(t, "primary", fl(p), "secondary", fl(s), "accent", fl(a), "shadow", fl(sh))
# text colour that must stay readable in the settings window (Baggler panel 0.055,0.055,0.065)
print("accent #F0C966 on Baggler bg #0E0E10: %.1f" % cr("#F0C966", "#0E0E10"))
print("brand #5EC8FF on bg: %.1f" % cr("#5EC8FF", "#0E0E10"))
print("muted #9A9AA6 on bg: %.1f ; text #E9E9EE: %.1f" % (cr("#9A9AA6", "#0E0E10"), cr("#E9E9EE", "#0E0E10")))
print("native Blizzard zone text #FFEDC2 vs outline: %.1f" % cr("#FFEDC2", OUTLINE))
