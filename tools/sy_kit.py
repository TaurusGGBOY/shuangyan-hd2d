"""Build Y-up modular scenery using the neighbouring project's read-only craft library."""
from pathlib import Path
import os
from math import sin, cos, pi
import numpy as np
import math
import random
import sys

ROOT = Path(__file__).resolve().parents[1]
def foliage():
    """Paint six stepped, hard-alpha sprays. Runs in the host Python with Pillow."""
    from PIL import Image, ImageDraw
    folder = ROOT/'game/assets/hd2d/foliage'
    folder.mkdir(parents=True,exist_ok=True)
    palettes = {
        'bamboo':'103436 1c4c40 336947 5d934e 93b95b c0d876',
        'pine':'102f34 174444 256054 417a58 68975d a5bb71',
        'green':'112e2d 1b4938 366746 5f9146 91b74d c1d56c',
        'maple':'451934 742137 a63628 d4572b f08a35 ffd066',
        'snow':'153543 275663 518089 91b3c5 bed6db e4f3f2',
        'blossom':'54233c 8c3a56 b45165 de7b88 f1adb0 fde3cd'}
    for k,(key,palette) in enumerate(palettes.items()):
        rng=random.Random(1317+k)
        colors=['#'+v for v in palette.split()]
        im=Image.new('RGBA',(192,144))
        pen=ImageDraw.Draw(im)
        pine=key in ('pine','snow')
        bamboo=key=='bamboo'
        for j in range(32 if not bamboo else 17):
            a=j*2.4
            r=math.sqrt(rng.random())
            x,y=96+cos(a)*r*66,75+sin(a)*r*(27 if pine else 41)
            pen.line([(94,104),(x*.52+45,y+10),(x,y)],colors[0],2)
            for i in range(27 if not bamboo else 14):
                angle=rng.uniform(-pi,pi)
                u,v=x+16*cos(angle),y+11*sin(angle)
                if bamboo:
                    angle=.32+.58*sin(i) if x>96 else pi-.32+.58*sin(i)
                l=rng.uniform(.48,1.08)*(33 if bamboo else 18 if pine else 11)
                w=l*(.085 if bamboo else .14 if pine else .48)
                dx,dy=cos(angle),sin(angle)
                shade=round((118-v)/24+rng.uniform(-1,1.48))
                if key=='snow' and v<y+1:
                    shade+=2
                pts=[(u,v),(u+l*.54*dx-w*dy,v+l*.54*dy+w*dx),
                     (u+l*dx,v+l*dy+(5 if bamboo else 0)),
                     (u+l*.4*dx+w*dy,v+l*.4*dy-w*dx)]
                pen.polygon([(a,b+2) for a,b in pts],colors[max(0,min(4,shade-2))])
                pen.polygon(pts,colors[max(1,min(5,shade))])
                if key=='blossom' and i%5==0:
                    pen.ellipse((u-4,v-4,u+4,v+4),colors[4+i%2])
                    pen.rectangle((u-1,v-1,u+1,v+1),'#ffc559')
        im.resize((384,288),Image.Resampling.NEAREST).save(folder/f'leaf_{key}.png')


if '--foliage' in sys.argv:
    foliage()
    sys.exit(0)

import bpy
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "tools"))
import brocade

# Expand the 3x3 brush atlas in memory, before craft creates its shared material.
# The terrain and the props use the same 4x4 cell coordinates.
fmj_swatches, fmj_unwrap = brocade.swatches, brocade.unwrap


