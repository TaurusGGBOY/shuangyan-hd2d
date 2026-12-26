"""Read the two local FFDec exports. All frame and line numbers are 1-based."""
import ast
import json
import re
from pathlib import Path
from collections import defaultdict
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
NETWORK = re.compile(r'\b(?:getURL|loadMovie|loadVariables|fscommand)\s*\(', re.I)
ASSIGN = re.compile(r'(?:var )?([\w.]+) ([-+*/]?=) (.+);$')
CALL = re.compile(r'(.+?)\((.*)\);$')


def natural(path):
    return [int(v) if v.isdigit() else v for v in re.split(r'(\d+)', str(path))]


def literal(value):
    if value.startswith('new String(') and value.endswith(')'):
        value = value[11:-1]
    if re.fullmatch(r'-?\d+(?:\.\d+)?|"(?:[^"\\]|\\.)*"', value):
        return ast.literal_eval(value)
    return {'expr': value}


def compile_as(text):
    """Keep each statement in execution order. Include brace pairs and branch paths.

    Do not fold state-dependent expressions or turn all branches into unconditional
    events. Source paths key the program table. Block references are line numbers.
    """
    ops, stack, cases = [], [], {}
    for n, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line:
            continue
        if NETWORK.search(line):
            yield_network = True
            if not line.startswith(('loadMovie(', 'getURL(')):
                raise ValueError(line)
            line = ';'  # leave the surrounding control flow intact
        else:
            yield_network = False
        if line == '{':
            stack.append(ops[-1])
            continue
        if line == '}':
            head = stack.pop()
            head['end'] = n
            cases.pop(head['line'], None)
            continue
        op = {'line': n}
        if stack:
            op['scope'] = [x['line'] for x in stack]
        if line.startswith('case ') or line == 'default:':
            cases[stack[-1]['line']] = n
            op.update(op='case', value=line[:-1].removeprefix('case '))
        elif line.endswith('{'):
            op.update(op='event', event=line[:-1])
            stack.append(op)
        elif m := ASSIGN.fullmatch(line):
            op.update(op=m[2], name=m[1], value=literal(m[3]))
            if line.startswith('var '):
                op['local'] = True
        elif m := CALL.fullmatch(line):
            op.update(op='call', name=m[1], args=m[2])
        elif line.endswith(';'):
            op.update(op='offline' if yield_network else 'statement', code=line[:-1])
        else:
            op.update(op='block', code=line)
        if cases:
            op['cases'] = list(cases.values())
        ops.append(op)
    assert not stack
    return ops


def frames(tags):
    number = 1
    for tag in tags:
        if tag.get('type') == 'ShowFrameTag':
            number += 1
        else:
            yield number, tag


def labels(tags):
    return {t.get('name'): n for n, t in frames(tags) if t.get('type') == 'FrameLabelTag'}


def write(path, obj, check=False):
    # One record per line keeps the source diff reviewable even for large tables.
    def render(v):
        return json.dumps(v, ensure_ascii=False, separators=(',', ':'), allow_nan=False)
    if isinstance(obj, list):
        body = '[\n' + ',\n'.join(map(render, obj)) + '\n]\n'
    else:
        body = '{\n' + ',\n'.join(render(str(k))+':'+render(v) for k, v in obj.items()) + '\n}\n'
    if check:
        if not path.is_file():
            raise FileNotFoundError(path)
        actual = path.read_bytes()
        expected = body.encode()
        if actual != expected:
            pos = next((i for i, (a, b) in enumerate(zip(actual, expected)) if a != b),
                       min(len(actual), len(expected)))
            line = expected.count(b'\n', 0, pos) + 1
            raise ValueError(f'{path}:{line}: differs from source')
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(body, encoding='utf-8')


class Source:
    def __init__(self, part, check=False):
        self.part = part
        self.check = check
        self.folder = ROOT / 'source/decompiled' / part
        self.manifest = json.loads((ROOT / f'source/manifests/{part}_inventory.json').read_text())
        self.out = ROOT / 'game/data' / part
        self.scripts, self.ops = {}, {}
        self.by_frame = defaultdict(list)
        base = self.folder / 'scripts/scripts'
        for f in sorted(base.rglob('*.as'), key=natural):
            key = f.relative_to(base).as_posix()
            self.scripts[key] = f.read_text(encoding='utf-8')
            self.ops[key] = compile_as(self.scripts[key])
            if m := re.match(r'(?:DefineSprite_(\d+)/)?frame_(\d+)/', key):
                self.by_frame[int(m[1] or 0), int(m[2])].append(key)
        assert len(self.ops) == self.manifest['scripts']['as_file_count']
        self.tags = ET.parse(self.folder / 'swf_structure.xml').getroot().find('tags')
        self.sprites = {int(t.get('spriteId')): t for t in self.tags if t.get('type') == 'DefineSpriteTag'}
        self.shapes = {int(t.get('shapeId')): t for t in self.tags if t.get('type','').startswith('DefineShape')}
        self.names = defaultdict(list)
        for t in self.tags.iter('item'):
            if t.get('name') and t.get('characterId'):
                self.names[t.get('name')].append(int(t.get('characterId')))
        assert len(self.sprites) == self.manifest['swf']['tag_counts']['DefineSprite']
        self.root_labels = labels(self.tags)

    def emit(self, name, data):
        write(self.out / (name+'.json'), data, self.check)

    def sprite(self, name):
        ids = set(self.names[name])
        assert len(ids) == 1, (name, ids)
        return ids.pop()

    def timeline(self, sprite):
        return self.sprites[sprite].find('subTags') if sprite else self.tags

    def matching(self, regex):
        pat = re.compile(regex)
        return [k for k, v in self.scripts.items() if pat.search(v)]

    def writes(self, names):
        pattern = re.compile(names)
        for path, ops in self.ops.items():
            for op in ops:
                name = op.get('name','').removeprefix('_root.')
                if op['op'].endswith('=') and pattern.fullmatch(name):
                    yield {'source': path, **op, 'name': name}

    def only(self, pattern):
        key, = self.matching(pattern)
        return self.scripts[key]
