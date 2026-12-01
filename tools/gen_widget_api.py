#!/usr/bin/env python3
"""Generate a static API inventory without executing reference Lua (stdlib only)."""
from pathlib import Path
import json
import re
import shutil
import subprocess
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / 'reference/wow-ui-source/Interface/AddOns/Blizzard_APIDocumentationGenerated'
TOKEN = re.compile(r'--\[(=*)\[.*?\]\1\]|--[^\n]*|\[(=*)\[.*?\]\2\]|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|[A-Za-z_][\w]*|\d+(?:\.\d+)?|[^\s]', re.S)


def tokens(text):
    return [(m.group(), text.count('\n', 0, m.start()) + 1) for m in TOKEN.finditer(text)
            if not m.group().startswith('--')]


def scalar(s) -> Any:
    if s == 'true':
        return True
    if s == 'false':
        return False
    if s.startswith(('"', "'")):
        # Documentation strings need only quote/backslash decoding, not execution.
        return re.sub(r'\\([\\"\'])', r'\1', s[1:-1])
    return s


class Parser:
    def __init__(self, text):
        self.ts = tokens(text)
        self.i = 0

    def table(self):
        assert self.ts[self.i][0] == '{'
        self.i += 1
        result = {}
        index = 1
        while self.ts[self.i][0] != '}':
            key = index
            if self.ts[self.i + 1][0] == '=':
                key = self.ts[self.i][0]
                self.i += 2
            else:
                index += 1
            if self.ts[self.i][0] == '{':
                value = self.table()
            else:
                parts = []
                while self.ts[self.i][0] not in (',', ';', '}'):
                    parts.append(self.ts[self.i][0])
                    self.i += 1
                value = scalar(''.join(parts))
            result[key] = value
            if self.ts[self.i][0] in (',', ';'):
                self.i += 1
        self.i += 1
        return result

    def document(self):
        while self.ts[self.i][0] != '{':
            self.i += 1
        return self.table()


# The export does not declare ScriptObject inheritance. These edges are explicit
# harness assumptions, NEVER promoted to direct documentation evidence.
PARENTS = {
    'SimpleFrameAPI': ['SimpleScriptRegionAPI'],
    'SimpleScriptRegionAPI': ['SimpleScriptRegionResizingAPI', 'SimpleAnimatableObjectAPI'],
    'SimpleRegionAPI': ['SimpleScriptRegionAPI'],
    'SimpleAnimatableObjectAPI': ['SimpleFrameScriptObjectAPI'],
    'SimpleFrameScriptObjectAPI': ['SimpleObjectAPI'],
    'SimpleFontAPI': ['SimpleObjectAPI'],
    'SimpleFontStringAPI': ['SimpleRegionAPI'],
    'SimpleTextureBaseAPI': ['SimpleRegionAPI'],
    'SimpleTextureAPI': ['SimpleTextureBaseAPI'],
    'SimpleLineAPI': ['SimpleTextureBaseAPI'],
    'SimpleAnimGroupAPI': ['SimpleFrameScriptObjectAPI'],
    'SimpleAnimAPI': ['SimpleFrameScriptObjectAPI'],
}
for _name in ('Alpha', 'Translation', 'Scale', 'Rotation', 'Path', 'FlipBook', 'TextureCoordTranslation', 'VertexColor'):
    PARENTS['SimpleAnim' + _name + 'API'] = ['SimpleAnimAPI']
for _name in ('Button', 'EditBox', 'Slider', 'ScrollFrame', 'StatusBar', 'Model', 'Cooldown', 'Browser'):
    PARENTS['Simple' + _name + 'API'] = ['SimpleFrameAPI']
PARENTS['SimpleCheckboxAPI'] = ['SimpleButtonAPI']
PARENTS['SimplePlayerModelAPI'] = ['SimpleModelAPI']
PARENTS['SimpleDressUpModelAPI'] = ['SimplePlayerModelAPI']