def swatches(n=384):
    original = fmj_swatches(n)
    cells = [original[:, j*n:(j+1)*n, i*n:(i+1)*n] for j in range(3) for i in range(3)]
    y, x = np.mgrid[:n, :n]/n * (2*pi)
    grain = np.random.default_rng(531).normal(0,.13,x.shape)
    dust = grain + .18*np.sin(3*x+np.cos(5*y)) + .09*np.cos(23*y+np.sin(6*x))
    vein = np.exp(-100*np.sin(x*2+y+np.cos(3*y)+dust*.4)**2)
    seam = np.exp(-140*np.sin(y*3)**2)
    weave = np.cos(68*x)*np.cos(67*y)+.52*np.sin(8*y+np.sin(5*x))
    for height, roughness, tint in [
        (dust,.91,[1,.96,.88]), (.21*dust+vein,.44,[.81,.95,1.07]),
        (dust-vein,.86,[1,.82,.71]), (dust*.46,.92,[.94,1,1.04]),
        (dust+.19*np.sin(18*x+np.sin(36*y)),.97,[.93,1,.83]),
        (.29*weave+.2*seam,.74,[1.08,1.02,.92]),
        (dust*.44+.15*np.sin(43*y+np.sin(x*3))-seam,.81,[1,.93,.83])]:
        dy, dx = np.gradient(height)
        normal = np.stack([-dx,-dy,np.ones_like(x)],axis=-1)
        normal /= np.linalg.norm(normal,axis=-1,keepdims=True)
        orm = np.stack([np.ones_like(x),roughness-.07*height,np.zeros_like(x)],axis=-1)
        cells.append(np.stack([(.85+.24*height[:,:,None])*tint,.5+.5*normal,orm]))
    return np.concatenate([np.concatenate(cells[j:j+4],axis=2)
                           for j in range(0,16,4)],axis=1).clip(0,1)


