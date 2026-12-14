"""Audit tracked paths, content, generated inputs and the unmodified IPA."""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import re
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
POLICY = 'Docs/Brand/compatibility.json'
BAD = re.compile(r'ari(?:th' + r'en|thv' + r'ale)|wri' + r'then|calc[ -]+84', re.I)


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def audit(path, data, literals=()):
    require(not BAD.search(path), 'Obsolete name in path ' + path)
    if data.startswith(b'bplist00'):
        data = plistlib.dumps(plistlib.loads(data))
    if not data.isascii() and b'\0' in data:
        # Include UTF-16 strings and binary symbol tables.
        data = b'\n'.join([data, data.replace(b'\0', b'')])
    for allowed in sorted(literals, key=len, reverse=True):
        data = data.replace(allowed.encode(), b'#')
    require(not BAD.search(data.decode('latin-1')), 'Unexplained product name in ' + path)


def run(ipa):
    rules = json.loads((ROOT / POLICY).read_text())
    legacy, records = rules['compatibility'], rules['historicalBlobs']
    paths = set(subprocess.check_output(['git','ls-files','-z'], cwd=ROOT).decode().split('\0')) - {''}
    require(set(legacy) | set(records) <= paths, 'Stale compatibility rule')
    for path in sorted(paths):
        raw = (ROOT / path).read_bytes()
        if path in records:
            oid = hashlib.sha1(b'blob %d\0' % len(raw) + raw).hexdigest()
            require(oid == records[path] and not BAD.search(path), 'Historical record changed ' + path)
        elif path != POLICY:
            rule = legacy.get(path, {})
            literals = rule.get('literals', [])
            if rule:
                require(rule.get('reason') and literals and all(s.encode() in raw for s in literals),
                        'Check compatibility constants ' + path)
            audit(path, raw, literals)
    brand = json.loads((ROOT/'Brand.json').read_text())
    require(brand['productName'] == brand['displayName'] == 'Calc84' and
            brand['bundleIdentifier'] == 'studio.n3mo.calc84', 'Incorrect product identity')
    for path, needles in {
        'Package.swift': ['name: "Calc84"', 'targets: ["Calc84"]'],
        'xtool.yml': ['bundleID: studio.n3mo.calc84', 'infoPath: Sources/Calc84/Info.plist'],
        'Scripts/prepare_simulator.py': ['Calc84Simulator', '$(BUILT_PRODUCTS_DIR)/Calc84.app/Calc84',
                                          "'TEST_TARGET_NAME': 'Calc84'", 'Calc84 Samples'],
        'Sources/CalcCore/Calc84BackupArchive.swift': ['ARITHB03'],
        'Sources/CalcCore/BackupFileProbe.swift': ['"calc84backup"', '"c84backup"']
    }.items():
        body = (ROOT/path).read_text()
        require(all(s in body for s in needles), 'Check names and format in ' + path)
    print('Product audit passed for', len(paths), 'paths,', len(legacy), 'compatibility entries,',
          len(records), 'frozen records')
    if ipa:
        prefix = 'Payload/Calc84.app/'
        require(ipa.name == 'Calc84.ipa', 'Unexpected product archive name')
        with zipfile.ZipFile(ipa) as archive:
            names = archive.namelist()
            require(len(set(names)) == len(names) and prefix+'Calc84' in names, 'Unexpected IPA layout')
            for path in names:
                if path in ('Payload/', prefix):
                    continue
                require(path.startswith(prefix) and '..' not in Path(path).parts, 'Extraneous payload')
                literals = set()
                if path == prefix + 'Info.plist':
                    literals.update(legacy['Sources/Calc84/Info.plist']['literals'])
                if path == prefix + 'Calc84':
                    for name, rule in legacy.items():
                        if name.startswith('Sources/'):
                            literals.update(rule['literals'])
                audit(path, archive.read(path), literals)
            print('Product audit passed for', len(names), 'IPA members')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ipa', type=Path)
    run(parser.parse_args().ipa)
