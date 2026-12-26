"""Blender: a painted surface atlas, relief/metal maps and box-projected UV islands."""
import bpy
import numpy as np

# Each swatch has its own value wash, ridges and pigment, modulated by the
# authored Tint. UVs stay within swatches even across a hard normal seam.
def swatches(n=512):
    y, x = np.mgrid[:n, :n] / n
    rng = np.random.default_rng(173)
    tau = np.pi * 2
    def wave(u):
        return np.sin(tau * u)
    def wash(freq, stretch):
        return sum(wave(x * rng.integers(1, freq+1) + y * rng.integers(1, stretch+1)
                        + rng.random()) for _ in range(14)) * .085
    grain = wash(83, 55)
    cloudy = wash(8, 9) + grain*.36
    stroke = wash(6, 83)
    def mark(t, size):
        return np.exp(-(t / size)**2)
    def line(t, w):
        return mark((t+.5)%1-.5, w)
    def surface(h, tint, rough, metal=0., stains=0., relief=1.):
        # Broken dark underpainting and broad brush marks remain visible at gameplay distance.
        value = np.clip(.82+h*.216+grain*.061+.094*cloudy-.09*(cloudy<-.32), .22, 1.)
        rgb = value[:,:,None]*tint + np.broadcast_to(stains, x.shape)[:,:,None]*[-.08,.025,.065]
        dy, dx = np.gradient(h)
        vec = np.stack((-dx*relief, -dy*relief, np.ones_like(dx)),axis=2)
        normal = .5 + .5*vec / np.linalg.norm(vec,axis=2,keepdims=True)
        orm = np.stack([np.ones_like(x),rough + .065*cloudy - .052*h,metal+0*x],axis=2)
        return np.stack([rgb, normal, orm])
    knot = mark(x-.34,.16)*mark(y-.45,.1)
    wood = y*13 + .17*wave(x*2+y) + .095*cloudy + 1.3*knot
    lacquer = surface(.46*wave(wood)+.19*wave(3*wood)+.56*stroke+.36*knot,
                      [1.12,1.06,.99],.51,relief=1.7)
    # Curved glazed tile edges, pooled green glaze in the hollows.
    u = (x*5)%1-.5
    v = (y*5+.27*u*u)%1
    glaze = surface(.55*wave(x*5+.25)+.43*mark(v-.08,.04)-1.42*line(v,.035)+cloudy*.37,
                    [1.,1.1,1.12],.37,.075, .32*wave(x*5+.25),1.8)
    row = y*6 + .032*cloudy
    col = x*3 + .5*(np.floor(row)%2)+.014*grain
    seam = np.maximum(line(row,.039),line(col,.023))
    brick = surface(-2.0*seam+.62*cloudy+.27*wave(np.floor(col)*.31+np.floor(row)*.44),
                    [1.1,1.11,1.09],.83,relief=1.6)
    bark_uv = x*18+.19*wave(y*3+x*2)+.18*cloudy
    bark = surface(.65*wave(bark_uv)-1.15*line(bark_uv+.13,.098)+stroke.T*.9,
                   [1.09,1.05,.95],.85,relief=1.55)
    # Broken twill, cloud scrolls and woven gold selvedge.
    silk = wave(x*99)*wave(y*99)*.22+.14*wave(45*(x+y))+.23*wave(8*x+cloudy*.2)
    loop = line(y*5+.2*wave(x*5),.047)*.49
    cloth = surface(silk+loop+line(y*2,.035),[1.12,1.07,1.01],.69,relief=.58)
    tarnish = np.clip((cloudy+.28*grain-.14)*2,0,1)
    bronze = surface(.27*grain+.58*cloudy+.46*line(y*12+.3*wave(x*4),.093),
                     [1.14,1.1,.99],.48,.76-.36*tarnish,tarnish*2.1)
    gilt = surface(.49*stroke+.21*grain+line(6*x+wave(3*y),.07)*.52,
                   [1.17,1.12,1.04],.39,.67,relief=.64)
    rock = surface(.97*cloudy+grain*.45-.73*line(4*y+wave(x)*.3+cloudy*.26,.11),
                   [1.09,1.11,1.13],.86,stains=cloudy*.35,relief=1.29)
    vein = line(y,.018) + .62*line(x*7-abs(y-.5)*3,.056)
    leaf = surface(.29*vein+.38*cloudy+.31*wave(y),[1.06,1.14,.94],.78)
    return np.concatenate([np.concatenate(row,axis=2) for row in
             [(lacquer,glaze,brick),(bark,cloth,bronze),(gilt,rock,leaf)]],axis=1).clip(0,1)


