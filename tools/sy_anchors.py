"""Sample blocked regions for optional decorations. Never feed this grid to movement."""
from collections import defaultdict
import json
import math
import sys
from sy_source import ROOT, write

DATA=ROOT/'game/data'
UNIT=11.6/350
SIN=13.5/math.hypot(13.5,22.4)


def transform(a,b):
    x,y,z,w,u,v=a
    p,q,r,s,h,k=b
    return x*p+z*q,y*p+w*q,x*r+z*s,y*r+w*s,x*h+z*k+u,y*h+w*k+v


def point(m,p):
    a,b,c,d,x,y=m
    return a*p[0]+c*p[1]+x,b*p[0]+d*p[1]+y


def polygons(c,obj,base=(1,0,0,1,0,0)):
    matrix=transform(base,obj.get('matrix',(1,0,0,1,0,0)))
    symbol=str(obj['id'])
    for item in c['symbols'].get(symbol,{}).get('1',[]):
        yield from polygons(c,item,matrix)
    for path in c['paths'].get(symbol,[]):
        pts=path['points']
        a=pts[0]
        vertices=[point(matrix,a)]
        for segment in pts[1:]:
            b=segment[-2:]
            if len(segment)==4:
                for j in range(1,9):
                    t=j/9
                    vertices.append(point(matrix,[(1-t)**2*a[i]+2*(1-t)*t*segment[i]+t*t*b[i] for i in (0,1)]))
            vertices.append(point(matrix,b))
            a=b
        yield symbol, path['fill'], vertices


def blocked(contours,y):
    cuts=defaultdict(list)
    for symbol, fills, vertices in contours:
        for (ax,ay),(bx,by) in zip(vertices,vertices[1:]):
            if (ay>y)!=(by>y):
                x=ax+(y-ay)*(bx-ax)/(by-ay)
                for fill in fills:
                    if fill:
                        cuts[symbol,fill].append(x)
    for row in cuts.values():
        row.sort()
        yield from zip(row[::2],row[1::2])


def inverse(m):
    a,b,c,d,u,v=m
    det=a*d-b*c
    assert det
    return d/det,-b/det,-c/det,a/det,(c*v-d*u)/det,(b*u-a*v)/det


def anchors(c,objects,field,root):
    walls=[]
    excludes=[]
    for obj in objects:
        if obj.get('name')=='don':
            walls.extend(polygons(c,obj))
        elif obj.get('events') or obj.get('name','').startswith(('wp','bound','rw_layer')):
            pts=[p for _,_,poly in polygons(c,obj) for p in poly]
            if pts:
                x,y=zip(*pts)
                excludes.append((min(x)-40,min(y)-32,max(x)+40,max(y)+56))
    points=[p for _,_,poly in walls for p in poly]
    if not points:
        return []
    xs,ys=zip(*points)
    if field:
        x0,y0,x1,y1=math.floor(min(xs)),math.floor(min(ys)),math.ceil(max(xs)),math.ceil(max(ys))
    else:
        # Store anchors in local coordinates, including the negative half
        # of bj_d. The overlay in episode one has a different root origin.
        assert root[:4]==[1,0,0,1]
        x0,y0=map(math.floor,point(inverse(root),(0,0)))
        x1,y1=x0+500,y0+350
    samples=set()
    for y in range(y0+4,y1,8):
        for left,right in blocked(walls,y):
            for x in range(x0+4,x1,8):
                if left<x<right:
                    samples.add((x,y))
    chosen=[]
    for rad in (32,16,8):
        for x,y in sorted(samples,key=lambda xy:((xy[0]*311+xy[1]*449)%751,xy)):
            if not x0+24<x<x1-24 or not y0+36<y<y1-18:
                continue
            if any(l-rad<=x<=r+rad and a-rad//2<=y<=b+rad//2 for l,a,r,b in excludes):
                continue
            if any(math.hypot(x-u,y-v)<130 for u,v,_ in chosen):
                continue
            if not all((x+i,y+j) in samples for i in (-rad,0,rad) for j in (-rad//2,0,rad//2) if j%8==0):
                continue
            if rad==8 and not all((x,y+i) in samples for i in (-8,8)):
                continue
            # Prefer the edge facing a walkable patch, rather than deep backdrop.
            if all((x,y+d) in samples for d in (24,40,56,72)):
                continue
            chosen.append([x,y,rad])
            if len(chosen)>=(15 if field else 4):
                return chosen
    return chosen


def verify_projection(spot,root,field):
    x,y=spot[:2]
    sx,sy=point(root,(x,y))
    if not field:
        assert 23<sx<477 and 35<sy<333
    for dx,dy in ([(0,0),(-95,-81)] if field else [(0,0)]):
        wx,wz=(sx+dx-250)*UNIT,(sy+dy-175)*UNIT/SIN
        local=point(inverse(root),(wx/UNIT+250-dx,wz*SIN/UNIT+175-dy))
        assert math.dist(local,(x,y))<1e-7


def build():
    rows={}
    for part in ('part1','part2'):
        def read(name):
            return json.loads((DATA/part/f'{name}.json').read_text())
        c=read('collision')
        origins={o['name']:o['matrix'] for _,pl in read('timelines')['0']['changes'].values()
                 for o in pl if o.get('name') in ('bj_d','bj_u','zd_map')}
        lower=origins['bj_d']
        overlay=transform(inverse(lower),origins['bj_u'])
        for m in read('maps'):
            key=f"{part}/map/{m['id']}"
            aligned=[dict(o,matrix=transform(overlay,o['matrix'])) for o in m['upper']]
            rows[key]=anchors(c,m['lower']+aligned,False,lower) if m['inbound'] else []
            for spot in rows[key]:verify_projection(spot,lower,False)
        for m in read('fields')['frames']:
            key=f"{part}/field/{m['id']}"
            rows[key]=anchors(c,m['objects'],True,origins['zd_map'])
            for spot in rows[key]:verify_projection(spot,origins['zd_map'],True)
    return rows


if __name__=='__main__':
    table=build()
    write(DATA/'decor.json',table,'--check' in sys.argv)
    print('SY_DECOR',sum(map(len,table.values())),'anchors',sum(bool(v) for v in table.values()),'scenes')
