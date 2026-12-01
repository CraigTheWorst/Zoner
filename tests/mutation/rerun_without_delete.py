"""Re-runs the 15 mutations of tests/mutation/mutate.py without deleting anything.

mutate.py rebuilds /tmp/zn-mut with shutil.rmtree before every mutation. This variant takes the
same MUTATIONS table but copies the add-on into a NEW directory per mutation under a unique root,
so nothing is ever removed. The real add-on tree is only read.

Usage: python3 tests/mutation/rerun_without_delete.py /tmp/zn-qa-t20-mut-<unique> [report.md]
The root must not exist yet. The report (default: stdout only) lists baseline and per-mutation results.
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mutate  # noqa: E402  (MUTATIONS, ROOT, SOURCE; importing runs nothing, main is guarded)


def run_suite(addon_copy):
    env = {'WF_ADDON': str(addon_copy), 'PATH': '/usr/bin:/bin:/usr/sbin:/usr/local/bin'}
    result = subprocess.run(['bash', 'tests/run_all.sh', '--scenarios'], cwd=mutate.ROOT, env=env,
                            capture_output=True, text=True)
    failures = re.findall(r'^FAIL  (.*)$', result.stdout, re.M)
    summary = re.findall(r'=== SUMMARY: (.*)$', result.stdout, re.M)
    return result.returncode, failures, summary[-1] if summary else 'no summary line'


def fresh_copy(root, name):
    destination = root / name / 'Zoner'
    shutil.copytree(mutate.SOURCE, destination)
    return destination


def main():
    root = Path(sys.argv[1])
    report_path = Path(sys.argv[2]) if len(sys.argv) > 2 else None
    if root.exists():
        sys.exit(f'{root} exists already; pass a new unique directory (nothing is deleted)')
    baseline_code, baseline_failures, baseline_summary = run_suite(fresh_copy(root, 'baseline'))
    lines = [f'Baseline on an unmutated copy: exit {baseline_code}, failing tests: {len(baseline_failures)}; {baseline_summary}', '',
             '| ID | Behaviour broken | Result | New failing tests |', '|---|---|---|---|']
    uncaught = []
    for ident, behaviour, filename, old, new in mutate.MUTATIONS:
        target = fresh_copy(root, ident) / filename
        text = target.read_text()
        if text.count(old) != 1:
            lines.append(f'| {ident} | {behaviour} | NOT APPLIED (pattern found {text.count(old)}x) | |')
            uncaught.append(ident)
            continue
        target.write_text(text.replace(old, new))
        _, failures, _ = run_suite(target.parent)
        new_failures = [f for f in failures if f not in baseline_failures]
        if not new_failures:
            uncaught.append(ident)
        lines.append(f'| {ident} | {behaviour} | {"CAUGHT" if new_failures else "NOT CAUGHT"} | {len(new_failures)} |')
        print(f'{ident}: {"CAUGHT" if new_failures else "NOT CAUGHT"} ({len(new_failures)} new failing tests)', flush=True)
    lines += ['', f'{len(mutate.MUTATIONS) - len(uncaught)} of {len(mutate.MUTATIONS)} mutations caught.']
    text = '\n'.join(lines) + '\n'
    print(text)
    if report_path:
        report_path.write_text(text)
    sys.exit(1 if uncaught or baseline_failures else 0)


if __name__ == '__main__':
    main()