def build() -> dict[str, Any]:
    data: dict[str, Any] = dict(schema_version=1, widgets={}, direct_widgets={}, globals={}, namespaces={}, events={},
                inheritance={}, protected_methods={}, metadata={}, sources={}, limitations=[
                    'STATIC inventory only; no signatures, runtime availability, permission or taint guarantee.',
                    'widgets includes explicitly ASSUMED inheritance; direct_widgets is declaration-only.',
                    'Generated ScriptObject docs contain no inheritance graph; supplied edges are harness assumptions.',
                    'Absent protection annotations do not establish unrestricted runtime access.',
                    'UI Lua wrappers, XML mixins, GlobalStrings and native-binary-only APIs are not inventoried.'])
    files = sorted(DOCS.glob('*.lua'))
    if not files:
        raise RuntimeError('No generated API documentation found')
    for path in files:
        try:
            doc = Parser(path.read_text()).document()
        except (IndexError, AssertionError) as exc:
            raise ValueError(f'Cannot parse {path}') from exc
        owner = doc.get('Name')
        is_widget = doc.get('Type') == 'ScriptObject'
        if is_widget:
            data['direct_widgets'].setdefault(owner, {})
        for f in doc.get('Functions', {}).values():
            if not isinstance(f, dict) or f.get('Type') != 'Function':
                raise ValueError(f'Unexpected function entry: {path}: {f}')
            name = f['Name']
            namespace = f.get('Namespace', doc.get('Namespace', ''))
            if is_widget:
                data['direct_widgets'][owner][name] = True
                full = owner + ':' + name
            elif namespace:
                data['namespaces'].setdefault(namespace, {})[name] = True
                full = namespace + '.' + name
            else:
                data['globals'][name] = True
                full = name
            data['sources'][full] = str(path.relative_to(ROOT))
            data['metadata'][full] = {k: v for k, v in f.items() if isinstance(k, str) and
                                     ('Secret' in k or 'Forbidden' in k or k in ('IsProtectedFunction', 'SecureHooksAllowed', 'MayReturnNothing'))}
        for event in doc.get('Events', {}).values():
            name = event.get('LiteralName', event.get('Name'))
            if name:
                data['events'][name] = True
                data['sources']['event:' + name] = str(path.relative_to(ROOT))
    direct = data['direct_widgets']
    data['inheritance'] = {k: [p for p in v if p in direct] for k, v in PARENTS.items() if k in direct}

    def expand(name, seen=()):
        if name in seen:
            raise ValueError('Inheritance cycle: ' + name)
        result = {}
        for parent in data['inheritance'].get(name, []):
            result.update(expand(parent, seen + (name,)))
        result.update({m: name for m in direct[name]})
        return result

    for name in direct:
        origins = expand(name)
        data['widgets'][name] = {m: True for m in origins}
        data['protected_methods'][name] = {m: True for m, owner in origins.items()
                                           if data['metadata'][owner + ':' + m].get('IsProtectedFunction') is True}
    data['documentation_files'] = len(files)
    return data


def lua(value, depth=0):
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if isinstance(value, int):
        return str(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        value = dict(enumerate(value, 1))
    if isinstance(value, dict):
        indent = '  ' * depth
        return '{\n' + ''.join(indent + '  [' + lua(k) + '] = ' + lua(v, depth + 1) + ',\n'
                               for k, v in sorted(value.items(), key=lambda x: str(x[0]))) + indent + '}'
    raise TypeError(value)


def self_test(data):
    sample = Parser('local X={Name="X",Functions={{Name="Real",Type="Function",Arguments={{Name="fake",Type="string"}}}},Events={}}').document()
    assert list(sample['Functions'].values())[0]['Name'] == 'Real'
    assert 'fake' not in data['globals']
    assert data['direct_widgets']['SimpleFrameAPI']['RegisterEvent']
    assert 'eventName' not in data['direct_widgets']['SimpleFrameAPI']
    assert data['widgets']['SimpleAnimAlphaAPI']['SetDuration']
    assert data['widgets']['SimpleFrameAPI']['SetPoint']
    assert data['widgets']['SimpleFontStringAPI']['Show']
    assert data['widgets']['SimpleTextureAPI']['SetSize']
    assert data['namespaces']['C_Timer']['After']
    assert data['globals']['InCombatLockdown']
    assert data['events']['ZONE_CHANGED']
    assert data['protected_methods']['SimpleFrameAPI']['SetFrameStrata']


def main():
    data = build()
    self_test(data)
    target = ROOT / 'tests/harness/widget_api.lua'
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text('-- Generated by tools/gen_widget_api.py; do not edit.\n-- Inheritance is ASSUMED; direct_widgets contains only documented declarations.\nreturn ' + lua(data) + '\n')
    runtime = shutil.which('lua5.1') or shutil.which('lua')
    if runtime:
        subprocess.run([runtime, '-'], input=(
            'local a = dofile(' + lua(str(target)) + ')\n'
            'assert(a.widgets.SimpleFrameAPI.SetPoint)\n'
            'assert(a.widgets.SimpleFontStringAPI.Show)\n'
            'assert(a.widgets.SimpleAnimAlphaAPI.SetDuration)\n'
            'assert(not a.direct_widgets.SimpleFrameAPI.eventName)\n'
            'assert(a.namespaces.C_Timer.After and a.globals.InCombatLockdown)\n'
            'assert(a.events.ZONE_CHANGED)\n'
            'assert(a.protected_methods.SimpleFrameAPI.SetFrameStrata)\n'
            'print("Generated Lua load/schema assertions PASS")\n'
        ), text=True, check=True)
    else:
        print('Lua runtime unavailable; generated Lua load verification SKIPPED')
    print(f'Generated {target.relative_to(ROOT)}: {data["documentation_files"]} docs, {len(data["widgets"])} widget types, {len(data["globals"])} globals, {len(data["namespaces"])} namespaces, {len(data["events"])} events; self-tests PASS')


if __name__ == '__main__':
    main()
