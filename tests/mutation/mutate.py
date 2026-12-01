#!/usr/bin/env python3
"""Mutation sanity check for the QA scenarios (AUTOMATED).

Copies addon/Zoner to /tmp/zn-mut/Zoner, applies ONE deliberate defect to the
COPY (never the real source), runs the scenario suite against the copy through
WF_ADDON, and records which tests failed. A mutation that no test catches means the
suite does not really test that behaviour. Run from the project root:

    /usr/bin/python3 tests/mutation/mutate.py
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'addon/Zoner'
WORK = Path('/tmp/zn-mut')
COPY = WORK / 'Zoner'
REPORT = ROOT / 'tests/reports/mutation-results.md'

# (id, behaviour, file, old text, new text)
MUTATIONS = [
    ('M1', 'cooldown never applies', 'Rules.lua',
     'if elapsed >= 0 and elapsed < cooldown then', 'if elapsed >= 0 and elapsed < 0 then'),
    ('M2', 'cooldown boundary off by one (<= instead of <)', 'Rules.lua',
     'if elapsed >= 0 and elapsed < cooldown then', 'if elapsed >= 0 and elapsed <= cooldown then'),
    ('M3', 'no-backlog rule broken: combat-suppressed arrivals are retried later', 'Events.lua',
     '  record(kind, reason, show, info.zone)\n',
     '  record(kind, reason, show, info.zone)\n  if reason == "combat" then after(2, function() present(info, kind) end) end\n'),
    ('M4', 'frequency=character reads the session memory instead of the saved history', 'Rules.lua',
     'state.charVisited and state.charVisited[key] then', 'state.session and state.session[key] then'),
    ('M5', 'debounce: stale evaluations are no longer cancelled', 'Events.lua',
     '  if gen ~= generation then\n    return\n  end\n', ''),
    ('M6', 'raid suppression checks the wrong instance type', 'Rules.lua',
     'instanceType == "raid" then', 'instanceType == "party" then'),
    ('M7', 'PEW after /reload announces', 'Events.lua',
     'reloadPending = isReloadingUi == true', 'reloadPending = false'),
    ('M8', 'announcement frame takes mouse input', 'Announcer.lua',
     'frame:EnableMouse(false)', 'frame:EnableMouse(true)'),
    ('M9', 'OnUpdate is not removed when the animation ends', 'Announcer.lua',
     '  frame:SetScript("OnUpdate", nil)\n', ''),
    ('M10', 'native zone text hook ignores disabled mode', 'Events.lua',
     'return ns.nativeHook == "ok" and ns.Get("hideNativeZoneText") and ns.Get("mode") ~= "disabled"',
     'return ns.nativeHook == "ok" and ns.Get("hideNativeZoneText")'),
    ('M11', 'danger gap off by one', 'Zone.lua', 'local DANGER_GAP = 5', 'local DANGER_GAP = 4'),
    ('M12', 'secret values are not rejected as levels', 'Zone.lua',
     'and not isSecret(value)\n', '\n'),
    ('M13', 'vertical position uses width instead of height', 'Announcer.lua',
     '(settings.posY or 0) / 100 * height', '(settings.posY or 0) / 100 * width'),
    ('M14', 'suppressed visits burn the first-visit record (Commit before the decision)', 'Events.lua',
     '  local show, reason = ns.Rules.Decide(settings, info, kind, state, gatherEnv())\n',
     '  ns.Rules.Commit(settings, info, kind, state)\n  local show, reason = ns.Rules.Decide(settings, info, kind, state, gatherEnv())\n'),
    ('M15', 'disabling no longer clears the card on screen (fix wave 6 F-02 replaced the cancel-pending-evaluation rule)', 'Events.lua',
     '  if key == "mode" and value == "disabled" then\n    -- No generation bump',
     '  if key == "mode" and value == "disabled-never" then\n    -- No generation bump'),
]


def reset_copy():
    if WORK.exists():
        shutil.rmtree(WORK)
    WORK.mkdir(parents=True)
    shutil.copytree(SOURCE, COPY)


def run_suite():
    env = {'WF_ADDON': str(COPY), 'PATH': '/usr/bin:/bin:/usr/sbin:/usr/local/bin'}
    result = subprocess.run(['bash', 'tests/run_all.sh', '--scenarios'], cwd=ROOT, env=env,
                            capture_output=True, text=True)
    failures = re.findall(r'^FAIL  (.*)$', result.stdout, re.M)
    return result.returncode, failures


def main():
    reset_copy()
    baseline_code, baseline_failures = run_suite()
    lines = ['# Mutation sanity results (AUTOMATED)', '',
             'Each row breaks ONE behaviour in a COPY of the add-on (`/tmp/zn-mut/Zoner`; the real source is never edited)',
             'and runs `WF_ADDON=/tmp/zn-mut/Zoner bash tests/run_all.sh --scenarios`. CAUGHT means at least one test',
             'that passes on the unmutated copy now fails.', '',
             'Command: `/usr/bin/python3 tests/mutation/mutate.py`', '',
             f'Baseline on an unmutated copy: exit {baseline_code}, failing tests: {len(baseline_failures)}'
             + (' (' + '; '.join(baseline_failures) + ')' if baseline_failures else ''), '',
             '| ID | Behaviour broken | Result | New failing tests (count: first 3) |', '|---|---|---|---|']
    uncaught = []
    for ident, behaviour, filename, old, new in MUTATIONS:
        reset_copy()
        target = COPY / filename
        text = target.read_text()
        if text.count(old) != 1:
            lines.append(f'| {ident} | {behaviour} | NOT APPLIED (pattern found {text.count(old)}x) | |')
            uncaught.append(ident)
            continue
        target.write_text(text.replace(old, new))
        _, failures = run_suite()
        new_failures = [f for f in failures if f not in baseline_failures]
        verdict = 'CAUGHT' if new_failures else 'NOT CAUGHT'
        if not new_failures:
            uncaught.append(ident)
        shown = '; '.join(new_failures[:3]).replace('|', '/')
        lines.append(f'| {ident} | {behaviour} | {verdict} | {len(new_failures)}: {shown} |')
        print(f'{ident}: {verdict} ({len(new_failures)} new failing tests) {behaviour}', flush=True)
    reset_copy()
    lines += ['', f'{len(MUTATIONS) - len(uncaught)} of {len(MUTATIONS)} mutations caught.'
              + (' NOT CAUGHT / NOT APPLIED: ' + ', '.join(uncaught) if uncaught else '')]
    REPORT.write_text('\n'.join(lines) + '\n')
    print(f'wrote {REPORT.relative_to(ROOT)}')
    sys.exit(1 if uncaught else 0)


if __name__ == '__main__':
    main()
