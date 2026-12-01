"""Lists which client functions and methods called by the add-on are annotated as protected,
forbidden or secret-returning in the game's API documentation export.

Run from the project root:  python3 tools/protected_methods.py
Evidence class: STATIC (reads reference/wow-ui-source and addon/Zoner, runs nothing in a game).
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "reference" / "wow-ui-source" / "Interface" / "AddOns" / "Blizzard_APIDocumentationGenerated"
ADDON = ROOT / "addon" / "Zoner"

# Anything annotated with one of these flags needs a note in COMPLIANCE.md.
FLAGS = ("IsProtectedFunction", "RequiresHardwareEvent", "Forbidden", "SecretReturns", "ConditionalSecret")

ENTRY = re.compile(r'\{\s*Name = "(?P<name>[A-Za-z_0-9]+)",\s*Type = "Function",(?P<body>.*?)\n\t\t\},', re.S)


def called_names():
    """Method and function names the add-on calls: obj:Name( or obj.Name( or Name(."""
    names = {}
    for path in sorted(ADDON.glob("*.lua")):
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if line.strip().startswith("--"):
                continue
            for match in re.finditer(r"[:.]?([A-Za-z_][A-Za-z_0-9]*)\(", line):
                names.setdefault(match.group(1), []).append(f"{path.name}:{number}")
    return names


def flagged_functions():
    found = {}
    for path in sorted(DOCS.glob("*.lua")):
        text = path.read_text(encoding="utf-8")
        for match in ENTRY.finditer(text):
            body = match.group("body")
            header = body.split("Arguments", 1)[0].split("Returns", 1)[0]
            flags = [flag for flag in FLAGS if flag in header or (flag in ("SecretReturns", "ConditionalSecret") and flag in body)]
            if flags:
                found.setdefault(match.group("name"), []).append((path.name, flags))
    return found


def main():
    if not DOCS.is_dir():
        print("API documentation export not found:", DOCS)
        return 1
    used = called_names()
    flagged = flagged_functions()
    hits = sorted(name for name in used if name in flagged)
    print(f"functions/methods called by the add-on: {len(used)}; annotated in the export: {len(hits)}")
    for name in hits:
        where = ", ".join(sorted(set(used[name]))[:6])
        docs = "; ".join(f"{doc} {'/'.join(flags)}" for doc, flags in flagged[name][:3])
        print(f"{name:28s} used at {where}")
        print(f"{'':28s} documented in {docs}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
