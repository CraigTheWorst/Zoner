"""Check that the shipped fonts contain every code point the layout whitelist allows (stdlib only).

Usage: python3 tools/font_coverage.py assets-src/fonts/*.ttf
The cmap parser lives in font_cov_lib.py (formats 4 and 12). Exit status 1 if any font lacks a whitelisted code point.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from font_cov_lib import cmap  # noqa: E402

WHITELIST = (list(range(0x20, 0x7F)) + list(range(0xA0, 0x100)) +
             [0x152, 0x153, 0x160, 0x161, 0x178, 0x17D, 0x17E, 0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D])

failed = False
for path in sys.argv[1:]:
    cps, _, _ = cmap(path)
    missing = ["U+%04X" % c for c in WHITELIST if c not in cps]
    print("%-24s %d whitelisted code points, missing: %s" % (os.path.basename(path), len(WHITELIST), missing or "none"))
    failed = failed or bool(missing)
sys.exit(1 if failed else 0)
