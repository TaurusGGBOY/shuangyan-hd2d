"""Compile local-space SY scenery from the supplied display lists. Python 3, Pillow, NumPy.

Coordinates are in bj_d / zd_map pixels, including negative field coordinates.
No raster leaves this compiler. Only material runs, terrain levels, collision
samples, safe instance footprints and portal clearances reach the renderer.
"""
import io
import json
import math
import random
import struct
from collections import defaultdict, Counter
from pathlib import Path

import numpy as np
from PIL import Image

from sy_anchors import inverse, transform, point

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT/'game/data'
STEP = 5
UNIT = 11.6/350
SIN = 13.5/math.hypot(13.5,22.4)
IDENTITY = (1,0,0,1,0,0)
# environment.json is the byte-checked legacy inventory. Resolve missing
# records here, as well as the hillside home and the forge's evening light.
OVERRIDES = {'part2/map/3':'grove','part2/map/4':'mist','part2/map/40':'grotto',
             'part1/map/15':'courtyard','part1/map/18':'courtyard'}
# The lower episode reuses display lists with old event clips outside
# reachable corridors. Depth is local to the specified SWF timeline frame.
# Walls isolate 17/199, 26/199, 27/201+203, 29/199, 32/201, 37/201 and
# 43/199. 44..57 retain early-game branches (scen 7 or <=12) behind
# walls, long after those flags. Field 6/15 lies beyond its entire map.
# Keep source objects intact and share these exclusions with the beacons.
EXCLUDED_EXITS = {
    'part2/map/17':[199], 'part2/map/26':[199], 'part2/map/27':[201,203],
    'part2/map/29':[199], 'part2/map/32':[201], 'part2/map/37':[201],
    'part2/map/43':[199], 'part2/map/44':[201,203], 'part2/map/45':[201,203],
    **{f'part2/map/{n}':[201,205] for n in range(46,50)},
    'part2/map/50':[201], 'part2/map/51':[203], 'part2/map/56':[199],
    'part2/map/57':[201], 'part2/field/6':[15],
}
SETS = {
    'grove': ('Bamboo Juniper BlossomTree Tallow Bamboo', 'Gneiss BushCluster BushCluster Waystone'),
    'mist': ('CliffWall Juniper Bamboo CliffWall', 'Gneiss StoneBalustrade BushCluster PathLight'),
    'courtyard': ('CourtyardHall VillageHouse ShopFront MountainGate TimberCorridor',
                  'CourtyardWall WallCorner RedLanternPost Tallow Waystone BlossomTree WallCorner'),
    'bank': ('WatersidePavilion Willow VillageHouse', 'LotusCluster WoodenBoat'),
    'chamber': ('PaperScreen Bookshelf Cabinet CanopyBed ShrineAltar HerbCabinet',
                'ScholarDesk TeaSet WineJars RedLanternPost PathLight'),
    'grotto': ('CliffWall Gneiss', 'Waystone Gneiss FrostCluster FireBrazier'),
    'forge': ('Forge AnvilSwordRack AlchemyFurnace', 'FireBrazier WineJars Cabinet'),
    'frost': ('SnowPine SnowShelf', 'FrostCluster SnowShelf PathLight'),
    'ember': ('Cinnabar CliffWall', 'FireBrazier Cinnabar Gneiss Waystone')
}
# Stone, loam, turf, plank, snow, rock, cinder, water, jade, stairs, foundations.
SURFACES = dict(s='stone',d='grass',g='grass',w='wood',n='snow',r='cave',
                e='cave',b='cave',j='stone',t='stone',f='stone')


def read(path):
    return json.loads(path.read_text())


def mesh_bounds():
    with (ROOT/'game/models/sy_environment.glb').open('rb') as f:
        f.seek(12)
        size, = struct.unpack('<I',f.read(4))
        f.read(4)
        glb = json.loads(f.read(size))
    result = {}
    for mesh in glb['meshes']:
        a = glb['accessors'][mesh['primitives'][0]['attributes']['POSITION']]
        result[mesh['name']] = [max(abs(a['min'][i]),abs(a['max'][i])) for i in (0,2,1)]
    return result


