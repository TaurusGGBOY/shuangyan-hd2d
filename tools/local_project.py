#!/usr/bin/env python3
"""Check a public checkout, or assemble a separate local Godot project offline."""
from argparse import ArgumentParser
from collections import Counter
from pathlib import Path
import json
import shutil
import sys

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'game'
RUNTIME = ROOT / 'runtime'
MODEL = 'sy_environment.glb'
LOCAL_SCRIPTS = 'sy_cutscene_cues.gd'.split()
SUFFIXES = {'.png', '.ogg', '.wav', '.svg', '.json', '.otf', '.glb', '.bin', '.txt'}
PUBLIC = ('fonts/WenKai.ttf', 'fonts/OFL.txt', 'fonts/Godot.txt', 'models/' + MODEL)


def usable(path):
    if not path.is_file() or path.stat().st_size == 0:
        return False
    with path.open('rb') as f:
        return not f.read(64).startswith(b'version https://git-lfs.github.com/spec/')


def check_public():
    for rel in PUBLIC + ('gallery.gd', 'gallery.tscn', 'project.godot'):
        if not usable(GAME / rel):
            sys.exit(f'Missing {rel}. Check your checkout and run git lfs pull.')
    with (GAME / 'models' / MODEL).open('rb') as f:
        if f.read(4) != b'glTF':
            sys.exit('Invalid GLB')
    with (GAME / 'fonts/WenKai.ttf').open('rb') as f:
        if f.read(4) != b'\x00\x01\x00\x00':
            sys.exit('Invalid TTF')
    print('Public gallery: OK')


def local_files(src):
    items = {}
    required = set()
    groups = set()
    for row in (ROOT / 'tools/requirements.tsv').read_text(encoding='utf8').splitlines():
        if row.startswith('#') or not row:
            continue
        parts = row.split('\t')
        if len(parts) == 1:
            required.add(row)
        else:
            groups.add((parts[0], parts[1]))
    for folder in ('assets', 'data', 'models'):
        for f in sorted((src / folder).rglob('*')):
            rel = f.relative_to(src)
            if any(k.startswith('.') for k in rel.parts) or f.suffix not in SUFFIXES:
                continue
            if folder == 'models' and (f.suffix != '.glb' or f.name == MODEL):
                continue
            if folder == 'data' and (rel.parts[1] == 'studies' or f.name == 'neutral.json'):
                continue
            if rel.as_posix() not in required and (rel.parent.as_posix(), f.suffix) not in groups:
                continue
            if f.is_file() and f.resolve() == f and usable(f):
                items[rel.as_posix()] = f
    for name in LOCAL_SCRIPTS:
        f = src / 'view' / name
        if f.resolve() == f and usable(f):
            items['view/' + name] = f
    return items


def check_inputs(src):
    if not src.is_dir():
        sys.exit('Expected the game directory of a compatible, trusted local resource pack.')
    items = local_files(src)
    counts = Counter((f.parent.relative_to(src).as_posix(), f.suffix) for f in items.values())
    errors = []
    for line in (ROOT / 'tools/requirements.tsv').read_text(encoding='utf8').splitlines():
        if not line or line.startswith('#'):
            continue
        if '\t' in line:
            folder, ext, number = line.split('\t')
            found = counts[folder, ext]
            if found < int(number):
                errors.append(f'{folder}/*{ext}   {found}/{number}')
        elif line not in items:
            errors.append(line)
        elif line.endswith('.json'):
            try:
                obj = json.loads(items[line].read_text(encoding='utf-8-sig'))
                if not isinstance(obj, (list, dict)):
                    errors.append(f'Invalid root: {line}')
            except (ValueError, UnicodeError):
                errors.append(f'Invalid JSON: {line}')
    if errors:
        for msg in errors:
            print('Missing or invalid:', msg)
        sys.exit(2)
    print('Local pack: required names, JSON syntax and group counts OK. Compatibility untested.')
    return items


def assemble(src, dst, items):
    if dst.exists() or dst.is_symlink() or any(x in dst.parents for x in (ROOT, src)):
        sys.exit('Use a NEW output directory outside the repository and the input pack.')
    if any((p / '.git').exists() for p in dst.parents):
        sys.exit('Choose a directory outside Git working trees.')
    # Do not propagate editor metadata, imported caches, logs, or save folders.
    files = {name: GAME / name for name in PUBLIC}
    for base in (GAME, RUNTIME):
        for folder in ('src', 'view', 'scenes', 'web', 'tests'):
            for f in (base / folder).rglob('*'):
                if f.suffix in ('.gd', '.gdshader', '.tscn', '.js') and f.is_file() and f.resolve() == f:
                    files[f.relative_to(base).as_posix()] = f
    files['project.godot'] = RUNTIME / 'project.godot.in'
    files['export_presets.cfg'] = RUNTIME / 'export_presets.cfg'
    if items.keys() & files.keys():
        sys.exit('Unexpected conflict with public files')
    dst.mkdir(parents=True, exist_ok=False)
    for name, source in (files | items).items():
        target = dst / name
        target.parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(source, target)
    print('Local project assembled. Keep this directory private.')


if __name__ == '__main__':
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--pack', type=Path, help='trusted local game directory')
    parser.add_argument('--out', type=Path, help='new directory outside version control')
    args = parser.parse_args()
    check_public()
    if args.pack:
        pack = args.pack.resolve()
        resources = check_inputs(pack)
        if args.out:
            assemble(pack, args.out.resolve(), resources)
    elif args.out:
        parser.error('--out requires --pack')
    else:
        print('Local story resources are separate. Pass --pack to check them.')
