"""Second-pass classification for tools/api_audit.py (STATIC; reads files only).

The first pass is purely lexical and calls every widget method, frame global and
Blizzard Lua helper ASSUMED. This pass resolves what the reference export can prove:

* methods defined by the add-on itself are ADDON-OWNED and leave the table (counted)
* a widget method whose name is documented on some widget type is DOCUMENTED
  (the receiver type is NOT resolved statically; tests/harness enforces it per receiver)
* globals, frames, templates and namespaces defined by Blizzard Lua or XML in
  reference/wow-ui-source are DOCUMENTED with file:line evidence
* what remains stays ASSUMED and is explained in the report
"""
import re
import subprocess

from gen_widget_api import ROOT

SOURCE = ROOT / 'reference/wow-ui-source/Interface'
# Engine primitives: used pervasively by Blizzard's UI Lua but defined natively, so
# neither the API docs nor any Lua/XML in the export defines them.
ENGINE_PRIMITIVES = {
    'CreateFrame': 'native frame factory',
    'CreateFont': 'native font factory (creates a global font object)',
    'geterrorhandler': 'native error-handler accessor',
    'hooksecurefunc': 'native secure-hook helper',
    'UIParent': 'native root frame, created by the engine before any Lua runs',
    ':SetOwner': 'native GameTooltip method, absent from the generated docs',
    ':GetOwner': 'native GameTooltip method, absent from the generated docs',
    ':AddLine': 'native GameTooltip method, absent from the generated docs',
}
ADDON_OWNED_GLOBALS = {'Zoner', 'ZonerDB', 'ZonerCharDB', 'SLASH_ZONERZN1', 'SLASH_ZONER1'}


def addon_method_names(files):
    names = set()
    for text in files.values():
        names.update(re.findall(r'function\s+[\w.]+[.:](\w+)\s*\(', text))
        names.update(re.findall(r'[\w\]]\.([A-Z]\w*)\s*=', text))
    return names


def grep_first(pattern):
    """First `file:line` in the reference UI source matching an extended regex."""
    result = subprocess.run(['grep', '-rnIE', '-m1', '--include=*.lua', '--include=*.xml', pattern, str(SOURCE)],
                            capture_output=True, text=True)
    first = result.stdout.splitlines()[:1]
    if not first:
        return None
    path, line = first[0].split(':')[:2]
    return f'{path.replace(str(ROOT) + "/", "")}:{line}'


def usage_count(name):
    result = subprocess.run(['grep', '-rIlw', '--include=*.lua', name, str(SOURCE)], capture_output=True, text=True)
    return len(result.stdout.splitlines())


def ui_definition(name):
    """Evidence that Blizzard Lua/XML defines `name` (global or Table.member)."""
    base, _, member = name.partition('.')
    if member:
        return grep_first(rf'^\s*function\s+{re.escape(base)}\.{re.escape(member)}\b')
    return (grep_first(rf'^\s*function\s+{re.escape(name)}\b')
            or grep_first(rf'^{re.escape(name)}\s*=')
            or grep_first(rf'\b(name|parentKey)="{re.escape(name)}"')
            or grep_first(rf'\b{re.escape(name)}\s*=\s*"'))


def refine(rows, data, files):
    owned_methods = addon_method_names(files)
    methods = {}
    for owner, members in data['direct_widgets'].items():
        for method in members:
            methods.setdefault(method, []).append(owner)
    cache, refined, owned = {}, [], 0
    for path, line, name, category, note, evidence in rows:
        if category == 'ASSUMED' and name.startswith(':') and name[1:] in owned_methods and name[1:] not in methods:
            owned += 1
            continue
        if category == 'ASSUMED' and name in ADDON_OWNED_GLOBALS:
            owned += 1
            continue
        base, _, member = name.partition('.')
        if category == 'ASSUMED' and base in data['namespaces'] and (not member or member in data['namespaces'][base]):
            category = 'DOCUMENTED'
            note = 'documented namespace' + (' function' if member else '') + '; reached through _G or a local alias'
            evidence = data['sources'].get(name, '') if member else ''
        elif category == 'ASSUMED' and name.startswith(':') and name[1:] in methods:
            types = ', '.join(sorted(methods[name[1:]])[:4])
            category = 'DOCUMENTED'
            note = f'method documented on {types}; receiver type not resolved statically (strict harness checks each receiver at runtime)'
        elif category == 'ASSUMED' and name in ENGINE_PRIMITIVES:
            probe = name[1:] if name.startswith(':') else name
            note = f'{ENGINE_PRIMITIVES[name]}; referenced by {usage_count(probe)} Blizzard Lua files, no definition in the export'
            evidence = 'engine primitive'
        elif category == 'ASSUMED' and not name.startswith(':') and '|' not in name:
            if name not in cache:
                cache[name] = ui_definition(name)
            if cache[name]:
                category, note, evidence = 'DOCUMENTED', 'defined by Blizzard UI Lua/XML', cache[name]
        refined.append((path, line, name, category, note, evidence))
    return refined, owned


# Guard status of GlobalStrings and font globals, read from the add-on source.
GUARD_PATTERNS = (
    (re.compile(r'GlobalOr\('), 'GUARDED: L.GlobalOr returns the English literal when the global is not a string'),
    (re.compile(r'STANDARD_TEXT_FONT\s+or\b'), 'GUARDED: `or` fallback literal (a non-string non-nil value would pass through)'),
)


def guard_status(path, line, files):
    text = files.get(ROOT / path, '').splitlines()
    source = text[line - 1] if 0 < line <= len(text) else ''
    for pattern, status in GUARD_PATTERNS:
        if pattern.search(source):
            return status
    return 'UNGUARDED or not recognised: REVIEW'
