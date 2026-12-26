"""Blender construction of a river ferry, mooring and trailing willow."""
from craft import add, box, finish, gilt, jar, lantern, pole, post, pt, solid
from math import pi, sin, cos
from random import Random

def curved(points, radius, color, end=None, n=6):
    last = radius if end is None else end
    taper = (last-radius)/(len(points)-1)
    for i,(a,b) in enumerate(zip(points,points[1:])):
        pole(a,b,radius+i*taper,color,n,radius+(i+1)*taper)

def ferry():
    # Build around the waterline at the centre of buoyancy. X points aft.
    rng = Random(715)
    length = 2.09
    def rail(t):
        return .74-.56*t**4, .43+.34*t**4
    for i in range(24):
        t,u=i/12-1,(i+1)/12-1
        def section(v):
            w,y=rail(v)
            x=length*v
            return [(x,y-.08,-w),(x,-.15+.21*v**4,-w*.68),
                    (x,-.15+.21*v**4,w*.68),(x,y-.08,w)]
        solid(section(t),section(u),'552c1f')
        def deck(v):
            w,y=rail(v)
            return [(length*v,y-.09,-w),(length*v,y-.09,w),
                    (length*v,y-.034,w),(length*v,y-.034,-w)]
        solid(deck(t),deck(u-.002),rng.choice(['965534','af6840','844625','995433']))
        for s in [-1,1]:
            def edge(v,offset=0,shrink=1):
                w,y=rail(v)
                return (length*v,y+offset,s*w*shrink)
            for height,scale,rad,col in [(-.28,.91,.037,'a75d32'),(-.14,.98,.055,'713c26'),
                                          (-.073,1,.023,'d69d52'),(0,1,.056,'41241c'),(.041,1,.022,'edb15b')]:
                pole(edge(t,height,scale),edge(u,height,scale),rad,col)
            if i%3==0:
                pole(edge(t,-.25,.93),edge(t,.02),.036,'381e17')
    # Arched bamboo matting. Closed thin panels overlap under the lacquered hoops.
    def arch(x,j,depth=0):
        angle=j*pi/14
        return (x,.464+(.965+depth)*sin(angle),(.693+depth)*cos(angle))
    widths=[-.99,-.77,-.24,.39,.89,1.07]
    for k,(a,b) in enumerate(zip(widths,widths[1:])):
        for j in range(14):
            def panel(x):
                return [arch(x,j),arch(x,j+1),arch(x,j+1,-.046),arch(x,j,-.046)]
            solid(panel(a),panel(b),rng.choice(['6d3b25','875832','79492a','57311f']))
            for f in (.24,.71):
                pole(arch(a,j+f,.005),arch(b,j+f,.005),.012,rng.choice(['b77e40','9a632f','563523']),4)
        for s in (-1,1):
            box((a+b)/2,.532,s*.703,b-a,.149,.07,'48281d')
            box((a+b)/2,.604,s*.714,b-a,.026,.07,gilt)
    for x in widths:
        for shift,rad,color in [(0,.051,'321c16'),(.019,.02,'d8a05c')]:
            curved([arch(x+shift,j,.027+.044*bool(shift)) for j in range(15)],rad,color)
    # Roll-up side screens with a paper window, lashing and oar.
    for x in [-.5,.088,.64]:
        box(x,.782,.668,.42,.295,.056,'391d18')
        box(x,.78,.702,.344,.235,.02,'ffc269')
        for ix in range(-1,2):
            box(x+ix*.092,.78,.719,.02,.24,.027,'593121')
        for h in [.675,.808,.904]: box(x,h,.72,.395,.023,.028,'5b3220')
    pole((.94,.556,.826),(2.05,.715,.38),.036,'bb7636')
    pole((.51,.455,.99),(.97,.555,.822),.087,'69331e',5,.045)
    post(-1.25,-.38,.4,1.45,.033,'492417')
    box(-1.468,1.84,-.38,.61,.047,.062,'51221c')
    lantern(-1.61,1.433,-.38,.702)
    for x,z,sz in [(1.38,.12,.65), (1.31,-.24,.44),(-1.42,.17,.43)]:
        jar(x,.468,z,sz,'61472e')
    skiff=finish('Ferry')
    skiff.location=pt((4.68,-1.03,4.36))
    skiff.rotation_euler.z=-.235
    skiff.scale.x=.894

