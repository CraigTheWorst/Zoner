#!/usr/bin/env python3
"""Conservative lexical API audit; not a Lua type checker or runtime verdict."""
import sys
sys.dont_write_bytecode = True
from collections import Counter
import hashlib
import re
from gen_widget_api import ROOT, build, tokens, scalar
from api_audit_refine import ENGINE_PRIMITIVES, guard_status, refine

STDLIB = set('assert collectgarbage dofile error getfenv getmetatable ipairs load loadfile loadstring next pairs pcall print rawequal rawget rawset select setfenv setmetatable tonumber tostring type unpack xpcall'.split())
LIBRARIES = {'math', 'string', 'table', 'coroutine', 'os', 'debug', 'io', 'utf8', 'bit', 'bit32'}
STRINGS = set('SANCTUARY_TERRITORY CONTESTED_TERRITORY FREE_FOR_ALL_TERRITORY COMBAT_ZONE FACTION_CONTROLLED_TERRITORY FACTION_ALLIANCE FACTION_HORDE UNIT_LEVEL_TEMPLATE LEVEL STANDARD_TEXT_FONT'.split())
KEYWORDS = set('if elseif while for function return and or not end then do in repeat until local'.split())


def audit(data, files):
    rows = set()
    methods = {}
    for owner, members in data['direct_widgets'].items():
        for method in members:
            methods.setdefault(method, []).append(owner)
    locale = files.get(ROOT / 'addon/Zoner/Locale.lua', '')
    guard = bool(re.search(r'function\s+L\.GlobalOr\(globalName,\s*fallback\).*?local\s+value\s*=\s*_G\[globalName\].*?type\(value\)\s*==\s*"string".*?return\s+fallback', locale, re.S))
    for path, text in files.items():
        ts = tokens(text)
        aliases = {}
        # File-wide alias union: ambiguous/reassigned locals remain assumptions.
        clean = ' '.join(t for t, _ in ts)
        for m in re.finditer(r'local\s+(\w+)\s*=\s*(?:_G\s*\.\s*)?(C_\w+|Settings)\b', clean):
            aliases.setdefault(m[1], set()).add(m[2])
        locals_ = set()
        for m in re.finditer(r'\blocal\s+(?:function\s+)?([\w\s,]+?)(?=\s*=|\s*\()', clean):
            locals_.update(re.findall(r'\w+', m[1]))
        for m in re.finditer(r'\bfunction\s*[\w.:\s]*\(([^)]*)\)', clean):
            locals_.update(re.findall(r'\w+', m[1]))
        for i, (token, line) in enumerate(ts):
            previous = ts[i - 1][0] if i else ''
            after = ts[i + 1][0] if i + 1 < len(ts) else ''
            name, category, note, evidence = token, None, '', ''
            if token.startswith(('"', "'")):
                name = scalar(token)
                if name in STRINGS:
                    category = 'UNVERIFIED-STRING'
                    nearby = ' '.join(t for t, _ in ts[max(0, i-4):i])
                    note = ('nil/type guard: L.GlobalOr fallback observed (Locale.lua); not runtime-verified'
                            if 'GlobalOr' in nearby and guard else 'nil/type guard: REVIEW; no verified helper at this reference')
                elif name in data['events']:
                    category, note = 'DOCUMENTED', 'event literal; registration/dispatch not proven'
                    evidence = data['sources'].get('event:' + name, '')
                elif re.fullmatch(r'[A-Z]+(?:_[A-Z]+)+', name) and 'RegisterEvent' in ' '.join(t for t, _ in ts[max(0,i-4):i]):
                    category, note = 'ASSUMED', 'event literal absent from generated docs'
            elif re.fullmatch(r'[A-Za-z_]\w*', token):
                if previous == ':' and after == '(':
                    if i >= 3 and ts[i-3][0] == 'function':
                        continue
                    name = ':' + token
                    category = 'ASSUMED'
                    if token in methods:
                        owners = methods[token]
                        note = 'method name DOCUMENTED on ' + ', '.join(owners) + '; receiver type/inheritance UNVERIFIED'
                        if any(data['metadata'][o + ':' + token].get('IsProtectedFunction') for o in owners):
                            note += '; protected annotation: runtime object/context restrictions apply'
                        evidence = data['sources'][owners[0] + ':' + token]
                    elif token in {'find', 'match', 'gmatch', 'gsub', 'sub', 'lower', 'upper', 'format', 'byte', 'len'}:
                        category, note = 'LUA-STDLIB', 'string method convention; receiver type unproven'
                    else:
                        note = 'not a generated widget method; may be addon method or UI mixin'
                elif previous == '.' and i >= 2:
                    base = ts[i-2][0]
                    if base == '_G':
                        name = token
                        if token in data['globals']:
                            category = 'DOCUMENTED'
                        elif token in STRINGS:
                            category, note = 'UNVERIFIED-STRING', 'nil/type guard: REVIEW direct global reference'
                        else:
                            category, note = 'ASSUMED', 'global/table/object existence outside generated function inventory'
                    elif base in LIBRARIES:
                        name, category, note = base + '.' + token, 'LUA-STDLIB', 'library reference; client Lua version/extensions not verified'
                    elif base in data['namespaces'] or base.startswith('C_') or base == 'Settings' or base in aliases:
                        targets = aliases.get(base, {base})
                        name = '|'.join(sorted(targets)) + '.' + token
                        found = len(targets) == 1 and token in data['namespaces'].get(next(iter(targets)), {})
                        category = 'DOCUMENTED' if found and base not in aliases else 'ASSUMED'
                        note = ('alias target member DOCUMENTED; lexical alias/scope not proven' if found and base in aliases
                                else 'not in generated docs; Lua wrapper may be defined in UI source' if not found else '')
                elif previous not in ('.', ':') and token not in locals_ and previous != 'function':
                    if token in data['globals']:
                        category = 'DOCUMENTED'
                    elif token in STDLIB and after == '(':
                        category = 'LUA-STDLIB'
                    elif token in STRINGS:
                        category, note = 'UNVERIFIED-STRING', 'nil/type guard: REVIEW direct global reference'
                    elif after == '(' and token not in KEYWORDS:
                        category, note = 'ASSUMED', 'unresolved call; may be local helper, Lua wrapper or undocumented engine function'
            if category:
                evidence = evidence or data['sources'].get(name, '')
                rows.add((str(path.relative_to(ROOT)), line, name, category, note, evidence))
    return sorted(rows)