def material():
    m = bpy.data.materials.new('Silk and stone')
    m.use_nodes = True
    m.use_backface_culling = False
    nodes, link = m.node_tree.nodes, m.node_tree.links.new
    bsdf = nodes.get('Principled BSDF')
    bsdf.location = (60,180)
    def texture(label, pixels, height):
        h,w,_ = pixels.shape
        image = bpy.data.images.new(label, width=w,height=h,alpha=False)
        if label != 'Pigment':
            image.colorspace_settings.name = 'Non-Color'
        rgba = np.ones((h,w,4), dtype=np.float32)
        rgba[:,:,:3] = pixels
        image.pixels.foreach_set(rgba.ravel())
        image.update()
        image.pack()
        tex = nodes.new('ShaderNodeTexImage')
        tex.image = image
        tex.location = (-700,height)
        return tex.outputs['Color']
    color, normal, orm = swatches()
    link(texture('Pigment',color,420),bsdf.inputs['Base Color'])
    bump = nodes.new('ShaderNodeNormalMap')
    bump.location = (-260,-190)
    link(texture('Relief',normal,-240),bump.inputs['Color'])
    link(bump.outputs['Normal'], bsdf.inputs['Normal'])
    split = nodes.new('ShaderNodeSeparateColor')
    split.location = (-270,100)
    link(texture('Finish',orm,90), split.inputs['Color'])
    link(split.outputs['Green'],bsdf.inputs['Roughness'])
    link(split.outputs['Blue'],bsdf.inputs['Metallic'])
    return m


def swatch(name, rgb, z):
    r,g,b = rgb
    if name in ('Guardian','Karst','Crag','Scree','Pillar','Cliff','CavePortal','Stone','Shore','Gravel','Stele','Headstone'):
        return 7
    if name in ('Laurel','Maple','Pine','Cypress','Bush','BambooGrove','WinterTree','Fern','Reed','Lotus','Sedge','Wildflowers','Meadow'):
        return 3 if r > g*1.04 and r < .19 and b < g else 8
    if name in ('Banner','Valance') or (name=='Booth' and z>1.52):
        return 4
    if name in ('Immortal','Furnace','Altar') and g>r*.8 and b>g*.47 and g<.32:
        return 5
    if r>.29 and g>.10 and r>1.29*g and g>2.2*b:
        return 6
    if b>=g*.98 and b>r*1.11:
        return 1
    if abs(r-g)<.07 and b>r*.48 and g>.085:
        return 2
    if name in ('CanopyBed','Bed','Screen') and z>.55 and r>.34:
        return 4
    return 0


def unwrap(mesh, name, tints):
    uv = mesh.uv_layers.new(name='Brush')
    coords = np.empty((len(mesh.vertices),3),dtype='f')
    mesh.vertices.foreach_get('co',coords.ravel())
    loops = np.empty(len(mesh.loops),dtype=np.int32)
    mesh.loops.foreach_get('vertex_index', loops)
    starts = np.empty(len(mesh.polygons),dtype=np.int32)
    mesh.polygons.foreach_get('loop_start',starts)
    normals = np.empty((len(starts),3),dtype='f')
    mesh.polygons.foreach_get('normal', normals.ravel())
    axis = np.argmax(np.abs(normals),axis=1)
    faces = np.repeat(np.arange(len(starts)), np.diff(np.append(starts,len(loops))))
    points = coords[loops]
    proj = np.where(axis[faces,None]==0,points[:,[1,2]],points[:,[0,2]])
    proj[:,1] = np.where(axis[faces]==2,points[:,1],proj[:,1])
    lo = np.minimum.reduceat(proj,starts,axis=0)
    hi = np.maximum.reduceat(proj,starts,axis=0)
    mat = np.array([swatch(name,tints[i][:3], coords[i,2]) for i in loops[starts]])
    vertical = ((hi-lo)[:,1] > 1.6*(hi-lo)[:,0]) & (mat==0)
    proj[vertical[faces]] = proj[vertical[faces],::-1]
    lo[vertical],hi[vertical] = lo[vertical,::-1],hi[vertical,::-1]
    # Fit long faces once, keep adjacent small facets in the same projection.
    scale = np.maximum(hi-lo, np.array([1.85,1.28]))
    mid = (hi+lo)*.5
    origin = np.floor(mid/scale)*scale
    origin = np.minimum(lo,np.maximum(origin,hi-scale))
    island = (proj-origin[faces])/scale[faces]
    offset = np.stack([mat%3,mat//3],axis=1)
    uv.data.foreach_set('uv', ((offset[faces]+.021+.958*island)/3).astype('f').ravel())
