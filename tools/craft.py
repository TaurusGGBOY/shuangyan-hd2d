"""Shared Blender geometry and original palette for the riverside and modular sets."""
from pathlib import Path
from math import sin, cos, pi, sqrt
import random
import bpy, bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(20261222)
r, pick = random.uniform, random.choice

wood, dark, red, gilt, plaster = '743420', '392120', '943527', 'd49b49', 'e9d6b2'
jade = ['1a3441', '22444e', '34636b', '305561', '498083']
stone = ['a6a592', '8a8b7b', 'bbb6a0', '939486', 'c1bca6']
tile = ['202f37', '263e4a', '304758', '25373d', '45616b']
gold = ['753f16', 'a75a17', 'cb771e', 'f1a72a', 'ffce4e']
green = ['132f31', '1a4738', '426338', '789049', 'b3b76a']
maple = ['602e23', '8d3324', 'ba4825', 'e26a2e', 'ff9654']
pine_pal = ['122f33', '1d473c', '356040', '698146', 'a4ad5b']

import brocade
mat = brocade.material()

# Coordinates are authored in metres, Y up, then transformed to Blender Z up.
def pt(p):
    return (p[0], -p[2], p[1])

def colour(c):
    if isinstance(c, tuple):
        return c if len(c) == 4 else c + (1.0,)
    return tuple((int(c[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1.0,)

def shade_col(c, factor):
    col = colour(c)
    return (
        max(0.0, min(1.0, col[0] * factor)),
        max(0.0, min(1.0, col[1] * factor)),
        max(0.0, min(1.0, col[2] * factor)),
        1.0,
    )

def is_emissive_lin(col):
    # Matches surface.gdshader lantern/ember glow mask: r in [0.75..0.94], g < 0.62, b < 0.35
    return col[0] >= 0.72 and col[1] <= 0.60 and col[2] <= 0.33

verts, faces, tints, emissive_flags = [], [], [], []

def add(points, polys, c, emissive=False):
    offset = len(verts)
    col = colour(c)
    em = emissive or is_emissive_lin(col)
    verts.extend(pt(v) for v in points)
    faces.extend(tuple(i + offset for i in f) for f in polys)
    tints.extend([col] * len(points))
    emissive_flags.extend([em] * len(points))

def add_colored(points, polys, cols, emissive=False):
    offset = len(verts)
    verts.extend(pt(v) for v in points)
    faces.extend(tuple(i + offset for i in f) for f in polys)
    for c in cols:
        col = colour(c)
        tints.append(col)
        emissive_flags.append(emissive or is_emissive_lin(col))

def _bake_vertex_shading(mesh, bm, ao_strength=0.16, height_grad=True, smooth_angle=0.0):
    """Apply subtle hemisphere + height-gradient + concavity crevice AO to non-emissive verts."""
    if not len(bm.verts):
        return [colour('ffffff')] * 0
    zs = [v.co.z for v in bm.verts]  # Blender Z is Y-up in game
    zmin, zmax = min(zs), max(zs)
    span = max(0.08, zmax - zmin)
    # Build per-vertex shading factor
    out = []
    for i, v in enumerate(bm.verts):
        col = tints[i]
        if emissive_flags[i]:
            out.append(col)
            continue
        # Normal hemisphere bounce (Blender Z-up)
        nz = v.normal.z
        hemi = 0.94 + 0.11 * max(-1.0, min(1.0, nz))
        # Subtle height gradient (grounded darkening near base, gentle sunlit lift upward)
        if height_grad and span > 0.28:
            t = max(0.0, min(1.0, (v.co.z - zmin) / span))
            hg = (1.0 - ao_strength * 0.85) + (ao_strength * 1.15) * (t ** 0.72)
        else:
            hg = 1.0
        # Crevice AO from adjacent face angles (concave edges darken slightly)
        concav = 0.0
        cnt = 0
        for e in v.link_edges:
            if len(e.link_faces) == 2:
                f0, f1 = e.link_faces[0], e.link_faces[1]
                # Measure if edge is concave relative to vertex-to-face-center
                ang = f0.normal.angle(f1.normal, 0.0)
                if ang > 0.2:
                    mid = (f0.calc_center_median() + f1.calc_center_median()) * 0.5 - v.co
                    navg = (f0.normal + f1.normal)
                    if navg.length > 1e-4 and mid.dot(navg) > 0.0:
                        concav += min(1.0, ang / 1.57)
                cnt += 1
        ao = 1.0 - (ao_strength * 0.65 * (concav / max(1, cnt))) if cnt else 1.0
        # Tiny deterministic painted variation based on position
        p = v.co
        jit = 0.975 + 0.05 * ((sin(p.x * 9.3 + p.y * 7.1 + p.z * 5.7) * 0.5) + 0.5)
        f = max(0.62, min(1.16, hemi * hg * ao * jit))
        out.append((
            min(1.0, col[0] * f),
            min(1.0, col[1] * f),
            min(1.0, col[2] * f),
            1.0,
        ))
    return out

def finish(name, bevel=0, ao_strength=0.16, height_grad=True, smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    shaded = _bake_vertex_shading(mesh, bm, ao_strength=ao_strength, height_grad=height_grad)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if e.is_manifold:
            e.smooth = e.calc_face_angle() < (.97 if smooth else .74)
    bm.to_mesh(mesh)
    bm.free()
    colors = mesh.color_attributes.new(name='Tint', type='FLOAT_COLOR', domain='POINT')
    if len(shaded) == len(mesh.vertices):
        colors.data.foreach_set('color', [v for col in shaded for v in col])
    else:
        colors.data.foreach_set('color', [v for col in tints for v in col])
    mesh.color_attributes.active_color = colors
    brocade.unwrap(mesh, name, tints)
    mesh.materials.append(mat)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    if name in ('Pool','Beam','Seat','Railing','Planks','Paving','Steps','GraniteStair',
                'Deck','Chest','Plinth','Altar','Counter','Window','Cabinet','Stele','Fence',
                'Bed','CanopyBed','Headstone','OpenDoor','Screen','Plaque','Slate','Banner','Trail',
                'TeaTable','Baluster','WineRack','Valance','Enclosure','Pier','Marker'):
        bevel = bevel or .006
    if bevel:
        edge = ob.modifiers.new('Soft edges', 'BEVEL')
        edge.width = bevel
        edge.segments = 2
        edge.use_clamp_overlap = True
        edge.harden_normals = False
    ob.modifiers.new("Tangent space triangles", "TRIANGULATE")
    verts.clear(); faces.clear(); tints.clear(); emissive_flags.clear()
    return ob

# ---------- Core Primitives ----------

def solid(lo, hi, c, cap_lo=True, cap_hi=True, emissive=False):
    n = len(lo)
    polys = [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    if cap_lo and n >= 3:
        polys.append(tuple(reversed(range(n))))
    if cap_hi and n >= 3:
        polys.append(tuple(range(n, n * 2)))
    add(list(lo) + list(hi), polys, c, emissive=emissive)

def box(x, y, z, w, h, d, c, emissive=False):
    def side(yy):
        return [(x + a * w / 2, yy, z + b * d / 2) for a, b in [(-1, -1), (-1, 1), (1, 1), (1, -1)]]
    solid(side(y - h / 2), side(y + h / 2), c, emissive=emissive)

def cbox(x, y, z, w, h, d, c, ch=0.018, emissive=False):
    """Chamfered box with exact outer bounds (w, h, d) and crisp edge bevels."""
    cx = min(ch, abs(w) * 0.24)
    cz = min(ch, abs(d) * 0.24)
    cy = min(ch, abs(h) * 0.28)
    if cx < 1e-4 or cy < 1e-4 or cz < 1e-4:
        return box(x, y, z, w, h, d, c, emissive=emissive)
    hw, hh, hd = w * 0.5, h * 0.5, d * 0.5
    def oct_ring(yy, rw, rd, c_off):
        return [
            (x - rw + c_off, yy, z - rd),
            (x - rw, yy, z - rd + c_off),
            (x - rw, yy, z + rd - c_off),
            (x - rw + c_off, yy, z + rd),
            (x + rw - c_off, yy, z + rd),
            (x + rw, yy, z + rd - c_off),
            (x + rw, yy, z - rd + c_off),
            (x + rw - c_off, yy, z - rd),
        ]
    c_mid = min(cx, cz)
    c_cap = c_mid * 0.85
    rings = [
        oct_ring(y - hh, max(1e-4, hw - cx), max(1e-4, hd - cz), c_cap),
        oct_ring(y - hh + cy, hw, hd, c_mid),
        oct_ring(y + hh - cy, hw, hd, c_mid),
        oct_ring(y + hh, max(1e-4, hw - cx), max(1e-4, hd - cz), c_cap),
    ]
    pts = []
    for rg in rings:
        pts.extend(rg)
    n = 8
    polys = [tuple(reversed(range(n))), tuple(range(3 * n, 4 * n))]
    for r_i in range(3):
        a0 = r_i * n
        a1 = (r_i + 1) * n
        for i in range(n):
            ni = (i + 1) % n
            polys.append((a0 + i, a0 + ni, a1 + ni, a1 + i))
    add(pts, polys, c, emissive=emissive)

def pole(a, b, radius, c, n=12, tip=None, cap_lo=True, cap_hi=True, emissive=False):
    n += max(2,n//3)
    va, vb = Vector(a), Vector(b)
    diff = vb - va
    if diff.length < 1e-6:
        return
    axis = diff.normalized()
    u = axis.cross(Vector((0, 1, 0) if abs(axis.y) < .98 else (1, 0, 0))).normalized()
    v = axis.cross(u)
    def ring(o, size):
        s = max(1e-4, size)
        return [tuple(o + (u * cos(i * 2 * pi / n) + v * sin(i * 2 * pi / n)) * s) for i in range(n)]
    solid(ring(va, radius), ring(vb, tip if tip is not None else radius), c, cap_lo=cap_lo, cap_hi=cap_hi, emissive=emissive)

def post(x, z, y, h, rad, c, n=12, tip=None, emissive=False):
    pole((x, y, z), (x, y + h, z), rad, c, n=n, tip=tip, emissive=emissive)

def lathe(x, y, z, profile, c, n=16, cap_lo=True, cap_hi=True, sx=1.0, sz=1.0, wobble=0.0, lobes=0, lobe_amp=0.0, emissive=False):
    """Smooth revolved solid from list of (height, radius) pairs."""
    n += n//2
    pts = []
    for k, (yy, rad) in enumerate(profile):
        for i in range(n):
            ang = i * 2 * pi / n
            rmod = max(1e-4, rad * (1.0 + (lobe_amp * cos(ang * lobes) if lobes else 0.0)))
            if wobble:
                rmod *= (1.0 + wobble * sin(ang * 3 + k * 1.1))
            pts.append((x + cos(ang) * rmod * sx, y + yy, z + sin(ang) * rmod * sz))
    polys = []
    m = len(profile)
    for k in range(m - 1):
        a0, a1 = k * n, (k + 1) * n
        for i in range(n):
            ni = (i + 1) % n
            polys.append((a0 + i, a0 + ni, a1 + ni, a1 + i))
    if cap_lo and profile[0][1] > 1e-4:
        polys.append(tuple(reversed(range(n))))
    if cap_hi and profile[-1][1] > 1e-4:
        polys.append(tuple(range((m - 1) * n, m * n)))
    add(pts, polys, c, emissive=emissive)

def lathe_bands(x, y, z, bands, n=16, sx=1.0, sz=1.0, emissive=False):
    """Stacked [(h, r0, r1, c), ...] merging consecutive matching colors into smooth continuous lathes."""
    if not bands:
        return
    cur_y = y
    i = 0
    while i < len(bands):
        h, r0, r1, col = bands[i]
        profile = [(cur_y - y, r0), (cur_y + h - y, r1)]
        end_y = cur_y + h
        j = i + 1
        while j < len(bands):
            hj, r0j, r1j, colj = bands[j]
            if colj == col and abs(r0j - profile[-1][1]) < 0.008:
                end_y += hj
                profile.append((end_y - y, r1j))
                j += 1
            else:
                break
        lathe(x, y, z, profile, col, n=n, sx=sx, sz=sz, emissive=emissive)
        cur_y = end_y
        i = j

def sweep(points, radii, c, n=10, cap=True, emissive=False):
    """Sweep a circular/tapered cross-section along a 3D polyline with parallel transport."""
    if n >= 6:
        n += n//3
    vecs = [Vector(p) for p in points]
    if len(vecs) >= 3 and isinstance(radii, (list, tuple)) and n >= 9:
        # Chaikin corner cutting for the sweep centreline, preserving end caps.
        seq = [(vecs[0],radii[0])]
        for j in range(len(vecs)-1):
            for t in (.25,.75):
                seq.append((vecs[j].lerp(vecs[j+1],t),radii[j]*(1-t)+radii[j+1]*t))
        seq.append((vecs[-1],radii[-1]))
        vecs,radii = zip(*seq)
    if len(vecs) < 2:
        return
    t0 = (vecs[1] - vecs[0]).normalized()
    up = Vector((0, 1, 0)) if abs(t0.y) < 0.92 else Vector((1, 0, 0))
    u = t0.cross(up).normalized()
    v = t0.cross(u).normalized()
    t_prev = t0
    pts = []
    for idx, p in enumerate(vecs):
        if idx == 0:
            t = t0
        elif idx == len(vecs) - 1:
            t = (vecs[-1] - vecs[-2]).normalized()
        else:
            d = (vecs[idx + 1] - vecs[idx - 1])
            t = d.normalized() if d.length > 1e-6 else t_prev
        if idx > 0:
            rot = t_prev.rotation_difference(t)
            u = (rot @ u).normalized()
            v = t.cross(u).normalized()
        t_prev = t
        rad = max(1e-4, radii[idx] if isinstance(radii, (list, tuple)) else radii)
        for i in range(n):
            ang = i * 2 * pi / n
            pts.append(tuple(p + (u * cos(ang) + v * sin(ang)) * rad))
    polys = []
    m = len(vecs)
    for k in range(m - 1):
        a0, a1 = k * n, (k + 1) * n
        for i in range(n):
            ni = (i + 1) % n
            polys.append((a0 + i, a0 + ni, a1 + ni, a1 + i))
    if cap:
        polys.append(tuple(reversed(range(n))))
        polys.append(tuple(range((m - 1) * n, m * n)))
    add(pts, polys, c, emissive=emissive)

def petal_ring(x, y, z, count, r_in, r_out, h, c, width=0.32, flip=False, emissive=False):
    """Sculpted ring of 3D lotus petals."""
    sgn = -1.0 if flip else 1.0
    for i in range(count):
        ang = i * 2 * pi / count
        ca, sa = cos(ang), sin(ang)
        tx, tz = -sa, ca
        hw = r_in * width
        hw2 = (r_in + r_out) * 0.45 * width * 0.92
        p0 = (x + ca * r_in + tx * hw, y, z + sa * r_in + tz * hw)
        p1 = (x + ca * r_in - tx * hw, y, z + sa * r_in - tz * hw)
        rm = (r_in + r_out) * 0.56
        p2 = (x + ca * rm - tx * hw2, y + sgn * h * 0.58, z + sa * rm - tz * hw2)
        p3 = (x + ca * rm + tx * hw2, y + sgn * h * 0.58, z + sa * rm + tz * hw2)
        tip = (x + ca * r_out, y + sgn * h, z + sa * r_out)
        # Thickness back-offset toward center
        off = (-ca * 0.024, sgn * 0.014, -sa * 0.024)
        def shift(q): return (q[0] + off[0], q[1] + off[1], q[2] + off[2])
        pts = [p0, p1, p2, p3, tip, shift(p0), shift(p1), shift(p2), shift(p3)]
        polys = [
            (0, 1, 2, 3), (3, 2, 4),
            (5, 8, 7, 6), (8, 4, 7),
            (0, 3, 8, 5), (1, 6, 7, 2),
            (3, 4, 8), (2, 7, 4),
            (0, 5, 6, 1),
        ]
        add(pts, polys, c, emissive=emissive)

def bracket_set(x, y, z, s=1.0, c_base=wood, c_arm=red, c_cap=gilt, c_top='26594e', along_z=True):
    """Multi-tier dougong (斗拱) bracket cluster supporting overhanging eaves."""
    # Lower seat block (坐斗)
    cbox(x, y, z, 0.24 * s, 0.10 * s, 0.24 * s, c_cap, 0.01 * s)
    # Cross bow arms (拱)
    cbox(x, y + 0.09 * s, z, 0.52 * s, 0.09 * s, 0.16 * s, c_arm, 0.01 * s)
    if along_z:
        cbox(x, y + 0.09 * s, z, 0.16 * s, 0.09 * s, 0.52 * s, c_arm, 0.01 * s)
        # Cantilevered ang (昂) projecting forward
        sweep([
            (x, y + 0.06 * s, z - 0.16 * s),
            (x, y + 0.12 * s, z + 0.14 * s),
            (x, y + 0.18 * s, z + 0.36 * s),
        ], [0.055 * s, 0.058 * s, 0.038 * s], c_cap, n=6)
    # Upper tier cap & spread
    cbox(x, y + 0.20 * s, z, 0.64 * s, 0.10 * s, 0.62 * s if along_z else 0.26 * s, c_top, 0.012 * s)
    for dx in (-0.24 * s, 0.0, 0.24 * s):
        cbox(x + dx, y + 0.28 * s, z + (0.14 * s if along_z else 0), 0.12 * s, 0.08 * s, 0.12 * s, c_cap, 0.008 * s)

# ---------- Architectural Builders ----------

def lantern(x, y, z, s=1):
    """Smooth 16-sided ribbed silk lantern with brass crown, lotus base & tassel."""
    # Hanging iron rod + ring
    post(x, z, y + 0.29 * s, 0.28 * s, 0.016 * s, dark, n=8)
    lathe(x, y, z, [
        (0.27 * s, 0.045 * s), (0.31 * s, 0.055 * s), (0.34 * s, 0.028 * s),
    ], gilt, n=12)
    # Upper ornate brass crown
    lathe(x, y, z, [
        (0.21 * s, 0.105 * s), (0.245 * s, 0.118 * s), (0.275 * s, 0.072 * s),
    ], gilt, n=14)
    # Smooth ribbed silk globe (emissive warm orange-red matching surface.gdshader)
    globe = [
        (-0.205 * s, 0.105 * s),
        (-0.175 * s, 0.172 * s),
        (-0.115 * s, 0.212 * s),
        (-0.04 * s, 0.226 * s),
        (0.04 * s, 0.226 * s),
        (0.115 * s, 0.212 * s),
        (0.175 * s, 0.172 * s),
        (0.205 * s, 0.105 * s),
    ]
    lathe(x, y, z, globe, 'ff5c22', n=16, lobes=8, lobe_amp=0.032, emissive=True)
    # Warm golden waist bands (still inside emissive range)
    for yy, rad in [(-0.10 * s, 0.218 * s), (0.0, 0.233 * s), (0.10 * s, 0.218 * s)]:
        lathe(x, y, z, [(yy - 0.012 * s, rad), (yy + 0.012 * s, rad)], 'ff8e26', n=16, cap_lo=False, cap_hi=False, emissive=True)
    # Lower brass lotus collar
    lathe(x, y, z, [
        (-0.265 * s, 0.068 * s), (-0.235 * s, 0.114 * s), (-0.205 * s, 0.102 * s),
    ], gilt, n=14)
    # Braided crimson tassel with gold bead
    lathe(x, y, z, [(-0.30 * s, 0.028 * s), (-0.265 * s, 0.034 * s)], gilt, n=10)
    lathe(x, y, z, [(-0.46 * s, 0.032 * s), (-0.37 * s, 0.024 * s), (-0.30 * s, 0.016 * s)], red, n=10)

def roof(x, y, z, w, d, h, shade=tile, ridge_gold=False):
    """Sweeping concave flying-eave hip roof with continuous curved barrel tiles, wadang medallions & chiwen finials."""
    def pos(u, v):
        # Tapered hip toward ridge + true concave catenary slope + graceful upturned flying corners
        hip = 0.75 + 0.25 * abs(v)
        sag = (1.0 - abs(v)) ** 1.82
        wing = (abs(u) ** 4.3) * (0.14 + 0.42 * v * v)
        return (x + w * 0.5 * u * hip, y + h * sag + wing, z + v * d * 0.5)
    def low(a, val):
        return (a[0], a[1] - val, a[2])

    segs_u = max(8, min(28, round(w * 4.4)))
    segs_v = min(16,max(7,round(d*2.6)))
    thick = 0.115
    for side in (-1, 1):
        # Build main roof slab per tile column so colors subtly vary
        for i in range(segs_u):
            u0 = i * 2 / segs_u - 1
            u1 = (i + 1) * 2 / segs_u - 1
            tcol = pick(shade)
            rib_col = shade[2] if i % 2 else shade[-1]
            pts_rib = []
            rads_rib = []
            for j in range(segs_v + 1):
                vv = side * j / segs_v
                pts_rib.append(pos(u0, vv))
                rads_rib.append(.039+.006*(j%2))
                if j < segs_v:
                    vn = side * (j + 1) / segs_v
                    q = [pos(u0, vv), pos(u0, vn), pos(u1, vn), pos(u1, vv)]
                    # Overlapping courses. A narrow return below each nose catches shadow.
                    lip = .021 + .004*sin(i*3+j*1.75)
                    top = [q[0],low(q[1],-lip),low(q[2],-lip),q[3]]
                    solid([low(p, thick) for p in q], top,
                          shade_col(tcol,.82+.11*cos(i*.74+j*.83)))
                    pole(low(q[1],-.012),low(q[2],-.012),.009,shade[0],5)
            # Continuous curved barrel tile (筒瓦)
            sweep(pts_rib, rads_rib, rib_col, n=10)
            # Final right-edge barge rib
            if i == segs_u - 1:
                pts_e = [pos(u1, side * j / segs_v) for j in range(segs_v + 1)]
                sweep(pts_e, [0.068] * (segs_v + 1), shade[-1], n=6)
            # Crimson fascia lip & circular 瓦当 (wadang) eave medallion
            e0, e1 = pos(u0, side), pos(u1, side)
            pole(low(e0, thick), low(e1, thick), .065, dark, 8)
            pole(low(e0, thick+.066), low(e1, thick+.066), .025, red, 8)
            if i%2 == 0:
                pole(low(e0,thick+.043),low(pos(u0,side*.78),.14),.048,wood,8)
            pole(
                (e0[0], e0[1] - 0.01, e0[2]),
                (e0[0], e0[1] - 0.01, e0[2] + side * 0.068),
                0.062, gilt if (ridge_gold and i % 4 == 0) else shade[-1], n=10,
            )
        # Sweeping corner flying hip ridges (戗脊) with upturned tail
        for su in (-1, 1):
            hip_pts = [pos(su, side * j / segs_v) for j in range(segs_v + 1)]
            tip = hip_pts[-1]
            hip_pts.append((tip[0] + su * 0.16, tip[1] + 0.19, tip[2] + side * 0.14))
            sweep(hip_pts, [0.072 - 0.004 * k for k in range(len(hip_pts) - 1)] + [0.028], gilt if ridge_gold else shade[1], n=8)

    # Sculpted main ridge beam (正脊) + subtle central pearl finial
    ridge_col = gilt if ridge_gold else shade[1]
    ridge_pts = [pos(i / 10 - 1, 0) for i in range(21)]
    sweep(ridge_pts, [0.108] * len(ridge_pts), shade[0], n=8)
    sweep([(p[0], p[1] + 0.085, p[2]) for p in ridge_pts], [0.074] * len(ridge_pts), ridge_col, n=8)
    # Upturned chiwen (鸱吻) dragon-tail ridge finials
    for side in (-1, 1):
        a = pos(side, 0)
        chiwen = [
            (a[0], a[1] + 0.02, z),
            (a[0] + side * 0.10, a[1] + 0.16, z),
            (a[0] + side * 0.21, a[1] + 0.34, z),
            (a[0] + side * 0.16, a[1] + 0.45, z),
        ]
        sweep(chiwen, [0.11, 0.095, 0.068, 0.032], gilt if ridge_gold else shade[-1], n=8)
    if ridge_gold:
        lathe(x, pos(0, 0)[1] + 0.09, z, [
            (0.0, 0.11), (0.09, 0.15), (0.19, 0.12), (0.28, 0.06), (0.39, 0.015),
        ], gilt, n=12)

def lattice(x, y, z, w, h, c_frame=wood, c_paper='cc9c61'):
    """Recessed warm rice-paper window with authentic 回字纹 fretwork mullions."""
    # Recessed translucent paper backing
    box(x, y, z, w, h, 0.06, c_paper)
    # Chamfered outer frame
    fw = 0.056
    cbox(x, y + h * 0.5, z + 0.045, w + fw * 1.4, fw, 0.08, c_frame, 0.01)
    cbox(x, y - h * 0.5, z + 0.045, w + fw * 1.4, fw * 1.15, 0.095, c_frame, 0.01)
    for sx in (-1, 1):
        cbox(x + sx * w * 0.5, y, z + 0.045, fw, h + fw, 0.08, c_frame, 0.01)
    # Inner mullions — vertical bars
    nx = max(3, min(7, round(w * 3.8)))
    for i in range(1, nx):
        xx = x + w * (i / nx - 0.5)
        box(xx, y, z + 0.045, 0.028, h, 0.045, dark)
    # Horizontal transoms
    for v in (-0.31, 0.0, 0.31):
        box(x, y + v * h, z + 0.048, w, 0.032, 0.048, c_frame)
    # 回字纹 corner fret inlays
    if w >= 0.55 and h >= 0.65:
        for sx in (-1, 1):
            for sy in (-1, 1):
                cx_ = x + sx * (w * 0.34)
                cy_ = y + sy * (h * 0.39)
                bw, bh = min(0.16, w * 0.18), min(0.14, h * 0.12)
                for dy in (-bh * 0.5, bh * 0.5):
                    box(cx_, cy_ + dy, z + 0.052, bw, 0.022, 0.03, c_frame)
                for dx in (-bw * 0.5, bw * 0.5):
                    box(cx_ + dx, cy_, z + 0.052, 0.022, bh, 0.03, c_frame)

def house(x, z, w, upper, shade):
    """Multi-stepped wuxia timber inn / farmhouse with flying eaves, dougong brackets, paneled doors & lanterns."""
    # Multi-stepped chamfered stone plinth
    for i in range(3):
        cbox(x, 0.055 + i * 0.104, z + 0.35 - i * 0.13, w + 0.4 - i * 0.1, 0.11, 4.5 - i * 0.27, pick(stone), 0.016)
    # Main plastered core wall
    box(x, 1.48, z, w, 2.36, 3.6, plaster)
    # Base moisture stone wainscot + upper tie beam trims
    for yy in (0.39, 0.66, 2.27, 2.54):
        cbox(x, yy, z + 1.91, w + 0.16, 0.115, 0.18, dark if yy in (0.39, 2.27) else wood, 0.012)
    # Corner & flanking pillars with carved stone drum bases and gilt neck collars
    for i in range(2):
        for f in (-1, 1):
            xx = x + f * (w / 2 - 0.1 - i * 0.2)
            lathe(xx, 0.31, z + 1.83, [(0, 0.125), (0.06, 0.145), (0.14, 0.11)], stone[2], n=10)
            cbox(xx, 1.46, z + 1.83, 0.135, 2.32, 0.165, red if i == 0 else dark, 0.018)
            if i == 0:
                cbox(xx, 2.40, z + 1.86, 0.18, 0.08, 0.20, gilt, 0.01)
    # Flanking ornate lattice windows, door jambs & glowing lanterns
    for f in (-1, 1):
        xx = x + f * (w * 0.25 + 0.38)
        lattice(xx, 1.48, z + 1.81, max(0.5, w / 2 - 1.6), 1.36)
        for side in (-1, 1):
            dx = x + side * 1.02
            lathe(dx, 0.31, z + 1.88, [(0, 0.14), (0.08, 0.16), (0.16, 0.12)], stone[1], n=10)
            cbox(dx, 1.50, z + 1.88, 0.19, 2.32, 0.21, wood, 0.018)
            # Carved 雀替 brace under door lintel
            if side == f:
                sweep([
                    (dx, 2.24, z + 1.92),
                    (dx - side * 0.18, 2.40, z + 1.92),
                    (dx - side * 0.34, 2.48, z + 1.92),
                ], [0.055, 0.05, 0.036], gilt, n=6)
        lantern(x + f * (w / 2 - 0.65), 2.05, z + 2.18)
    # Ornate paneled double doors with brass knockers & stud grids
    for i in range(12):
        box(x + (i - 5.5) * 0.15, 1.22, z + 1.83, 0.143, 1.84, 0.10, pick([wood, '643021', '562822']))
    for f in (-1, 1):
        # Door panel recessed frame
        for yy in (0.62, 1.80):
            cbox(x + f * 0.44, yy, z + 1.89, 0.64, 0.055, 0.04, dark, 0.006)
        # Brass door knocker ring & boss
        lathe(x + f * 0.16, 1.22, z + 1.92, [(0, 0.058), (0.05, 0.068), (0.08, 0.045)], gilt, n=10)
        # Gold door studs
        for row_y in (0.72, 1.00, 1.48, 1.72):
            for col_x in (0.30, 0.56):
                pole((x + f * col_x, row_y, z + 1.88), (x + f * col_x, row_y, z + 1.925), 0.022, gilt, n=8)
    # Eave purlin corbels / carved rafter tails
    for i in range(11):
        xx = x + w * (i / 10 - 0.5)
        cbox(xx, 2.48, z + 2.04, 0.115, 0.15, 0.72, red, 0.012)
        cbox(xx, 2.50, z + 2.39, 0.10, 0.10, 0.07, gilt, 0.01)
    # Framed lacquered sign plaque
    cbox(x, 2.19, z + 2.11, 2.02, 0.52, 0.15, gilt, 0.018)
    cbox(x, 2.19, z + 2.14, 1.94, 0.44, 0.14, '2d2424', 0.01)
    if upper:
        box(x, 3.49, z, w - 0.85, 1.82, 3.27, plaster)
        for i in range(3):
            lattice(x + (i - 1) * (w - 0.85) / 3, 3.72, z + 1.65, (w - 1.45) / 3, 1.16)
        # Carved upper balcony balustrade with turned balusters
        bal_count = 15
        for i in range(bal_count):
            bx = x + (w - 0.5) * (i / (bal_count - 1) - 0.5)
            lathe(bx, 2.86, z + 2.06, [(0, 0.036), (0.16, 0.026), (0.36, 0.038), (0.55, 0.026), (0.64, 0.042)], red, n=8)
        for yy in (2.97, 3.46):
            cbox(x, yy, z + 2.06, w - 0.35, 0.088, 0.115, wood, 0.012)
        for f in (-1, 1):
            cbox(x + f * (w / 2 - 0.32), 3.62, z + 1.98, 0.17, 1.82, 0.16, wood, 0.018)
            lantern(x + f * (w / 2 - 0.7), 3.91, z + 2.24, 0.76)
        cbox(x, 2.80, z, w + 0.2, 0.16, 4.4, dark, 0.015)
        roof(x, 2.64, z, w + 1.2, 5.16, 0.49, shade)
    roof(x, 4.5 if upper else 2.69, z, w + 1.22, 5.26, 1.31, shade)

def gate(x, z):
    """Ceremonial archway with lotus drum plinths, dougong brackets, plaque & sweeping roof.
    NOTE: fixes the legacy Y/Z coordinate swap on hanging lanterns so they hang cleanly beneath the eaves.
    """
    for f in (-1, 1):
        for s in (-1, 1):
            xx, zz = x + 1.7 * s, z + f * 0.69
            # Layered chamfered lotus stone drum plinth
            cbox(xx, 0.22, zz, 0.50, 0.44, 0.50, '8e927f', 0.025)
            cbox(xx, 0.48, zz, 0.56, 0.11, 0.56, 'b8b49c', 0.02)
            lathe(xx, 0.53, zz, [(0, 0.24), (0.09, 0.25), (0.16, 0.18)], 'c6c2a8', n=12)
            # Bold tapered vermilion column with gilt collar
            pole((xx, 0.68, zz), (xx, 3.28, zz), 0.175, red, n=14, tip=0.158)
            lathe(xx, 2.62, zz, [(0, 0.182), (0.08, 0.194), (0.15, 0.182)], gilt, n=14)
            # Multi-tier dougong bracket cap
            bracket_set(xx, 2.82, zz, s=0.92, c_arm=wood, c_cap=gilt, c_top=red, along_z=True)
            # Carved corner 雀替 brace
            sweep([
                (xx, 2.38, zz),
                (xx - s * 0.24, 2.60, zz),
                (xx - s * 0.42, 2.69, zz),
            ], [0.06, 0.052, 0.036], gilt, n=6)
            # Properly positioned hanging silk lantern under beam (y=2.19, z=z+f*0.91)
            lantern(x + s * 1.31, 2.19, z + f * 0.91, 0.92)
        for yy in (2.70, 3.03):
            cbox(x, yy, z + f * 0.71, 4.46, 0.19, 0.24, red, 0.018)
        # Ornate gilded plaque frame
        cbox(x, 2.82, z + f * 0.87, 1.76, 0.58, 0.15, gilt, 0.018)
        cbox(x, 2.82, z + f * 0.89, 1.66, 0.50, 0.14, '243138', 0.01)
    roof(x, 3.3, z, 5.72, 3.34, 1.02, ridge_gold=True)

def bridge(center=4):
    """Humpback moon bridge with tapered stone voussoir arch, stepped deck & lotus-bud balustrade posts."""
    def high(t): return 0.94 * (1 - t * t)
    def arch(t): return 0.49 - 1.94 * t * t
    segs = 40
    for i in range(segs):
        a, b = i / (segs / 2) - 1, (i + 1) / (segs / 2) - 1
        def span(lateral, depth, lower, upper, c):
            def end(t):
                return [(center + t * 3.36, fun(t), lateral + side * depth / 2) for side, fun in
                        [(-1, lower), (1, lower), (1, upper), (-1, upper)]]
            solid(end(a), end(b), c)
        # Core arch body
        span(0, 2.88, arch, lambda t: high(t) - 0.13, pick(stone[:3]))
        # Stepped dressed flagstones across deck
        for j in range(4):
            span((j - 1.5) * 0.78, 0.76, lambda t: high(t) - 0.15, high, pick(stone))
        for f in (-1, 1):
            # Proud stone voussoir arch wedge blocks
            vc = stone[3] if i % 2 else stone[2]
            span(f * 1.44, 0.21 if i % 2 else 0.18, lambda t: arch(t) - 0.04, lambda t: arch(t) + 0.26, vc)
            # Lower plinth & top chamfered handrail
            for y_off, hh in ((0.09, 0.072), (0.54, 0.068)):
                span(f * 1.43, 0.185, lambda t: high(t) + y_off - hh, lambda t: high(t) + y_off + hh, pick(stone))
            # Recessed side panel balusters
            if i % 2 == 0:
                bx = center + 3.36 * (a + b) * 0.5
                by = high((a + b) * 0.5)
                cbox(bx, by + 0.31, f * 1.43, 0.10, 0.44, 0.115, '85897b', 0.012)
            else:
                bx = center + 3.36 * (a + b) * 0.5
                by = high((a + b) * 0.5)
                cbox(bx, by + 0.31, f * 1.43, 0.22, 0.24, 0.065, 'a09f8d', 0.01)
    # Sculpted stone main posts with chamfered caps & lotus-bud finials
    for f in (-1, 1):
        for i in range(7):
            t = i / 3 - 1
            x, y = center + 3.36 * t, high(t)
            cbox(x, y + 0.35, f * 1.43, 0.21, 0.78, 0.225, 'a8a897', 0.02)
            cbox(x, y + 0.72, f * 1.43, 0.275, 0.095, 0.285, 'c9c7af', 0.018)
            lathe(x, y + 0.76, f * 1.43, [
                (0.0, 0.095), (0.04, 0.125), (0.095, 0.105), (0.145, 0.055), (0.175, 0.015),
            ], 'bcb9a2', n=12)
    return finish('MoonBridge', 0.008)

def stall(x, z, c):
    """Draped cloth market stall with chamfered counter, rope lashings, woven baskets & fruit mounds."""
    for f in (-1, 1):
        for t in (-1, 1):
            px, pz = x + f * 1.19, z + t * 0.47
            post(px, pz, 0.02, 1.95, 0.048, wood, n=10)
            # Rope lashing collars
            for ry in (0.56, 1.82):
                lathe(px, ry, pz, [(0, 0.062), (0.05, 0.062)], 'c19154', n=10)
        cbox(x, 0.49, z + f * 0.50, 2.58, 0.20, 0.09, wood, 0.012)
    # Chamfered slat counter + sagging striped cloth awning + scalloped valance
    for j in range(13):
        a = x + (j - 6) * 0.20
        cbox(a, 0.62, z, 0.193, 0.083, 1.18, pick([wood, 'aa6941']), 0.008)
    # A cloth panel runs continuously over the pole and down to the hem.
    def canopy(u, t):
        sag = .119*(1-u*u)
        flutter = .017*cos(u*32+t*1.4) + .009*sin(u*21-t*2)
        if t<=1:
            return (x+1.34*u,2.27-.32*t-.067*sin(pi*t)-sag+flutter,z-.72+1.51*t)
        f = (t-1)*5
        return (x+1.34*u,1.95-sag+flutter-f*(.22+.047*cos(5*pi*u)),z+.79+flutter*f*1.83)
    rows = [j/12 for j in range(13)]+[1.05,1.08,1.15,1.17,1.2]
    for i in range(50):
        u,v = i/25-1,(i+1)/25-1
        for j in range(len(rows)-1):
            t,b = rows[j:j+2]
            patch = [canopy(u,t),canopy(v,t),canopy(v,b),canopy(u,b)]
            dye = c if (i//10)%2 else '803633'
            if j in (13,15) or i in (1,48):
                dye = 'd8ae6c'
            elif j>11:
                dye = '1d4443'
            solid([(px,py-.014,pz-.012) for px,py,pz in patch],patch,dye)
    for i in range(5):
        px,py,pz = canopy(i*.4-.8,1.115)
        for sign in (-1,1):
            sweep([(px,py+.051,pz+.03),(px+sign*.084,py,pz+.03),(px,py-.051,pz+.03)],
                  [.008,.012,.008],'dbb87a',6)
    for sign in [-1,1]:
        px,py,pz=canopy(sign*.92,1.18)
        pole((px,py,pz),(px,py-.26,pz),.01,gilt,6)
        oval(px,py-.23,pz,.038,.043,.038,gilt,10,6)
        for i in range(6):
            pole((px,py-.25,pz),(px+.055*cos(i),py-.43,pz+.055*sin(i)),.018,red,6,.008)
    # Woven bamboo baskets filled with rounded produce + small ceramic wine jar
    for bx, bz, fc in [(-0.78, 0.12, 'e99526'), (-0.36, -0.05, 'cd4e2a'), (0.08, 0.14, '94a441'), (0.52, -0.02, 'ebc457')]:
        lathe(x + bx, 0.66, z + bz, [(0, 0.14), (0.08, 0.18), (0.15, 0.195)], 'b5884a', n=12)
        for i in range(4):
            radius = .155+i*.013
            lathe(x+bx,.694+i*.038,z+bz,[(0,radius),(.015,radius+.005)],'74502e',n=18)
        for fi in range(5):
            fa = fi * 1.257
            lathe(x + bx + cos(fa) * 0.065, 0.82+.029*(fi%2), z + bz + sin(fa) * 0.065,
                  [(0, 0.055), (0.045, 0.072), (0.088, 0.042), (0.10, 0.008)], fc, n=8)
    jar(x + 0.92, 0.66, z - 0.10, 0.46, '527f7a')

def jar(x, y, z, s, c):
    """Smooth 16-sided lathed porcelain jar with flared foot, belly, red cloth cord & stopper."""
    prof = [
        (0.0 * s, 0.17 * s),
        (0.03 * s, 0.19 * s),
        (0.07 * s, 0.18 * s),
        (0.18 * s, 0.255 * s),
        (0.30 * s, 0.275 * s),
        (0.39 * s, 0.22 * s),
        (0.45 * s, 0.14 * s),
        (0.49 * s, 0.158 * s),
    ]
    lathe(x, y, z, [(0.0 * s, 0.17 * s), (0.045 * s, 0.19 * s)], dark, n=14)
    lathe(x, y, z, prof[1:], c, n=16)
    # Red braided seal cloth + stopper
    lathe(x, y, z, [(0.47 * s, 0.148 * s), (0.50 * s, 0.165 * s), (0.535 * s, 0.16 * s)], 'af2622', n=14)
    lathe(x, y, z, [(0.52 * s, 0.132 * s), (0.565 * s, 0.095 * s), (0.58 * s, 0.03 * s)], red, n=12)

def blade(root, direction, width, arch, c, serrate=False):
    """Open, folded leaf. The midrib and drooping tip catch different light."""
    p = Vector(root)
    v = Vector(direction)
    w = Vector((-v.z, 0, v.x)).normalized() * width
    u = Vector((0,arch,0))
    q = p+v*.47+u
    tip = p+v
    m = q+u*.26
    pts = [p,q-w,tip,q+w,m]
    if serrate:
        pts.extend([q-w*1.42+v*.18,q+w*1.42+v*.18])
    polys = [(0,1,4),(4,3,0),(1,2,4),(4,2,3)]
    if serrate:
        polys += [(1,5,2),(2,6,3)]
    add_colored(pts,polys,[shade_col(c,.62),c,shade_col(c,1.13),c,shade_col(c,1.18)]+([c,c] if serrate else []))

def spray(x,y,z,rx,ry,rz,pal,twigs=12,leaves_per=11,needle=False):
    # A branch fork followed by alternating phyllotaxis along each twig.
    center = Vector((x,y-ry*.64,z))
    for k in range(twigs):
        a = k*2.39996 + r(-.24,.24)
        t = (k+.5)/twigs
        radius = (1.-t*t)**.5 * r(.64,1.19)
        end = Vector((x+rx*cos(a)*radius,y+ry*(1.32*t-.55+.21*cos(3*a)),z+rz*sin(a)*radius))
        bend = center.lerp(end,.52) + Vector((0,ry*r(-.18,.38),0))
        sweep([center,bend,end],[.014,.009,.004],'60422d',n=4)
        for j in range(leaves_per):
            f = .14 + .85*(j+.5)/leaves_per
            base = center.lerp(bend, f*2) if f<.5 else bend.lerp(end,2*f-1)
            az = a+(-1 if j%2 else 1)*r(.26,1.58)
            size = r(.27,.49) if not needle else r(.34,.57)
            direction = Vector((cos(az)*rx*size, ry*(r(-.32,.32)+.59*(t-.5)),sin(az)*rz*size))
            color = pal[min(len(pal)-1,max(0,int((t*.51+f*.35+r(-.24,.22))*len(pal))))]
            blade(base,direction,min(rx,rz)*size*(.19 if needle else .45),
                  ry*r(.085,.24),color,pal==maple)

def leaves(x,y,z,sz,pal):
    for j in range(5):
        a=j*2.4
        root=Vector((x,y,z))
        pos=root+Vector((cos(a)*sz*.5,sz*(j*.12-.13),sin(a)*sz*.48))
        pole(root,pos-Vector((0,sz*.22,0)),.035,'5e3e32',6,.012)
        spray(*pos,sz*.57,sz*.39,sz*.54,pal,11,14)
    spray(x,y+sz*.46,z,sz*.56,sz*.39,sz*.51,pal,12,14)

def pine_bough(origin, yaw, length, width, pal):
    for k in range(3):
        a = yaw+(k-1)*.75
        p = Vector(origin)+Vector((cos(a)*length*.55,.05+.11*k,sin(a)*length*.55))
        pole(origin,p-Vector((0,.10,0)),.025,'52342a',5,.007)
        spray(*p,length*.6,width*.28,width*.61,pal,6,11,True)

def oval(x,y,z,rx,ry,rz,c,n=16,rings=10):
    lathe(x,y,z,[(ry*sin(pi*(i/rings-.5)),rx*cos(pi*(i/rings-.5))) for i in range(rings+1)],c,
          n=n,sx=1,sz=rz/rx)

def tree(x, z, h, pal):
    """Gnarled swept tapering tree trunk with root buttresses, curved branches & lush tiered canopy lobes."""
    bx, bz = x + r(-0.32, 0.32), z + r(-0.18, 0.18)
    trunk = [
        (x, -0.10, z),
        (x + (bx - x) * 0.3, h * 0.16, z + (bz - z) * 0.3),
        (x + (bx - x) * 0.75 + r(-0.1, 0.1), h * 0.36, z + (bz - z) * 0.7),
        (bx, h * 0.54, bz),
    ]
    sweep(trunk, [h * 0.068, h * 0.048, h * 0.040, h * 0.032], '523728', n=10)
    # Root buttresses gripping the earth
    for i in range(4):
        ra = i * pi * 0.5 + r(-0.3, 0.3)
        sweep([
            (x + cos(ra) * h * 0.02, h * 0.14, z + sin(ra) * h * 0.02),
            (x + cos(ra) * h * 0.08, h * 0.02, z + sin(ra) * h * 0.08),
            (x + cos(ra) * h * 0.14, -0.09, z + sin(ra) * h * 0.14),
        ], [h * 0.036, h * 0.026, h * 0.012], '4b3123', n=6)
    for i in range(7):
        rad = i * pi * 0.77 + r(-0.15, 0.15)
        d = h * (.39-i*.043) * (1.03+.13*cos(rad*2))
        v = (bx + d * 0.58 * cos(rad), trunk[-1][1] + h * 0.12, bz + d * 0.58 * sin(rad))
        u = (bx + d * cos(rad), h * (.63 + .048*i + .038*sin(rad)), z + d * sin(rad))
        sweep([trunk[-1], v, u], [h * 0.028, h * 0.019, h * 0.011], '683d27', n=7)
        leaves(*u, h * r(0.24, 0.33), pal)

def save(name):
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / 'art' / f'{name}.blend'), compress=True)
    bpy.ops.export_scene.gltf(
        filepath=str(ROOT / 'game/models' / f'{name}.glb'),
        export_format='GLB',
        export_apply=True,
        export_tangents=True,
        export_texcoords=True,
        export_vertex_color='ACTIVE',
        export_yup=True,
        export_animations=False,
    )
