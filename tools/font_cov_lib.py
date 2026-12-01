"""Stdlib TrueType cmap reader (formats 4 and 12) used by font_coverage.py."""
import struct, sys, hashlib

def cmap(path):
    d = open(path, "rb").read()
    n = struct.unpack(">H", d[4:6])[0]
    tabs = {}
    for i in range(n):
        tag, _, off, ln = struct.unpack(">4sIII", d[12 + 16 * i:28 + 16 * i])
        tabs[tag.decode()] = (off, ln)
    off = tabs["cmap"][0]
    nsub = struct.unpack(">H", d[off + 2:off + 4])[0]
    cps = set()
    for i in range(nsub):
        pid, eid, so = struct.unpack(">HHI", d[off + 4 + 8 * i:off + 12 + 8 * i])
        fmt = struct.unpack(">H", d[off + so:off + so + 2])[0]
        base = off + so
        if fmt == 4:
            segx2 = struct.unpack(">H", d[base + 6:base + 8])[0]
            sc = segx2 // 2
            ends = struct.unpack(">%dH" % sc, d[base + 14:base + 14 + segx2])
            starts = struct.unpack(">%dH" % sc, d[base + 16 + segx2:base + 16 + 2 * segx2])
            for s, e in zip(starts, ends):
                if s == 0xFFFF:
                    continue
                cps.update(range(s, e + 1))
        elif fmt == 12:
            ng = struct.unpack(">I", d[base + 12:base + 16])[0]
            for g in range(ng):
                s, e, _ = struct.unpack(">III", d[base + 16 + 12 * g:base + 28 + 12 * g])
                cps.update(range(s, e + 1))
    return cps, tabs, d

def name_strings(d, tabs):
    off = tabs["name"][0]
    count, so = struct.unpack(">HH", d[off + 2:off + 6])
    out = {}
    for i in range(count):
        pid, eid, lid, nid, ln, o = struct.unpack(">HHHHHH", d[off + 6 + 12 * i:off + 18 + 12 * i])
        raw = d[off + so + o:off + so + o + ln]
        s = raw.decode("utf-16-be", "ignore") if pid in (0, 3) else raw.decode("latin-1")
        if nid in (0, 1, 2, 4, 13, 14) and nid not in out:
            out[nid] = s
    return out