def quay_fittings():
    for x,z in [(.65,3.65),(.65,5.68),(2.54,3.65),(2.54,5.68)]:
        for i in range(3): post(x,z,-.121+i*.045,.035,.118,'c18952')
        post(x,z,.093,.034,.1,'a1774c')
    curved([(2.54,-.04,3.65),(2.6,-.16,3.727),(2.67,-.23,3.82),(2.88,-.32,3.933)],.018,'e6bb82')
    for i in range(3):
        x,z=1.39+.44*i,5.09+.16*(i%2)
        post(x,z,-.17,.38,.192,'87512b')
        for j in range(6): post(x,z,-.144+j*.061,.023,.2,'cf9751')
        post(x,z,.201,.02,.158,'674029')
        for j in range(5):
            pole((x-.088,.22,z+j*.045-.09),(x+.079,.231,z+.023+j*.045-.09),.026,'949888',5,.013)
    for i in range(6):
        box(1.17,-.151,4.12+i*.044,.62,.042,.044,'ae784f')
    for j in range(20):
        a=j*pi/10
        for i in range(3):
            d=.164+i*.043
            pole((2.01+d*cos(a),-.141,4.121+d*sin(a)),
                 (2.01+d*cos(a+pi/10),-.141,4.121+d*sin(a+pi/10)),.022,'dcae66')
    finish('Mooring')

def willow(x,z):
    rng=Random(842)
    def p(xx,h,zz):
        return (x+xx,h,z+zz)
    root=[p(0,-.13,0),p(-.11,.63,-.03),p(-.04,1.21,.1),p(-.44,1.91,.15),p(-.53,2.58,.08)]
    curved(root,.195,'493422',.109,9)
    for i in range(7):
        a=i*2*pi/7
        pole(root[1],p(.39*cos(a)-.08,-.02,.38*sin(a)),.107,'60452b',6,.055)
    for i in range(12):
        alpha=i*2.4
        h=2.86+.68*(i/11)
        spread=1.78-i*.086
        tip=p(-.58+spread*cos(alpha),h,spread*.82*sin(alpha))
        joint=p(-.61+spread*.55*cos(alpha),h+.12,spread*.41*sin(alpha))
        curved([root[3+i%2],joint,tip],.098,'503420',.027)
        for j in range(9):
            angle=alpha+rng.uniform(-1.3,1.3)
            end=rng.uniform(.35,.85)
            extent=rng.uniform(.92,2.16)
            def node(t):
                delta=end*(1-(1-t)**3)
                return (tip[0]+delta*cos(angle)-.116*t*t,tip[1]+.12*sin(t*pi*1.5)-extent*t*t,
                        tip[2]+delta*sin(angle))
            curved([node(q/6) for q in range(7)],.019,'4c5a28',.007,4)
            for k in range(18):
                t=(k+rng.uniform(0,.74))/18
                u,v,w=node(t)
                a=angle+k*2.41
                dx=.15*cos(a)
                dz=.16*sin(a)
                spread_y=rng.uniform(.092,.243)*(.79+t*.46)
                color=rng.choice(['204736','305832','45712f','557e30','779334']) if t>.26 else rng.choice(['426523','658833','8ca536','91ae45'])
                # Each hanging leaf has a fold and two planes, drawn double sided.
                add([(u,v,w),(u+dx*.78-.055,v-.062,w+dz*.76),
                     (u+dx*.72,v-.04,w+dz*.7+.024),(u+dx*.7+.047,v-.063,w+dz*.8),
                     (u+dx-.048,v-spread_y,w+dz)],[(0,1,2),(0,2,3),(1,4,2),(2,4,3)],color)
    finish('Willow')
