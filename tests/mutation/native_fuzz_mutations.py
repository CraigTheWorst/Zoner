"""Mutation-validates tests/fuzz/fuzz_native.lua without deleting anything.

Each mutation breaks the native-banner policy in Events.lua in a NEW copy of the add-on (the real tree is only read),
then runs the native differential fuzz against the copy through WF_ADDON. A mutation is CAUGHT BY FUZZ when the fuzz exits
non-zero. The scenario file s95 is run too, to show which mutations only the scenarios notice.

Usage: python3 tests/mutation/native_fuzz_mutations.py /tmp/<new-unique-dir> [path/to/addon/Zoner]
The directory must not exist yet; nothing is ever removed. The optional second argument is the add-on folder to copy
(default addon/Zoner), so a pinned snapshot can be mutated while the working tree is changing.
"""
import subprocess
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / 'addon/Zoner'

SUBZONE_CLEAR_IN_HOOK = ('      if Events.ShouldHideSubzoneBanner() then\n        hideNativeSubzoneBanner()\n      end\n', '')
SUBZONE_CLEAR_AT_PRESENT = ('  if kind == "zone" and nativeHidingOn() then\n    hideNativeSubzoneBanner()\n  end\n', '')

# (id, behaviour broken, [(old, new), ...])
MUTATIONS = [
    ('R1-full', 'finding R1 reverted completely: neither the zone-banner hook nor the evaluate safety net clears a visible subzone banner',
     [SUBZONE_CLEAR_IN_HOOK, SUBZONE_CLEAR_AT_PRESENT]),
    ('R1-hook', 'finding R1, first half reverted: the ZoneTextFrame hook no longer clears a visible subzone banner',
     [SUBZONE_CLEAR_IN_HOOK]),
    ('R1-safety-net', 'finding R1, second half reverted: settling an approved zone entry no longer clears a visible subzone banner',
     [SUBZONE_CLEAR_AT_PRESENT]),
    ('P1', 'policy: the native hook ignores Disabled mode',
     [('return ns.nativeHook == "ok" and ns.Get("hideNativeZoneText") and ns.Get("mode") ~= "disabled"',
       'return ns.nativeHook == "ok" and ns.Get("hideNativeZoneText")')]),
    ('P2', 'policy: every subzone step hides the native subzone banner, not only zone entries',
     [('return zoneText ~= settledZone', 'return true')]),
    ('P3', 'policy: the zone name banner is no longer hidden by the OnShow hook',
     [('      pcall(frame.Hide, frame)\n      -- A zone entry', '      -- A zone entry')]),
]


def run(command, env_addon):
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True,
                            env={'WF_ADDON': str(env_addon), 'PATH': '/usr/bin:/bin:/usr/local/bin'})
    return result.returncode, (result.stdout + result.stderr).strip().splitlines()


def main():
    base = Path(sys.argv[1])
    if base.exists():
        sys.exit(f'{base} exists already; pass a new unique directory (nothing is deleted)')
    control = base / 'control' / 'Zoner'
    shutil.copytree(SOURCE, control)
    code, lines = run(['luajit', 'tests/fuzz/fuzz_native.lua', '1', '150', '150'], control)
    print(f'control (unmutated copy): fuzz exit {code}: {lines[-1]}')
    for ident, behaviour, edits in MUTATIONS:
        copy = base / ident / 'Zoner'
        shutil.copytree(SOURCE, copy)
        target = copy / 'Events.lua'
        text = target.read_text()
        for old, new in edits:
            if text.count(old) != 1:
                sys.exit(f'{ident}: pattern found {text.count(old)}x, the mutation is stale')
            text = text.replace(old, new)
        target.write_text(text)
        fuzz_code, fuzz_lines = run(['luajit', 'tests/fuzz/fuzz_native.lua', '1', '150', '150'], copy)
        scenario_code, scenario_lines = run(['luajit', 'tests/scenarios/s95_independent_findings.lua'], copy)
        failing = [line for line in scenario_lines if line.startswith('FAIL')]
        print(f'{ident}: fuzz {"CAUGHT" if fuzz_code else "NOT CAUGHT"} ({fuzz_lines[-1]}); '
              f's95 {"fails " + str(len(failing)) if scenario_code else "passes"}; {behaviour}')


if __name__ == '__main__':
    main()
