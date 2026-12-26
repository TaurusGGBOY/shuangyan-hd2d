"""Compile the exported Flash 6 programs to an allowlisted expression tree.

No input script is passed to eval or to Godot Expression. All source paths remain
stable keys. The runtime uses explicit switch fallthrough and frame events.
"""
import ast
import json
import re
from sy_source import ROOT, write


def encode(tree):
    if isinstance(tree, ast.Constant):
        return tree.value
    if isinstance(tree,(ast.Name,ast.Attribute)):
        return ['read',ast.unparse(tree)]
    if isinstance(tree,ast.BinOp):
        return [type(tree.op).__name__,encode(tree.left),encode(tree.right)]
    if isinstance(tree,ast.BoolOp):
        return [type(tree.op).__name__,*[encode(x) for x in tree.values]]
    if isinstance(tree,ast.UnaryOp):
        return [type(tree.op).__name__,encode(tree.operand)]
    if isinstance(tree,ast.Compare):
        assert len(tree.ops)==1
        return [type(tree.ops[0]).__name__,encode(tree.left),encode(tree.comparators[0])]
    if isinstance(tree,ast.Call):
        return ['fn',ast.unparse(tree.func),*[encode(x) for x in tree.args]]
    raise ValueError(ast.dump(tree))


def parse(s):
    s = re.sub(r'!(?!=)', ' not ',s.replace('===','==').replace(' add ',' @ ').replace('new Object()', 'Object()'))
    return ast.parse(s.strip(),mode='eval').body


def expr(s):
    return encode(parse(s))


def compile_body(ops):
    out=[]
    i=0
    while i<len(ops):
        cmd=ops[i]
        op=cmd['op']
        i+=1
        if op=='event':
            continue
        if op=='block':
            j=i
            while i<len(ops) and ops[i]['line']<cmd['end']:
                i+=1
            code = cmd['code']
            args = code[code.find('(')+1:-1]
            if code.startswith('switch('):
                branches=[]
                indices=[k for k in range(j,i) if ops[k]['op']=='case' and ops[k]['scope'][-1]==cmd['line']]
                for start,end in zip(indices,indices[1:]+[i]):
                    label=ops[start]['value']
                    branches.append([None if label=='default' else expr(label),compile_body(ops[start+1:end])])
                out.append(['switch',expr(args),branches])
            elif code.startswith('function '):
                out.append(['define',code.split('(')[0].split()[1],args.split(', '),compile_body(ops[j:i])])
            elif code.startswith('while('):
                # Only the four bounded particle loops occur in this source.
                if not re.fullmatch(r'i < (30|50|100)', args) or ops[i-1].get('code')!='i++':
                    raise ValueError(code)
                out.append(['loop',expr(args),compile_body(ops[j:i])])
            elif code.startswith(('if(','else')):
                if code.startswith('if('):
                    out.append(['if'])
                assert out[-1][0]=='if'
                out[-1].append([True if code=='else' else expr(args),compile_body(ops[j:i])])
            else:
                raise ValueError(code)
        elif op=='call':
            func=cmd['name']
            args=[encode(x) for x in parse('call('+cmd['args']+')').args]
            if func=='setProperty':
                if isinstance(args[0],list) and args[0][0]=='read':
                    args[0]=args[0][1]
                args[1]=args[1][1].lower()
            dynamic=re.fullmatch(r'this\["([a-z]+)" \+ i\]\.(gotoAndPlay|removeMovieClip)',func)
            if dynamic:
                out.append(['indexed',dynamic[1],dynamic[2],args])
            else:
                out.append(['call',func,args])
        elif op.endswith('='):
            value=cmd['value']
            out.append([op,cmd['name'],expr(value['expr']) if isinstance(value,dict) else value])
        elif op=='statement' and cmd['code']=='i++':
            out.append(['+=','i',1])
        elif op=='statement' and cmd['code']=='break':
            out.append(['break'])
        elif op!='offline' and not (op=='statement' and cmd['code'] in ['1','stop','文本框开始显示对话文字']):
            raise ValueError(cmd)
    return out


def compile_part(part, check=False):
    path=ROOT/'game/data'/part
    programs=json.loads((path/'programs.json').read_text())
    result={}
    for key,ops in programs.items():
        try:
            result[key]=compile_body(ops)
        except Exception as error:
            raise ValueError(key) from error
    write(path/'actions.json',result,check)
    print('SY_COMPILE_OK',part,len(result))


if __name__=='__main__':
    for episode in ('part1','part2'):
        compile_part(episode)