def event_rows(data, files):
    """Events named only as handler-table keys (handlers.PLAYER_LOGIN), which the
    token pass cannot see because they are identifiers, not string literals."""
    rows = set()
    for path, text in files.items():
        for number, source in enumerate(text.splitlines(), 1):
            if source.strip().startswith('--'):
                continue
            for name in re.findall(r'\bhandlers\.([A-Z][A-Z0-9_]+)\b', source):
                if name in data['events']:
                    rows.add((str(path.relative_to(ROOT)), number, name, 'DOCUMENTED',
                              'event name (handler table key); registered through a loop over the table',
                              data['sources'].get('event:' + name, '')))
                else:
                    rows.add((str(path.relative_to(ROOT)), number, name, 'ASSUMED', 'event absent from generated docs', ''))
    return sorted(rows)


def main():
    data = build()
    files = {p: p.read_text() for p in sorted((ROOT / 'addon/Zoner').rglob('*.lua'))}
    if not files:
        raise RuntimeError('No addon Lua files found')
    rows = audit(data, files)
    rows += event_rows(data, files)
    rows, addon_owned = refine(rows, data, files)
    rows = [(p, l, n, c, guard_status(p, l, files) if c == 'UNVERIFIED-STRING' else note, e)
            for p, l, n, c, note, e in sorted(set(rows))]
    counts = Counter(row[3] for row in rows)
    lines = ['# Zoner static API audit', '',
             'STATIC ONLY — no client launched. Documentation presence is not runtime compatibility, taint safety, or permission.', '',
             '## Inventory schema', '',
             '`tests/harness/widget_api.lua` returns a plain Lua table (schema_version=1):', '',
             '- `widgets[documentationType][method] = true`: declared plus ASSUMED inherited methods.',
             '- `direct_widgets[documentationType][method] = true`: direct Functions entries only; nested argument/return Names excluded.',
             '- `globals[function] = true`; `namespaces[namespace][function] = true`; function-level Namespace overrides (including empty global namespace) honored.',
             '- `events[literalEventName] = true` (LiteralName preferred to documentation Name).',
             '- `inheritance[type] = {parentTypes...}`: explicit partial harness assumptions, not extracted inheritance facts; the generated docs contain no inheritance graph.',
             '- `protected_methods[type][method] = true`: IsProtectedFunction=true, including inherited declarations.',
             '- `metadata[qualifiedFunction]`: protection, secret, forbidden, hook and MayReturnNothing annotations preserved; `sources[qualifiedFunction]` gives source path.',
             '- `documentation_files`, `limitations`, `schema_version`: generation provenance and scope.', '',
             f'Parsed {data["documentation_files"]} documentation files; {len(data["widgets"])} widget types; {len(data["globals"])} global functions; {len(data["namespaces"])} namespaces; {len(data["events"])} events.', '',
             '## Classification and limitations', '',
             '- DOCUMENTED means exact generated global/namespace/event declaration only. It does not certify arguments, return handling, availability or secure execution.',
             '- ASSUMED includes unresolved calls, UI wrappers, object globals, lexical namespace aliases and widget calls whose receiver type is not proven. A documented method name is not proof it belongs to the actual receiver.',
             '- LUA-STDLIB denotes standard library conventions; client extensions/version availability are not tested.',
             '- UNVERIFIED-STRING means GlobalStrings/font globals lack a value/presence guarantee; guard nil and type before formatting. L.GlobalOr helper guard is recognized structurally, not proved by control-flow analysis.',
             '- Lexical scan excludes comments, retains string/event references, includes optional APIs passed as function values, and suppresses recognizable local declarations. It is not a full Lua parser/type checker: scope shadowing, reassignment, computed _G keys, dynamic event names, mixins and indirect calls need manual review. Unknown methods may be addon-owned, not defects.',
             '- Namespace aliases are file-wide candidates, deliberately ASSUMED. Inheritance is partial and assumed; direct documentation should be used for independent evidence.',
             '- Protected/secret/forbidden flags are distinct. Absence of a flag does not establish combat/taint safety. See docs/RESEARCH-API.md, especially §§3, 8–10.',
             '- Snapshot covers all addon Lua present when run, not TOC load/filter semantics. Rerun when concurrent addon work lands. No addon file is modified.', '',
             '## Audited snapshot', '', '| File | SHA-256 |', '|---|---|']
    for p, text in files.items():
        lines.append(f'| {p.relative_to(ROOT)} | `{hashlib.sha256(text.encode()).hexdigest()}` |')
    toc = ROOT / 'addon/Zoner/Zoner.toc'
    if toc.exists():
        missing = [x.strip() for x in toc.read_text().splitlines() if x.strip().endswith('.lua') and not (toc.parent / x.strip()).exists()]
        if missing:
            lines += ['', '**Missing TOC Lua files at audit time:** ' + ', '.join(missing)]
    lines += ['', '## Findings', '',
              f'{len(rows)} WoW API reference occurrences (plus {addon_owned} add-on-owned names that are not client API and are not listed): '
              + ', '.join(f'{k}={v}' for k, v in sorted(counts.items())) + '.', '',
              '### Second pass (tools/api_audit_refine.py)', '',
              '- ADDON-OWNED: methods/globals the add-on defines itself (`ns:Fire`, `record.refresh`, `ZonerDB`, ...) are not client API and are omitted from the table.',
              '- DOCUMENTED widget methods: the method NAME is documented on at least one widget type; the receiver is not resolved statically. The strict harness (tests/harness/widgets.lua) re-checks every call against the documented methods of the actual receiver type while the scenarios run.',
              '- DOCUMENTED globals/frames/templates: a definition exists in the Blizzard UI Lua/XML under reference/wow-ui-source (file:line given).',
              '- ASSUMED residue: engine primitives only (see the next section). Anything else ASSUMED is a defect candidate and fails the audit.', '',
              '### Explanation of every remaining ASSUMED entry', '']
    residue = [r for r in rows if r[3] == 'ASSUMED']
    unexplained = [r for r in residue if r[2] not in ENGINE_PRIMITIVES]
    for name in sorted({r[2] for r in residue}):
        places = ', '.join(f'{r[0].split("/")[-1]}:{r[1]}' for r in residue if r[2] == name)
        why = ENGINE_PRIMITIVES.get(name, 'UNEXPLAINED - report as a defect')
        lines.append(f'- `{name}` ({places}): {why}.')
    if not residue:
        lines.append('- none')
    lines += ['', '### UNVERIFIED-STRING references and their nil-guard status', '',
              '| Global | Location | Guard status |', '|---|---|---|']
    for p, l, n, c, note, e in rows:
        if c == 'UNVERIFIED-STRING':
            lines.append(f'| `{n}` | {p}:{l} | {note} |')
    lines += ['', '### All references', '',
              '| Reference | Classification | Addon location | Notes / evidence |', '|---|---|---|---|']
    for path, line, name, category, note, evidence in rows:
        detail = (note + ('; ' if note and evidence else '') + evidence).replace('|', '\\|')
        lines.append(f'| `{name.replace(chr(124), "/")}` | {category} | {path}:{line} | {detail} |')
    target = ROOT / 'tests/reports/api-audit.md'
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text('\n'.join(lines) + '\n')
    # Guard regression: string literals containing API-looking text must not be calls.
    probe = ROOT / 'addon/Zoner/__probe__.lua'
    probe_rows = audit(data, {probe: '-- MissingAPI()\nlocal x = "MissingAPI()"\nC_Timer.After(1, callback)\n_G.GetZoneText()\n'})
    assert not any(r[2] == 'MissingAPI' for r in probe_rows)
    assert any(r[2] == 'C_Timer.After' and r[3] == 'DOCUMENTED' for r in probe_rows)
    assert any(r[2] == 'GetZoneText' and r[3] == 'DOCUMENTED' for r in probe_rows)
    print(f'Generated {target.relative_to(ROOT)}: {len(files)} Lua files, {len(rows)} occurrences, {dict(sorted(counts.items()))}; scanner self-tests PASS')
    if unexplained:
        print('API AUDIT FAILED: unexplained ASSUMED references: ' + ', '.join(sorted({r[2] for r in unexplained})))
        sys.exit(1)


if __name__ == '__main__':
    main()