class Layers:
    def __init__(self, part):
        folder = DATA/part
        self.library = read(folder/'library.json')
        self.timelines = read(folder/'timelines.json')
        self.collision = read(folder/'collision.json')
        self.art = (folder/'shapes.bin').read_bytes()
        self.portals = read(folder/'portals.json')
        self.bases = {o['name']:o['matrix'] for _,pl in self.timelines['0']['changes'].values()
                      for o in pl if o.get('name') in ('bj_d','bj_u','zd_map')}

    def shapes(self, obj, base=IDENTITY):
        m = transform(base,obj.get('matrix',IDENTITY))
        tag = str(obj['id'])
        if tag in self.library:
            yield tag, m
        elif tag in self.timelines:
            for sub in self.timelines[tag]['changes'].get('1',[[],[]])[1]:
                if not sub.get('mask_to'):
                    yield from self.shapes(sub,m)

    def paint(self, lower, origin, size):
        # Compose once at Flash pixel resolution, then box-filter down to
        # samples. Transparent/white line art has no authority over traversal.
        canvas = Image.new('RGBA',size)
        for obj in lower:
            if obj.get('name') or obj.get('events') or obj.get('mask_to'):
                continue
            for tag, matrix in self.shapes(obj):
                sym = self.library[tag]
                if sym['type'] not in ('shape','morph'):
                    continue
                x,y,r,b = sym['rect']
                if r<=x or b<=y:
                    continue
                start,n = sym['images'][0] if sym['type']=='morph' else (sym['start'],sym['size'])
                with Image.open(io.BytesIO(self.art[start:start+n])) as png:
                    # Pillow expects the inverse affine transformed into image pixels.
                    a,bx,c,d,u,v = inverse(matrix)
                    sx,sy = png.width/(r-x),png.height/(b-y)
                    ox,oy = origin
                    ext = [point(matrix,p) for p in ((x,y),(r,y),(x,b),(r,b))]
                    left,top = max(0,math.floor(min(p[0] for p in ext)-ox)),max(0,math.floor(min(p[1] for p in ext)-oy))
                    right,end = min(size[0],math.ceil(max(p[0] for p in ext)-ox)),min(size[1],math.ceil(max(p[1] for p in ext)-oy))
                    if left>=right or top>=end:
                        continue
                    u+=a*(ox+left)+c*(oy+top)-x
                    v+=bx*(ox+left)+d*(oy+top)-y
                    tile = png.convert('RGBA').transform((right-left,end-top),Image.Transform.AFFINE,
                        (a*sx,c*sx,u*sx,bx*sy,d*sy,v*sy))
                    canvas.alpha_composite(tile,(left,top))
        return np.asarray(canvas.resize((size[0]//STEP,size[1]//STEP),Image.Resampling.BOX),dtype=int)

    def walls(self, objects):
        for obj in objects:
            if obj.get('name')!='don':
                continue
            for tag,matrix in self.shapes(obj):
                paths = self.collision['paths'].get(tag)
                if paths is None:
                    x,y,u,v = self.library[tag]['rect']
                    paths = [dict(fill=[1],points=[[x,y],[x,v],[u,v],[u,y],[x,y]])]
                yield [(path['fill'],[tuple(coord for i in range(0,len(seg),2)
                        for coord in point(matrix,seg[i:i+2])) for seg in path['points']]) for path in paths]

    def reserves(self, objects, field, number, base):
        # Both the source touch region AND the destination spawn are reserved.
        for o in objects:
            if o.get('events') or o.get('name','').startswith(('wp','rw_layer','bound')):
                pts = [point(m,(x,y)) for tag,m in self.shapes(o) if 'rect' in self.library[tag]
                       for l,t,r,b in [self.library[tag]['rect']] for x in (l,r) for y in (t,b)]
                if not pts:
                    pts = [o['matrix'][4:]]
                x,y = zip(*pts)
                yield min(x)-13,min(y)-7,max(x)+13,max(y)+18
        for p in self.portals:
            if p['name']!=('bmap_n' if field else 'map_n') or p['value']!=number:
                continue
            f = p['fields']
            key = 'rw_' if field else 'map_'
            if all(isinstance(f.get(key+i),(float,int)) for i in 'xy'):
                matrix = base[:4]+[f.get('bmap_x',0),f.get('bmap_y',0)] if field else base
                x,y = point(inverse(matrix),(f[key+'x'],f[key+'y']))
                yield x-22,y-14,x+22,y+14


def crossings(a, segment, y):
    """Same endpoint convention and quadratic intersections as Stage.filled."""
    x0,y0 = a
    x1,y1 = segment[-2:]
    if len(segment)==2:
        if (y0>y)!=(y1>y):
            yield x0+(x1-x0)*(y-y0)/(y1-y0)
        return
    cx,cy = segment[:2]
    aa,bb,cc = y0-2*cy+y1,2*(cy-y0),y0-y
    disc = bb*bb-4*aa*cc
    if abs(aa)<1e-8:
        roots = [-cc/bb] if abs(bb)>1e-8 else []
    elif disc>0:
        roots = [(-bb+sign*math.sqrt(disc))/(2*aa) for sign in (-1,1)]
    else:
        roots = []
    for t in roots:
        if 0<=t<=1 and not (t==0 and bb<0 or t==1 and bb+2*aa>0):
            yield (1-t)**2*x0+2*t*(1-t)*cx+t*t*x1


def raster(walls, origin, size):
    ox,oy = origin
    w,h = size
    hit = np.zeros((h,w),bool)
    for shape in walls:
        rows = defaultdict(list)
        for fills,points in shape:
            for a,b in zip(points,points[1:]):
                ys = (a[-1],*b[1::2])
                for j in range(max(0,math.floor(min(ys)-oy)),min(h,math.ceil(max(ys)-oy))):
                    for x in crossings(a[-2:],b,oy+j+.5):
                        for fill in fills:
                            if fill:
                                rows[j,fill].append(max(0,math.ceil(x-ox-.5)))
        for (j,_),cuts in rows.items():
            cuts.sort()
            for start,end in zip(cuts[::2],cuts[1::2]):
                hit[j,start:end] = True
    return hit


def grow(mask, count):
    for _ in range(count):
        a = np.pad(mask,1,mode='edge')
        mask = a[1:-1,1:-1]|a[1:-1,2:]|a[1:-1,:-2]|a[2:,1:-1]|a[:-2,1:-1]
    return mask


def connected_ground(blocked, portals, key, origin, base):
    """Flood each landing, not the largest empty region: e.g. part1/3 has
    just 102 playable cells and 6164 empty cells OUTSIDE the cliff walls.
    Keep independent floors (part2/46) when both have legitimate entrances.
    This mask affects scenery only, never SWF hit tests or gate conditions.
    """
    part,kind,number = key.split('/')
    field = kind=='field'
    ox,oy = origin
    h,w = blocked.shape
    seeds = []
    for p in portals:
        if p['name']!=('bmap_n' if field else 'map_n') or p['value']!=int(number):
            continue
        # Copied event clips beyond the walls of 17/37 and outside the
        # available story phases of 44..51 do not lead to valid landings.
        if p['sprite']==757 and p['depth'] in EXCLUDED_EXITS.get(f"{part}/map/{p['frame']}",()):
            continue
        f = p['fields']
        prefix = 'rw_' if field else 'map_'
        x,y = f.get(prefix+'x'),f.get(prefix+'y')
        if key=='part2/map/65' and isinstance(y,dict):
            # 64/201 preserves the player's y anywhere along the open doorway.
            y = 204
        if not (isinstance(x,(int,float)) and isinstance(y,(int,float))):
            continue
        matrix = base[:4]+[f.get('bmap_x',0),f.get('bmap_y',0)] if field else base
        x,y = point(inverse(matrix),(x,y))
        seeds.append((max(0,min(w-1,int((x-ox)//STEP))),max(0,min(h-1,int((y-oy)//STEP)))))
    if not seeds:  # Unlinked source frames 3, 4 and 40 have no authored entry.
        return ~blocked
    reachable = np.zeros_like(blocked)
    for x,y in seeds:
        if not blocked[y,x]:
            reachable[y,x] = True
    if not reachable.any():
        raise ValueError(f'{key}: no free landing {seeds}')
    # Two vectorized sweeps per iteration; propagation cannot cross a wall.
    while True:
        previous = reachable.copy()
        reachable[:,1:] |= previous[:,:-1]
        reachable[:,:-1] |= previous[:,1:]
        reachable[1:,:] |= previous[:-1,:]
        reachable[:-1,:] |= previous[1:,:]
        reachable &= ~blocked
        if np.array_equal(reachable,previous):
            return reachable


def classify(art, solid, blocked, style, number):
    r,g,b,a = art.transpose(2,0,1)
    ink = (a>54)&(np.minimum.reduce([r,g,b])<227)
    vegetation = ink & (g>r+8) & (g>b-4)
    warm = ink & (r>b+18)
    blue = ink & (b>r+11) & (g>r)
    verge = grow(blocked, 1)
    edge = blocked & grow(~blocked, 1)
    if style in ('chamber','forge'):
        material = np.full(solid.shape,'w' if style=='chamber' else 'r')
        material[blocked]='f'
        material[~blocked & ~warm & (g>b+8) & ink]='j'
        if style=='forge':
            material[~blocked & warm]='w'
    elif style=='bank':
        material = np.where(warm & ~blocked,'w','s')
        material[solid]='b'
        material[blocked & blue]='b'
        material[blocked & ~blue]=np.where(vegetation[blocked & ~blue],'g',
                                           np.where(warm[blocked & ~blue],'f','r'))
        material[solid & ~blue & vegetation]='g'
    elif style in ('grotto','ember','frost'):
        material = np.full(solid.shape,dict(grotto='r',ember='e',frost='n')[style])
        if style=='grotto':
            material[blue & blocked]='b'
        elif style=='ember':
            # Keep glowing ember rock on walkable paths; blocked walls use dark
            # stone foundation (alt PBR = forge) with no lava cracks.
            material[blocked]='f'
            material[blue & blocked]='b'
        elif style=='frost':
            material[blue & ~blocked & ~verge]='j'
            material[blocked & ~blue]='r'
            material[blue & blocked]='b'
    elif style=='courtyard':
        material = np.where(vegetation & ~blocked,'g','s')
        material[~blocked & ink & (r>203) & (g>195) & ~warm]='j'
        material[blocked & ~blue]=np.where(vegetation[blocked & ~blue],'g',
                                           np.where(warm[blocked & ~blue],'f','r'))
        material[blue & blocked]='b'
        material[blocked & edge & warm]='t'
    else:
        # Tight 1-cell verge keeps walkable dirt/stone corridors wide and legible;
        # grass/cliff boundaries align closely with real don walls.
        material = np.where(verge | vegetation,'g','d')
        material[warm & ~blocked]='d'
        material[blue & blocked]='b'
        material[blocked & ~vegetation & ~blue]='r' if style=='mist' else 'g'
        if style=='mist':
            material[(~blocked & ink & ~warm & ~vegetation) | (~verge & ~blocked & (number%3==0))]='s'
            material[blocked & edge & warm]='t'
    # Suppress isolated specks of water and stone without changing don.
    for code in ('b','j','t'):
        mask = material==code
        adjacent = np.pad(mask.astype(int),1)
        support = sum(adjacent[j:j+mask.shape[0],i:i+mask.shape[1]]
                      for j in range(3) for i in range(3))
        tiny = mask & (support<5)
        if code=='b':
            fallback = 'g' if style in ('grove','mist') else ('f' if style in ('chamber','forge','ember') else 'r')
            material[tiny & blocked] = fallback
            material[tiny & ~blocked] = 'g' if style in ('grove','mist') else 's'
        else:
            fallback_blk = 'g' if style in ('grove','mist') else ('f' if style in ('chamber','forge','ember') else 'r')
            fallback_walk = 'g' if style in ('grove','mist') else ('r' if style in ('frost','grotto') else 's')
            material[tiny & blocked] = fallback_blk
            material[tiny & ~blocked] = fallback_walk
    # Raise every non-water blocked cell (>=1) so even 1-2 cell walls step up
    # right on the collision boundary instead of staying flat walkable-looking ground.
    # Walkable cells stay strictly at y=0 (actor feet never float or clip).
    solid_like = blocked & (material!='b')
    edge_like = solid_like & grow(~solid_like, 1)
    ring1 = solid_like & ~edge_like
    ring2 = solid_like & ~grow(~solid_like, 4)
    ring3 = solid_like & ~grow(~solid_like, 7)
    ring4 = solid_like & ~grow(~solid_like, 10)
    levels = solid_like.astype(int) + ring1.astype(int) + ring2.astype(int) + ring3.astype(int) + 2 * ring4.astype(int)
    if style in ('grove', 'mist', 'frost', 'grotto', 'ember'):
        yy, xx = np.indices(solid.shape)
        # Gentle deterministic terrace undulation strictly on deep outer cliffs (ring2+).
        undulate = np.round(0.95 * np.sin(xx * 0.24 + number * 0.7) * np.cos(yy * 0.28 + number * 0.5)).astype(int)
        levels = np.where(ring2, np.clip(levels + undulate + 1, 2, 9), levels)
    levels = np.clip(levels, 0, 9)
    levels[material=='b'] = 0
    levels[solid_like & (material=='t')]=1
    return material,levels


def furnish(style, number, hit, reserve, origin, sizes, field, material, levels):
    w,h = hit.shape[1],hit.shape[0]
    ox,oy = origin
    allowed = hit.copy()
    for l,t,r,b in reserve:
        allowed[max(0,int(t-oy)):max(0,math.ceil(b-oy)),max(0,int(l-ox)):max(0,math.ceil(r-ox))]=False
    rng = random.Random(number+1317*field)
    major,detail = [s.split() for s in SETS[style]]
    positions = []
    # Integral image queries cover the entire rotated mesh AABB, not just
    # a centre point. Expand by two source pixels to protect narrow ledges.
    forbidden = np.pad((~allowed).cumsum(0,dtype=np.int32).cumsum(1,dtype=np.int32),((1,0),(1,0)))
    used = np.zeros_like(allowed)
    ys,xs = np.where(allowed[2::STEP,2::STEP])
    sites = list(zip((xs*STEP+2).tolist(),(ys*STEP+2).tolist()))
    # Reserve a focal point before distributing the secondary details.
    # Positions are composition preferences. Every placement must still fit
    # in real don geometry. Compress the rear of a roof on a shallow shelf.
    def landmark(name, u, v, scales, depth=1., height=1., radius=80):
        sx,sz,_ = sizes[name]
        x0,y0 = u*w,v*h
        nearby = [(x,y) for x,y in sites if abs(x-x0)<radius and abs(y-y0)<radius*.68]
        nearby.sort(key=lambda q:(q[0]-x0)**2+2*(q[1]-y0)**2)
        for scale in scales:
            dx = math.ceil(sx*scale/UNIT)+2
            dy = math.ceil(sz*scale*depth*SIN/UNIT)+2
            for x,y in nearby:
                l,r,t,b=x-dx,x+dx+1,y-dy,y+dy+1
                if l<0 or t<0 or r>w or b>h:
                    continue
                if forbidden[b,r]+forbidden[t,l]!=forbidden[b,l]+forbidden[t,r] or used[t:b,l:r].any():
                    continue
                j,i=y//STEP,x//STEP
                level=int(levels[j,i])
                if material[j,i]=='b':
                    if style!='bank':
                        continue
                    level=-1
                patch=levels[t//STEP:(b-1)//STEP+1,l//STEP:(r-1)//STEP+1]
                if level>0:
                    patch[patch>0]=level
                used[t:b,l:r]=True
                positions.append([name,round(ox+x+.5,3),round(oy+y+.5,3),0,scale,level,dx,dy,height,depth])
                return True
        return False

    if not field:
        if style=='courtyard':
            landmark('CourtyardHall',.14 if number==15 else .43,.4 if number==15 else .26,
                     [.92,.81,.69,.61,.54,.47],.48,1.29,131)
            landmark('CourtyardWall',.76,.31,[.89,.71,.59],1,1.24,114)
            landmark('BlossomTree',.73,.38,[.89,.71,.59],.84,1.24)
        elif style=='bank':
            landmark('WatersidePavilion',.38,.29,[.82,.68,.55,.45],.57,1.21,119)
            landmark('Willow',.69,.18,[.74,.54,.46],.81,1,108)
            landmark('WoodenBoat',.77,.79,[.81,.67,.48])
        elif style in ('grove','frost','mist','grotto','ember'):
            for i in range(7):
                name = {'grove':'Bamboo' if i%3 else 'Juniper','frost':'SnowPine' if i%2 else 'FrostCluster',
                        'mist':'CliffWall' if i%3==0 else 'Juniper','grotto':'CliffWall' if i%2==0 else 'FrostCluster',
                        'ember':'Cinnabar'}[style]
                landmark(name,.09+i*.136,.31+(i%2)*.16,[.89,.72,.58,.47,.36],.66,1.37,100)
        elif style=='chamber':
            landmark('PaperScreen',.47,.31,[1.,.83,.69],1.,1.18,132)
            landmark('ScholarDesk',.38,.46,[.84,.62])
    # Keep extra doorway breathing room around reserved spawns/portals for
    # scattered decorative props so entrances never look visually choked.
    padded_reserved = [(l-6, t-6, r+6, b+8) for l, t, r, b in reserve]
    scatter_allowed = allowed.copy()
    for l,t,r,b in padded_reserved:
        scatter_allowed[max(0,int(t-oy)):max(0,math.ceil(b-oy)),max(0,int(l-ox)):max(0,math.ceil(r-ox))]=False
    scatter_forbidden = np.pad((~scatter_allowed).cumsum(0,dtype=np.int32).cumsum(1,dtype=np.int32),((1,0),(1,0)))
    for batch,names,scale,density in [(0,major,.72,30000),(1,detail,.56,16000),(2,detail,.43,10500)]:
        rng.shuffle(sites)
        count = 0
        for x,y in sites:
            if used[y,x]:
                continue
            if batch==0 and style in ('chamber','forge') and count>=4:
                break
            if batch==0 and not field and y>h*.72:
                continue
            model = names[(number+count)%len(names)]
            if batch==0 and style in ('courtyard','grove','mist','frost'):
                zoom_hint = rng.uniform(.47,.84)
            else:
                zoom_hint = scale*rng.uniform(.84,1.13)
            water = material[y//STEP,x//STEP]=='b'
            if style=='bank' and not water:
                model = 'Willow' if batch==0 else rng.choice(['PathLight','BushCluster','RedLanternPost'])
            if water and style!='bank':
                continue
            if style=='courtyard' and batch==0 and count==0:
                model='CourtyardHall' if number==15 else names[number%len(names)]
            if style=='forge' and batch==0:
                model=names[count%len(names)]
            if batch==2 and style in ('grove','courtyard','mist'):
                model=rng.choice(['BushCluster','Bamboo','BushCluster','Gneiss','Tallow'])
            if model in ('Waystone','PathLight','RedLanternPost','ShrineAltar','Forge','AlchemyFurnace','CanopyBed'):
                cap = 1 if model not in ('PathLight','RedLanternPost') else 3
                if sum(p[0]==model for p in positions)>=cap*(w*h//175000):
                    model = rng.choice(['WineJars','TeaSet','ScholarDesk']) if style in ('chamber','forge') else 'BushCluster' if style in ('grove','courtyard','bank') else 'Gneiss'
            if style=='bank' and water and model in ('Willow','VillageHouse'):
                model='LotusCluster'
            if batch==2 and style in ('forge','chamber') and count>=4:
                break
            if style=='grove' and batch==2:
                model=rng.choice(['BushCluster','Bamboo','Bamboo','BlossomTree'])
            yaw = rng.uniform(-.11,.11) if model not in ('Juniper','Bamboo','Gneiss','BushCluster','CliffWall','SnowShelf','Cinnabar','FrostCluster') else rng.uniform(-.65,.65)
            yaw = round(yaw,3)
            zoom = round(zoom_hint,3)
            sx,sz,_ = sizes[model]
            dx=math.ceil(zoom*(sx*abs(math.cos(yaw))+sz*abs(math.sin(yaw)))/UNIT)+2
            dy=math.ceil(zoom*(sz*abs(math.cos(yaw))+sx*abs(math.sin(yaw)))*SIN/UNIT)+2
            l,r,t,b=x-dx,x+dx+1,y-dy,y+dy+1
            if l<0 or t<0 or r>w or b>h:
                continue
            if scatter_forbidden[b,r]+scatter_forbidden[t,l]!=scatter_forbidden[b,l]+scatter_forbidden[t,r] or used[t:b,l:r].any():
                continue
            if water and not (material[t//STEP:(b-1)//STEP+1,l//STEP:(r-1)//STEP+1]=='b').all():
                continue
            used[max(t-6,0):b+6,max(l-10,0):r+10]=True
            # Give each footprint an even footing. Level only certified
            # interior cells, never a mixed walkable / blocked boundary.
            pad = levels[t//STEP:(b-1)//STEP+1,l//STEP:(r-1)//STEP+1]
            level = int(levels[y//STEP,x//STEP])
            pad[pad>0] = level
            positions.append([model,round(ox+x+.5,3),round(oy+y+.5,3),yaw,zoom,-1 if water else level,dx,dy])
            count+=1
            if count>=math.ceil(w*h/density):
                break
    return positions


def encode(array):
    return [''.join(line) for line in array.astype(str).tolist()]


def keep_sightlines(props, sizes, ground, origin, objects, excluded):
    """Project each roof/canopy onto the camera plane. An AABB contained
    entirely in a blocked cell can still hide a narrow path behind it.
    """
    ox,oy = origin
    targets = [o['matrix'][4:] for o in objects if o.get('events') and o['depth'] not in excluded]
    for prop in props:
        name,x,y,_,scale,level,rx,ry = prop[:8]
        if name in ('ShopFront','VillageHouse','MountainGate','CourtyardHall'):
            scale*=1.25
        elif name in ('TeaSet','ScholarDesk'):
            scale=max(.78,scale)
        rise=(sizes[name][2]*scale*(prop[8] if len(prop)>8 else 1.)+max(0,level)*.088)
        pixels=rise*math.sqrt(1.-SIN*SIN)/UNIT
        if any(abs(x-a)<rx+16 and y-ry-pixels-10<b<y+ry+5 for a,b in targets):
            continue
        # Preserve isolated tree silhouettes, but avoid placing large roofs
        # across an entire lane above their static collision footprint.
        left,right=max(0,int((x-ox-rx)/STEP)),math.ceil((x-ox+rx)/STEP)
        back,front=max(0,int((y-oy-ry-pixels)/STEP)),max(0,int((y-oy-ry)/STEP))
        road=ground[back:front,left:right]
        if name=='PathLight' and road.size and road.all(axis=1).any() and ground.sum()<200:
            continue  # On the two-cell footbridge the lamp hid the entire crossing.
        if pixels>=40 and road.size and (road.mean()>.36 or road.all(axis=1).any()):
            continue
        yield prop


def boundary_runs(lower, key, source, origin, ground):
    """Short guardrails close open stage edges except authored doorways.
    Coordinates are local cells on the N / E / S / W side of the terrain.
    """
    if '/field/' in key:
        return []
    edges = [edge.copy() for edge in (ground[0,:],ground[:,-1],ground[-1,:],ground[:,0])]
    for o in lower:
        if o['id'] not in (193,277) or o['depth'] in EXCLUDED_EXITS.get(key,()):
            continue
        pts = [point(m,(x,y)) for tag,m in source.shapes(o) if 'rect' in source.library[tag]
               for a,b,c,d in [source.library[tag]['rect']] for x in (a,c) for y in (b,d)]
        xs,ys = zip(*pts)
        l,r,t,b=min(xs)-origin[0],max(xs)-origin[0],min(ys)-origin[1],max(ys)-origin[1]
        for side,distance in enumerate((t,500-r,350-b,l)):
            if distance>18:
                continue
            a,z = (t,b) if side%2 else (l,r)
            edges[side][max(0,int((a-12)//STEP)):max(0,math.ceil((z+12)/STEP))] = False
    runs = []
    for side,edge in enumerate(edges):
        cuts = np.flatnonzero(np.diff(np.pad(edge,1))).tolist()
        runs.extend([side,a,b] for a,b in zip(cuts[::2],cuts[1::2]))
    return runs


def compile_scene(source, key, row, look, sizes):
    number = row['id']
    field = 'objects' in row
    matrix = source.bases['zd_map' if field else 'bj_d']
    lower = row['objects'] if field else row['lower']
    objects = list(lower)
    if not field:
        offset = transform(inverse(matrix),source.bases['bj_u'])
        objects += [dict(o,matrix=transform(offset,o['matrix'])) for o in row['upper']]
    walls = list(source.walls(objects))
    if field:
        points = [p[-2:] for shape in walls for _,contour in shape for p in contour]
        x,y = zip(*points)
        origin = (min(0,math.floor(min(x))),min(0,math.floor(min(y))))
        size = tuple(STEP*math.ceil((max(v)-o)/STEP) for v,o in zip((x,y),origin))
    else:
        origin = point(inverse(matrix),(0,0))
        size = (500,350)
    reserved = list(source.reserves(objects,field,number,matrix))
    hit = raster(walls,origin,size)
    blocked = hit[2::STEP,2::STEP]
    solid = hit.reshape(size[1]//STEP,STEP,size[0]//STEP,STEP).all(axis=(1,3))
    art = source.paint(lower,origin,size)
    style = OVERRIDES.get(key,look['style'])
    light = {'mist':'dawn','grove':'day','grotto':'cave','ember':'ember','courtyard':'dusk' if number%2 else 'day'}.get(style,look['light'])
    ground = connected_ground(blocked,source.portals,key,origin,matrix)
    mat,levels = classify(art,solid,~ground,style,number)
    outside = ~ground & ~blocked
    # Areas behind collision walls were transparent on the source stage.
    # Never give those areas the same floor as a walkable path.
    if style=='bank':
        mat[outside]='b'
        levels[outside]=0
    elif style in ('grove','mist','courtyard','frost'):
        mat[outside]='g' if style in ('grove','courtyard','mist') else 'r'
        levels[outside]=np.maximum(levels[outside],2)
    if style in ('mist','grove'):
        mat[ground & (mat=='g')]='d'
    # The blue tiled roofs of the eastern market and the ice-blue metal
    # in the final forge are not canals. Keep the stairs and paving clear.
    if key in ('part2/map/18','part2/map/72'):
        blocks = ~ground
        mat[blocks]='g' if style=='courtyard' else 'r'
        levels[blocks]=np.maximum(levels[blocks],2)
    # Bridge decks must be flush with actual walking cells. Decorative GLB
    # arches on inaccessible shelves previously advertised a route across water.
    if key=='part2/map/20':
        mat[ground]='w'
    if key=='part1/map/20':
        mat[ground]='s'
    if key in ('part1/map/2','part1/map/3'):
        mat[ground]='w'
    props = furnish(style,number,hit,reserved,origin,sizes,field,mat,levels)
    # The original display list used the outer void as a matte. Dress the
    # void separately, outside the full width of the roads and approaches.
    backdrop = []
    if not field and style!='bank' and outside.sum()>300:
        land = outside & ~grow(ground,4) & (mat!='b')
        # Foreground silhouettes must not cover a narrow path directly behind them.
        for offset in range(1,16):
            land[offset:] &= ~ground[:-offset]
        mask = np.repeat(np.repeat(land,STEP,axis=0),STEP,axis=1)
        scenery = furnish(style,number+1000,mask,reserved,origin,sizes,False,mat,levels)
        backdrop = [p for p in scenery if p[0] not in (
            'MountainGate','TimberCorridor','ShopFront','VillageHouse','CourtyardHall',
            'Waystone','PathLight','FireBrazier','RedLanternPost','Forge')][:14]
    if not field:
        excluded = EXCLUDED_EXITS.get(key,())
        props=list(keep_sightlines(props,sizes,ground,origin,lower,excluded))
        backdrop=list(keep_sightlines(backdrop,sizes,ground,origin,lower,excluded))
    if (((levels==0) & (mat!='b')) != ground).any():
        raise ValueError(f'{key}: walkable cells and terrain heights differ')
    return dict(style=style,light=light,origin=origin,cell=STEP,grid=encode(mat),levels=encode(levels),
                blocked=encode(blocked.astype(int)),reserved=[[round(v,3) for v in rect] for rect in reserved],
                excluded_exit_depths=EXCLUDED_EXITS.get(key,[]),
                boundary_runs=boundary_runs(lower,key,source,origin,ground),
                backdrop=backdrop,props=props,frame={'chamber':'TimberCorridor','forge':'TimberCorridor','courtyard':'TimberCorridor',
                                   'bank':'Willow','frost':'SnowPine','grove':'Bamboo','mist':'Juniper',
                                   'ember':'Cinnabar','grotto':'CliffWall'}[style])


def main():
    looks = read(DATA/'environment.json')
    sizes = mesh_bounds()
    result = {}
    for part in ('part1','part2'):
        source = Layers(part)
        for kind,rows in [('map',read(DATA/part/'maps.json')),('field',read(DATA/part/'fields.json')['frames'])]:
            for row in rows:
                key = f"{part}/{kind}/{row['id']}"
                result[key] = compile_scene(source,key,row,looks[key],sizes)
    styles = Counter(r['style'] for r in result.values())
    assert len(result)==116 and set(styles)==set(SETS)
    with (DATA/'world3d_layouts.json').open('w') as out:
        out.write('{"surfaces":'+json.dumps(SURFACES)+',"scenes":{\n')
        out.write(',\n'.join(json.dumps(k)+':'+json.dumps(v,separators=(',',':')) for k,v in result.items()))
        out.write('\n}}\n')
    print('SY_WORLD3D',len(result),styles,'props',sum(len(r['props']) for r in result.values()))


if __name__=='__main__':
    main()