def unwrap(mesh, name, tints):
    # Use the library's original material families for the renamed parts.
    family = {'PaperScreen':'Screen', 'Juniper':'Pine', 'SnowPine':'Pine',
              'Tallow':'Maple', 'BlossomTree':'Laurel', 'Willow':'Laurel',
              'Bamboo':'BambooGrove', 'AlchemyFurnace':'Furnace', 'ShrineAltar':'Altar'}
    fmj_unwrap(mesh,family.get(name,name),tints)
    layer = mesh.uv_layers.active.data
    uv = np.empty((len(layer),2),dtype=np.float32)
    layer.foreach_get('uv',uv.ravel())
    tile = np.floor(uv*3)
    index = tile[:,0]+tile[:,1]*3
    if name in ('Gneiss','CliffWall','StoneStairs','Waystone'):
        index[:] = 7
    elif name in ('FrostCluster','Cinnabar','SnowShelf','BushCluster'):
        index[:] = dict(FrostCluster=10,Cinnabar=11,SnowShelf=12,BushCluster=13)[name]
    elif name in ('PaperScreen','CanopyBed'):
        index[index==4] = 14
    elif name == 'Footbridge':
        index[index==0] = 15
    layer.foreach_set('uv',((uv*3-tile+np.stack([index%4,index//4],axis=-1))/4).ravel())


brocade.swatches, brocade.unwrap = swatches, unwrap
import craft as c

rng = random.Random(6591201)
slate = ['233643','293e48','304c59','375a65','436975']
cedar, lacquer, jade, bronze = '562923','923928','286864','bb8745'
ice = ['415875','599bb1','8ac8cf','b2ddeb','e3f4fa']
rock = ['34414d','4b5861','657478','7b8782']
ash = ['664333','844e36','be8351','dca863']
names = []


def module(name, obj=None):
    obj = obj or c.finish(name)
    obj.name = obj.data.name = name
    obj.location = c.pt((len(names) % 5 * 10, 0, len(names) // 5 * 9))
    names.append(name)


def column(x, z, height):
    c.lathe_bands(x,0,z,[(.10,.31,.29,rock[1]),(.08,.26,.24,rock[2]),(.10,.22,.19,rock[3]),
        (.07,.18,.18,bronze),(height-.62,.15,.13,lacquer),
        (.05,.15,.17,bronze),(.07,.16,.19,jade),(.10,.21,.21,bronze),(.08,.25,.25,cedar)],n=20)
    c.bracket_set(x,height,z,s=.88,c_arm=lacquer,c_top=jade,along_z=True)


def hall(open_sides):
    # Stepped chamfered stone plinth with subtle recessed border rim
    for n in range(4):
        c.cbox(0,.04+n*.085,0,5.85-.20*n,.085,3.98-.20*n,rock[min(3, n+1)])
    # Front stone stair apron
    for s in range(3):
        c.cbox(0,.04+s*.085,2.08-s*.17,1.95,.085,.34,rock[2+s%2])
    for x in (-2.27,2.27):
        for z in (-1.25,1.25):
            column(x,z,2.76)
    if not open_sides:
        c.cbox(0,1.48,-.34,4.48,2.36,2.04,cedar)
        for sign in (-1,1):
            column(.85*sign,1.25,2.76)
            c.lattice(1.55*sign,1.49,.82,1.08,1.53,cedar,'e6c58d')
            c.cbox(.38*sign,1.41,.78,.73,2.19,.13,lacquer)
            for row in range(4):
                for k in range(3):
                    c.oval(sign*(.13+k*.235),.59+row*.53,.87,.034,.034,.024,bronze,n=8,rings=5)
            c.pole((.125*sign,1.33,.9),(.125*sign,1.58,.9),.03,bronze)
    for sign in (-1,1):
        c.cbox(0,2.79,sign*1.25,5.13,.23,.23,cedar)
        c.cbox(0,2.79,sign*1.38,4.86,.036,.035,bronze)
        c.lantern(sign*1.95,2.47,1.62,.82)
    c.roof(0,3,0,6.36,4.84,1.62,shade=slate,ridge_gold=True)
    # Ridge finials (chiwen-inspired silhouette ornaments)
    for sign in (-1,1):
        c.cbox(sign*2.82,4.58,0,.22,.34,.18,bronze)
        c.cbox(sign*2.88,4.78,0,.14,.16,.14,'d9a84e')
    module('WatersidePavilion' if open_sides else 'CourtyardHall')


def crag(name,palette,count):
    for i in range(count):
        a = i*2.39996
        x,z = .41*math.sqrt(i)*math.cos(a),.32*math.sqrt(i)*math.sin(a)
        h = rng.uniform(1.60,3.35)/(1+i*.12)
        w = rng.uniform(.40,.74)
        n = rng.randrange(7,11)
        low = None
        for j,(y,radius) in enumerate([(0,.96),(.18,1.02),(.45,.94),(.72,.79),(.91,.56),(1,.27)]):
            ring = []
            for k in range(n):
                u = 2*math.pi*k/n
                d = radius*w*rng.uniform(.86,1.10)
                ring.append((x+d*math.cos(u)+y*x*.23,h*y*(1+.042*math.sin(u*2)),z+.85*d*math.sin(u)+y*z*.18))
            if low:
                c.solid(low,ring,palette[min(len(palette)-1, max(0, j-1))],cap_lo=j==1,cap_hi=j==5)
            low=ring
    module(name)


hall(False)
hall(True)
crag('Gneiss',rock,9)
crag('SnowShelf',rock[:2]+ice[-2:],8)
crag('FrostCluster',ice[1:],11)
crag('Cinnabar',ash,8)
# Branch endpoints are shared with the tier layout in sy_foliage_cards.gd.
for name in ('Juniper','Tallow','Willow','BlossomTree','SnowPine'):
    pine = name in ('Juniper','SnowPine')
    bark = '54382e' if not pine else '473b36'
    c.sweep([(0,0,0),(.16,.66,.03),(-.08,1.38,.12),(.12,2.18,0),
             (-.05,3,-.08),(0,4.45 if pine else 3.85,0)],
            [.255,.165,.132,.114,.072,.024],bark)
    for i in range(7):
        u = i*2.4
        c.pole((0,.27,0),(.46*cos(u),.018,.45*sin(u)),.112,bark,7,.02)
    for i in range(13):
        u = 2.4*i
        y = (1.74 if pine else 2.22)+i*(.207 if pine else .117)
        r = (1.48-i*.092) if pine else 1.35-.048*i
        end = (cos(u)*r,y,sin(u)*r)
        c.sweep([(0,y-.69,0),(.28*r*cos(u),y-.31,.43*r*sin(u)),
                 (.73*r*cos(u),y-.26,.7*r*sin(u)),end],[.09,.067,.046,.019],bark,7)
        for side in [-1,1]:
            c.pole(end,(end[0]+.25*cos(u+side),y+.23,end[2]+.25*sin(u+side)),.028,bark,6,.009)
        if name=='Willow':
            for j in range(4):
                x,z=end[0]+j*.11,end[2]+.11*cos(j)
                h=rng.uniform(.82,1.91)
                c.pole((x,y,z),(x+.12,y-h,z),.014,'59722f',4,.005)
                for k in range(9):
                    c.blade((x+.011*k,y-k*h/9,z),(.14*(-1)**k,-.18,.08),.038,.04,'8fad5a')
    module(name)

for i in range(9):
    x,z=.68*cos(i*2.4),.51*sin(i*2.4)
    length=.305+i*.018
    for j in range(10):
        a=(x+j*x*.043,j*length,z)
        b=(x+(j+1)*x*.043,(j+1)*length,z)
        c.pole(a,b,.057-j*.0017,'3c6653',8)
        c.pole(b,(b[0],b[1]+.019,z),.063-j*.0017,'8ba967',8)
        if j>=4 and j%2==i%2:
            c.pole(b,(b[0]+.53*cos(j+i),b[1]+.37,b[2]+.42*sin(i+j)),.026,'53784c',5,.01)
module('Bamboo')

for n in range(9):
    c.cbox(0,.37,n*.31-1.24,2.32,.15,.294,rng.choice(ash[:3]),.012)
for x in (-1,1):
    for z in (-1.12,0,1.12):
        c.post(x,z,0,1.11,.095,cedar)
        c.post(x,z,1.11,.058,.109,bronze)
        for y in (.64,.72,.8):
            c.post(x,z,y,.05,.11,'bc995f')
    c.pole((x,.9,-1.12),(x,.9,1.12),.049,cedar)
module('Footbridge')

c.cbox(0,1.33,0,3.25,2.66,.14,cedar)
for i in (-1,0,1):
    c.lattice(i*1.04,1.39,.11,.92,2.15,cedar,'d6c79e')
    c.cbox(i*1.04,.075,0,.25,.15,.71,bronze)
module('PaperScreen')
for i in range(9):
    c.cbox(0,.075+i*.15,0,1.25,.14,1.19,rock[i%3])
c.lathe(0,1.35,0,[(0,.63),(.14,.54),(.34,.43),(.57,.42)],'593830',n=12)
c.post(0,0,1.9,.06,.365,'ff8c32',emissive=True)
for i in range(18):
    a=i*2.4
    c.oval(.28*math.sin(a),1.97,.28*math.cos(a),.093,.074,.089,'402124',n=7,rings=4)
c.jar(.97,0,.31,.68,'48777a')
c.jar(1.29,0,-.27,.53,'633b2c')
module('Forge')
for i in range(6):
    c.cbox(0,.05+i*.10,0,1.02-.11*i,.10,1.02-.11*i,rock[2 if i%2==0 else 1])
c.post(0,0,.6,.56,.165,rock[1])
c.cbox(0,1.2,0,.78,.11,.78,rock[2])
c.cbox(0,1.27,0,.68,.06,.68,rock[3])
c.cbox(0,1.56,0,.44,.57,.44,'ffad4c',emissive=True)
for x in (-.24,.24):
    for z in (-.24,.24):
        c.post(x,z,1.28,.59,.045,rock[1])
c.lathe(0,1.87,0,[(0,.66),(.08,.65),(.16,.48),(.34,.22),(.48,.08),(.55,.04)],rock[2],n=8)
c.oval(0,2.46,0,.075,.095,.075,bronze,n=8,rings=5)
module('PathLight')


# Street and courtyard
c.gate(0,0)
module('MountainGate')
module('StoneArchBridge', c.bridge(0))
c.house(0,0,4.6,False,['573d2b','845d40','b58552','aa7241','ca9156'])
module('VillageHouse')
c.house(0,0,5.2,True,slate)
c.stall(0,2.84,'8b3931')
module('ShopFront')
for corner in [False,True]:
    for axis in range(1+corner):
        def section(x,y,z,w,h,d,col):
            if axis:
                c.cbox(-1.58+z,y,1.58+x,d,h,w,col)
            else:
                c.cbox(x,y,z,w,h,d,col)
        for j in range(6):
            for i in range(6):
                section(-1.33+i*.53,j*.28+.14,0,.523,.274,.35,rock[rng.randrange(1,4)])
        for h,w,col in [(.15,.5,rock[0]),(1.71,.46,cedar),(1.8,.71,slate[1])]:
            section(0,h,0,3.25,.13,w,col)
        for i in range(24):
            section(-1.54+i*.134,1.89,0,.09,.095,.78,slate[i%4])
    c.cbox(-1.58,1,0,.45,2,.45,rock[2])
    c.cbox(-1.58,2,0,.58,.14,.58,slate[0])
    module('WallCorner' if corner else 'CourtyardWall')
for i in range(17):
    c.cbox((i-8)*.23,.1,0,.223,.2,2.52,rng.choice(ash[:3]))
for x in (-1.77,1.77):
    for z in (-1,1):
        column(x,z,2.45)
c.roof(0,2.66,0,4.5,3.2,.91,shade=slate)
c.lantern(0,2.11,.94)
module('TimberCorridor')
for x in (-1.4,0,1.4):
    c.cbox(x,.39,0,.21,.78,.21,c.stone[2])
    c.lathe_bands(x,.78,0,[(.07,.18,.13,rock[2]),(.12,.09,.13,c.stone[2]),(.14,.13,.015,c.stone[2])])
for j in range(12):
    c.cbox(-1.28+.23*j,.36,0,.087,.45,.08,c.stone[0])
for y in (.13,.6):
    c.cbox(0,y,0,2.88,.14,.17,c.stone[3])
module('StoneBalustrade')
for i in range(7):
    h=.133*(i+1)
    c.cbox(0,h*.5,.9-.3*i,3,h,.297,rock[2+i%2])
    c.cbox(0,h-.04,.915-.3*i,3.06,.074,.316,c.stone[1])
module('StoneStairs')

# Round daïs with inlaid yin and yang, brass annuli and eight trigrams.
c.lathe_bands(0,-.41,0,[(.16,3.34,3.26,rock[1]),(.05,3.22,3.20,bronze),
                         (.18,3.18,3.10,rock[2]),(.02,3.05,3.05,slate[1])],n=72)
for i in range(72):
    u=i*pi/36
    for r in (1.82,1.9,2.88,2.95):
        c.pole((cos(u)*r,0,sin(u)*r),(cos(u+pi/36)*r,0,sin(u+pi/36)*r),.018,bronze,5)
    a,b=u,u+pi/36
    c.add([(0,.008,0),(1.78*cos(a),.008,1.78*sin(a)),(1.78*cos(b),.008,1.78*sin(b))],
          [(0,1,2)],slate[0] if i<36 else c.stone[2])
    if i % 9 == 0:
        c.cbox(3.06*cos(a),.02,3.06*sin(a),.22,.05,.22,rock[3])
for sign,col,eye in [(1,c.stone[2],slate[0]),(-1,slate[0],c.stone[2])]:
    c.post(.89*sign,0,.009,.004,.89,col,40)
    c.post(.89*sign,0,.014,.004,.235,eye,22)
for i in range(8):
    a=i*pi/4
    for j in range(3):
        r=2.16+j*.22
        def stroke(t):
            return r*cos(a)-t*sin(a),.016,r*sin(a)+t*cos(a)
        for x,z in ([(-.48,.48)] if i & (1<<j) else [(-.48,-.09),(.09,.48)]):
            c.pole(stroke(x),stroke(z),.047,bronze,6)
module('TaijiPlatform')

# Joinery and domestic wares
def table(x,y,z,w,d):
    for side in (-1,1):
        for end in (-1,1):
            u,v=x+side*(w*.5-.11),z+end*(d*.5-.1)
            c.cbox(u,y/2,v,.096,y,.096,cedar)
            c.cbox(u,.08,v,.12,.115,.12,bronze)
        c.cbox(x,y-.1,z+side*(d*.5-.1),w-.2,.12,.06,lacquer)
    c.cbox(x,y,z,w,.09,d,ash[1])
    c.cbox(x,y-.046,z,w+.02,.02,d+.02,bronze)


table(0,.79,0,2.4,1.1)
c.box(-.12,.84,0,1.05,.009,.63,'dfc99b')
for x in (-.64,.4):
    c.pole((x,.88,-.34),(x,.88,.34),.054,'cdb680')
c.oval(.65,.87,.19,.14,.036,.11,'272322')
c.post(.81,-.22,.84,.22,.085,jade)
for i in range(6):
    c.pole((.81,.95,-.22),(.68+i*.05,1.26+rng.random()*.13,-.18),.013,bronze,5)
module('ScholarDesk')
for kind in ('Bookshelf','Cabinet','HerbCabinet'):
    c.box(0,1.32,-.251,2.52,2.64,.12,cedar)
    for x in (-1.24,0,1.24):
        c.cbox(x,1.32,0,.081,2.64,.63,ash[0])
    for y in (0,.63,1.26,1.89,2.52):
        c.cbox(0,y+.069,0,2.62,.114,.64,ash[1])
        if y>2.4:
            break
        for side in (-1,1):
            if kind=='HerbCabinet' or (kind=='Cabinet' and y<.7):
                for j in range(3):
                    x=(.225+.395*j)*side
                    for k in range(2):
                        h=y+.25+k*.25
                        c.cbox(x,h,.252,.37,.231,.16,rng.choice(ash[:2]))
                        c.box(x,h+.04,.335,.15,.051,.015,'dbc991')
                        c.oval(x,h-.04,.353,.031,.031,.03,bronze,n=6,rings=4)
            elif kind=='Bookshelf':
                for i in range(8):
                    x=(.15+i*.135)*side
                    h=rng.uniform(.32,.47)
                    c.box(x,y+.126+h*.5,.05,.124,h,.36,rng.choice([jade,cedar,slate[1],lacquer]))
                    c.box(x,y+.126+h*.68,.24,.06,.125,.012,'d9b46e')
            else:
                c.jar(.62*side,y+.127,0,.78,jade if side>0 else 'afb9ae')
    if kind=='HerbCabinet':
        for i in (-1,0,1):
            c.jar(i*.64,2.646,0,.85,jade)
    module(kind)

table(0,.63,0,1.18,.84)
c.jar(0,.68,0,.61,jade)
for s in (-1,1):
    table(s*1.04,.47,0,.67,.67)
    c.lattice(s*1.04,.93,-.3,.67,.86,cedar,'945040')
    c.lathe(.34*s,.68,.1,[(0,.058),(.087,.092),(.092,.076),(.013,.05)],'d1ccae')
module('TeaSet')
table(0,.45,0,2.73,1.58)
c.cbox(0,.565,0,2.62,.18,1.52,'c5ae8a')
c.cbox(.26,.69,0,1.92,.11,1.44,'985348')
c.oval(-.97,.69,0,.25,.13,.54,'e5c684')
for x in (-1.31,1.31):
    for z in (-.73,.73):
        c.post(x,z,.46,1.98,.055,cedar)
        c.cbox(.92*x,1.49,z,.32,1.55,.084,'9f3140')
        c.cbox(.92*x,1.33,z,.36,.086,.093,bronze)
c.cbox(0,2.47,0,2.9,.18,1.78,cedar)
c.cbox(0,2.35,.79,2.78,.18,.12,'c77751')
module('CanopyBed')

for name in ('AlchemyFurnace','FireBrazier'):
    for i in range(3):
        u=i*2.0944
        c.pole((.46*cos(u),0,.46*sin(u)),(.29*cos(u),.57,.29*sin(u)),.073,bronze)
    c.lathe_bands(0,.32,0,[(.11,.32,.43,bronze),(.36,.43,.62,'3f6e63'),(.1,.62,.64,bronze)])
    if name=='AlchemyFurnace':
        c.lathe_bands(0,.89,0,[(.27,.63,.49,jade),(.07,.49,.51,bronze),(.25,.51,.19,jade),(.17,.19,.06,bronze)])
        for i in range(12):
            a=i*pi/6
            c.oval(.584*cos(a),1.05,.584*sin(a),.06,.088,.06,'ff8621',8,4)
    else:
        c.post(0,0,.89,.02,.58,'ff7c20',18)
        for i in range(16):
            x,z=.45*sin(i*2.4),.31*cos(i*2.4)
            c.pole((x,.9,z),(x*.64,1.02+rng.random()*.47,z*.73),.106,rng.choice(['ffb239','f85215']),7,.009)
    module(name)

c.lathe_bands(0,0,.34,[(.32,.42,.39,ash[1]),(.34,.4,.4,cedar),(.14,.36,.24,slate[0])])
c.cbox(0,.88,.34,1,.18,.39,rock[0])
for side in (-1,1):
    c.post(side*.96,-.27,0,1.27,.085,cedar)
for y in (.27,1.13):
    c.cbox(0,y,-.27,2,.14,.14,cedar)
for i in range(6):
    x=(i-2.5)*.3
    c.cbox(x,.79,-.178,.089,1.07,.038,'b7cacb')
    c.cbox(x,1.32,-.178,.25,.04,.06,bronze)
    c.post(x,-.178,1.34,.31,.036,lacquer)
module('AnvilSwordRack')
for i in range(5):
    c.jar(.69*sin(2*pi*i/5),0,.59*cos(2*pi*i/5),rng.uniform(.85,1.44),rng.choice([jade,ash[0],cedar]))
module('WineJars')
table(0,.86,0,2.3,.83)
c.lattice(0,1.57,-.24,1.26,1.26,cedar,'c07237')
c.roof(0,2.24,-.21,1.83,1.21,.54,shade=slate)
for s in (-1,1):
    c.post(.84*s,0,.91,.48,.058,lacquer)
    c.oval(.84*s,1.43,0,.057,.11,.05,'ffaf39')
c.lathe(0,.91,.14,[(0,.14),(.25,.21),(.27,.18)],bronze)
for x in (-.063,0,.063):
    c.post(x,.14,1.17,.38,.009,ash[1])
module('ShrineAltar')

# Rock strata and understory
for i in range(12):
    x,z=(i-5.5)*.43,.26*sin(i*1.45)
    h=rng.uniform(2.7,5.3)
    for j in range(6):
        y=j*h/6
        c.lathe(x,y,z,[(0,.80),(.11,.86),(h/6,.68)],rock[(i+j)%4],n=7,
                sx=.85,sz=1.24,wobble=.092)
module('CliffWall')
for i in range(48):
    a=i*2.4
    r=rng.uniform(.23,.71)
    c.blade((.31*cos(a),0,.31*sin(a)),(r*cos(a),rng.uniform(.14,.42),r*sin(a)),
            .086,.21,rng.choice(c.green),serrate=True)
module('BushCluster')
for i in range(7):
    a=i*2.4
    x,z=.66*cos(a),.44*sin(a)
    c.oval(x,.058,.71*z,.31,.037,.25,rng.choice(c.green),10,4)
    if i%3==0:
        c.post(x,z,0,.43,.017,'42794e')
        c.petal_ring(x,.43,z,9,.018,.212,.181,'e79394')
        c.oval(x,.5,z,.071,.05,.071,bronze,8,4)
module('LotusCluster')
import harbor
harbor.ferry()
boat=bpy.data.objects['Ferry']
boat.name=boat.data.name='WoodenBoat'
boat.rotation_euler.z=0
boat.scale.x=1
boat.location=c.pt((len(names)%5*10,0,len(names)//5*9))
names.append(boat.name)

c.cbox(0,.15,0,.54,.3,.53,rock[2])
c.post(0,0,.3,2.45,.09,lacquer)
c.cbox(0,2.64,0,1.89,.102,.145,cedar)
for s in (-1,1):
    c.lantern(s*.69,2.08,0,1.04)
    c.pole((0,2.14,0),(s*.53,2.62,0),.045,bronze)
c.lathe(0,2.67,0,[(0,.13),(.13,.12),(.29,.01)],bronze)
module('RedLanternPost')
c.cbox(0,.07,0,1.42,.14,.92,rock[1])
c.cbox(0,.19,0,1.18,.12,.72,rock[2])
c.cbox(0,.94,0,.78,1.59,.34,rock[3])
c.cbox(0,1.77,0,.98,.16,.52,rock[1])
c.cbox(0,1.89,0,.74,.09,.36,slate[1])
c.cbox(0,1.01,.17,.49,1.32,.03,rock[0])
for y in (.58,1,1.42):
    for s in (-1,1):
        c.pole((s*.142,y-.08,.19),(0,y+.062,.19),.027,bronze,5)
module('Waystone')

bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'art/sy_environment.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(ROOT/'game/models/sy_environment.glb'),export_format='GLB',
    export_apply=True,export_tangents=True,export_texcoords=True,export_vertex_color='ACTIVE',
    export_yup=True,export_animations=False)
print('SY_KIT',len(names),bpy.app.version_string)
