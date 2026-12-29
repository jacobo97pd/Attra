"""Piezas de mercurio de Attra, dibujadas por script.

    blender -b --factory-startup -P tool/render/mercurio.py -- <salida> [--size 900] [--samples 96] [pieza ...]

Cada pieza se modela con trazos y siluetas, se funde (remesh + suavizado) y se
ilumina con el mismo estudio, para que todas parezcan del mismo metal.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]


def opt(name, default):
    if name in ARGS:
        i = ARGS.index(name)
        value = ARGS[i + 1]
        del ARGS[i:i + 2]
        return int(value)
    return default


SIZE, SAMPLES = opt("--size", 900), opt("--samples", 96)
OUT, WANTED = ARGS[0], ARGS[1:]


# ── Formas ──────────────────────────────────────────────────────────────────
def link(data, name="p"):
    ob = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(ob)
    return ob


def to_mesh(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    mesh.transform(ob.matrix_world)
    bpy.data.objects.remove(ob)
    return link(mesh)


def ball(x, y, r, z=0.0, flat=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=r, location=(x, y, z))
    ob = bpy.context.object
    ob.scale.z = flat
    bpy.ops.object.transform_apply(scale=True, location=True)
    return ob


def stroke(pts, r, z=0.0, closed=False, smooth=False):
    """Trazo redondo que pasa por los puntos; r puede ser una lista."""
    c = bpy.data.curves.new("s", "CURVE")
    c.dimensions, c.bevel_depth, c.bevel_resolution, c.resolution_u = "3D", 1.0, 10, 24
    s = c.splines.new("BEZIER" if smooth else "POLY")
    pool = s.bezier_points if smooth else s.points
    pool.add(len(pts) - 1)
    radii = r if isinstance(r, (list, tuple)) else [r] * len(pts)
    for p, xy, rad in zip(pool, pts, radii):
        p.co = (xy[0], xy[1], z) if smooth else (xy[0], xy[1], z, 1)
        p.radius = rad
        if smooth:
            p.handle_left_type = p.handle_right_type = "AUTO"
    s.use_cyclic_u = closed
    parts = [to_mesh(link(c))]
    if not closed:
        parts += [ball(*pts[0], radii[0], z), ball(*pts[-1], radii[-1], z)]
    if not smooth:
        parts += [ball(*p, q, z) for p, q in list(zip(pts, radii))[1:-1]]
    return parts


def membrane(rings, n=220):
    """Altura de una membrana inflada dentro de la silueta (ecuación de Poisson)."""
    pts = np.array(rings[0])
    lo, span = pts.min(0) - 0.04, (pts.max(0) - pts.min(0)).max() + 0.08
    xs = lo[0] + span * np.arange(n) / (n - 1)
    ys = lo[1] + span * np.arange(n) / (n - 1)
    X, Y = np.meshgrid(xs, ys)
    mask = np.zeros((n, n), bool)
    for ring in rings:
        r = np.array(ring)
        for (x0, y0), (x1, y1) in zip(r, np.roll(r, -1, 0)):
            if y0 != y1:
                mask ^= ((y0 > Y) != (y1 > Y)) & (X < (x1 - x0) * (Y - y0) / (y1 - y0) + x0)
    u, h2 = np.zeros((n, n)), (span / (n - 1)) ** 2
    for _ in range(5000):
        u[1:-1, 1:-1] = (u[:-2, 1:-1] + u[2:, 1:-1] + u[1:-1, :-2] + u[1:-1, 2:] + h2) / 4
        u[~mask] = 0

    def at(x, y):
        fx = min(max((x - lo[0]) / span * (n - 1), 0), n - 1.001)
        fy = min(max((y - lo[1]) / span * (n - 1), 0), n - 1.001)
        i, j = int(fy), int(fx)
        a, b = fy - i, fx - j
        return math.sqrt(max(0, (u[i, j] * (1 - b) + u[i, j + 1] * b) * (1 - a) + (u[i + 1, j] * (1 - b) + u[i + 1, j + 1] * b) * a))
    return at


def puff(pts, depth=0.12, bevel=0.14, z=0.0, smooth=True, holes=(), swell=None):
    """Silueta rellena. Con [swell] se infla como un globo hasta esa altura."""
    c = bpy.data.curves.new("f", "CURVE")
    c.dimensions, c.fill_mode, c.extrude = "2D", "BOTH", depth
    if swell is None:
        c.bevel_depth, c.bevel_resolution, c.offset = bevel, 10, -bevel
    c.resolution_u = 24
    for ring in (pts, *holes):
        s = c.splines.new("BEZIER" if smooth else "POLY")
        pool = s.bezier_points if smooth else s.points
        pool.add(len(ring) - 1)
        for p, xy in zip(pool, ring):
            p.co = (xy[0], xy[1], 0) if smooth else (xy[0], xy[1], 0, 1)
            if smooth:
                p.handle_left_type = p.handle_right_type = "AUTO"
        s.use_cyclic_u = True
    ob = link(c)
    bpy.context.view_layer.update()
    ob = to_mesh(ob)
    if swell:
        r = ob.modifiers.new("r", "REMESH")
        r.mode, r.voxel_size = "VOXEL", 0.014
        bpy.context.view_layer.update()
        ob = to_mesh(ob)
        at = membrane((pts, *holes))
        hs = [at(v.co.x, v.co.y) for v in ob.data.vertices]
        top = max(hs)
        for v, h in zip(ob.data.vertices, hs):
            v.co.z = math.copysign(swell * h / top + 0.02, v.co.z)
    ob.location.z = z
    bpy.context.view_layer.update()
    return [to_mesh(ob)]


def arc(cx, cy, r, a0, a1, n=16):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def rrect(x0, y0, x1, y1, r):
    return (arc(x1 - r, y1 - r, r, 0, 90, 8) + arc(x0 + r, y1 - r, r, 90, 180, 8)
            + arc(x0 + r, y0 + r, r, 180, 270, 8) + arc(x1 - r, y0 + r, r, 270, 360, 8))


def drops(items):
    """Gotas que se atraen de verdad: metabolas."""
    m = bpy.data.metaballs.new("m")
    m.resolution = m.render_resolution = 0.03
    m.threshold = 0.6
    for x, y, r, *z in items:
        e = m.elements.new()
        e.co, e.radius = (x, y, z[0] if z else 0), r
    ob = link(m)
    bpy.context.view_layer.update()
    return [to_mesh(ob)]


def lathe(profile):
    """Perfil (radio, altura) girado alrededor del eje vertical."""
    n, verts, faces, fine = 128, [], [], []
    m = len(profile)
    for i in range(m - 1):
        a, b, c, d = (Vector(profile[min(max(i + k, 0), m - 1)]) for k in (-1, 0, 1, 2))
        for j in range(8):
            t = j / 8
            v = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
            fine.append((max(v.x, 0), v.y))
    profile = fine + [profile[-1]]
    for r, y in profile:
        verts += [(r * math.cos(2 * math.pi * i / n), y, r * math.sin(2 * math.pi * i / n)) for i in range(n)]
    for j in range(len(profile) - 1):
        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            faces.append((a, a + n, b + n, b))
    m = bpy.data.meshes.new("l")
    m.from_pydata(verts, [], faces)
    return [link(m)]


def melt(parts, voxel=0.018, smooth=14):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    ob = bpy.context.object
    if voxel:
        r = ob.modifiers.new("r", "REMESH")
        r.mode, r.voxel_size = "VOXEL", voxel
    if smooth:
        s = ob.modifiers.new("s", "SMOOTH")
        s.factor, s.iterations = 0.5, smooth
    ob = to_mesh(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


# ── Piezas ──────────────────────────────────────────────────────────────────
def heart(k=1.0, cx=0.0, cy=0.0):
    out = []
    for i in range(48):
        t = 2 * math.pi * i / 48
        out.append((cx + k * 0.0575 * 16 * math.sin(t) ** 3,
                    cy + k * (0.06 * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) + 0.12)))
    return out


def star(r0, r1, n=5, turn=90):
    return [((r0 if i % 2 == 0 else r1) * math.cos(math.radians(turn + i * 180 / n)),
             (r0 if i % 2 == 0 else r1) * math.sin(math.radians(turn + i * 180 / n))) for i in range(2 * n)]


def spline(pts, n=14):
    """Catmull-Rom cerrada: silueta suave a partir de pocos puntos."""
    out, m = [], len(pts)
    for i in range(m):
        a, b, c, d = (Vector(pts[(i + k) % m]) for k in (-1, 0, 1, 2))
        for j in range(n):
            t = j / n
            v = 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
            out.append((v.x, v.y))
    return out


def lambda_(k=1.0, r=0.17, z=0.0, cy=0.0):
    return (stroke([(-0.62 * k, -0.78 * k + cy), (0.0, 0.8 * k + cy)], [r * 0.82, r], z)
            + stroke([(0.0, 0.8 * k + cy), (0.62 * k, -0.78 * k + cy)], [r, r * 1.2], z))


def p_marca():
    return melt(lambda_(1.05, 0.19) + [ball(-0.98, -0.42, 0.09), ball(0.98, 0.2, 0.13), ball(0.8, 0.62, 0.05)], smooth=22)


def p_atraccion():
    return melt(drops([(-0.52, 0.1, 0.98), (0.56, -0.1, 0.86), (0.02, 0.0, 0.42), (0.98, 0.92, 0.2), (-1.02, -0.86, 0.26), (-0.62, -1.08, 0.13)]), voxel=0, smooth=4)


def p_corazon():
    return [melt(puff(heart(1.0), smooth=False, swell=0.46), smooth=10), melt([ball(1.02, 0.86, 0.1)], voxel=0, smooth=0)]


def bubble(x0, y0, x1, y1, tail, z):
    pts = rrect(x0, y0, x1, y1, 0.3)
    parts = puff(pts, z=z, smooth=False, swell=0.3)
    (ax, ay), (bx, by) = tail
    return parts + stroke([(ax, ay), (bx, by)], [0.16, 0.04], z)


def p_charla():
    a = bubble(-1.05, -0.12, 0.45, 0.92, ((-0.68, 0.0), (-0.9, -0.42)), 0.0)
    b = bubble(-0.28, -0.88, 1.05, 0.02, ((0.72, -0.76), (0.92, -1.1)), 0.42)
    return [melt(a, smooth=14), melt(b, smooth=14)]


def p_plan():
    base = puff(rrect(-0.9, -0.92, 0.9, 0.72, 0.26), smooth=False, swell=0.3)
    rings = []
    for x in (-0.45, 0.45):
        rings += stroke([(x, 0.5), (x, 0.94)], 0.1, 0.24)
    heart_ = puff(heart(0.46, 0, -0.2), z=0.3, smooth=False, swell=0.17)
    line = []
    return [melt(base + line, smooth=8), melt(rings, smooth=6), melt(heart_, smooth=12)]


def p_escudo():
    half = [(0, 1.02), (0.2, 0.9), (0.5, 0.78), (0.86, 0.72), (0.87, 0.3), (0.82, -0.05), (0.7, -0.38), (0.5, -0.66), (0.26, -0.88), (0, -1.02)]
    s = half + [(-x, y) for x, y in half[-2:0:-1]]
    tick = stroke([(-0.34, 0.02), (-0.08, -0.25), (0.38, 0.34)], 0.1, 0.4)
    return [melt(puff(s, smooth=False, swell=0.36), smooth=16), melt(tick, smooth=8)]


def p_rayo():
    s = [(0.22, 1.05), (-0.66, -0.12), (-0.1, -0.12), (-0.3, -1.05), (0.68, 0.24), (0.1, 0.24)]
    return melt(puff(s, smooth=False, swell=0.3), smooth=22)


def p_estrella():
    return melt(puff(star(1.16, 0.6), smooth=False, swell=0.4), smooth=40)


def p_moneda():
    disc = puff(arc(0, 0, 1.0, 0, 360, 72)[:-1], 0.05, 0.07, smooth=False)
    rim = stroke(arc(0, 0, 0.9, 0, 360, 72)[:-1], 0.075, 0.13, closed=True)
    return [melt(disc + rim, smooth=6), melt(lambda_(0.58, 0.115, 0.17), smooth=8)]


def p_plus():
    return melt(stroke([(-0.82, 0), (0.82, 0)], 0.27) + stroke([(0, -0.82), (0, 0.82)], 0.27) + [ball(0.86, 0.84, 0.1)], smooth=34)


def p_gema():
    def ring(r, z, n=8, turn=0.0):
        return [(r * math.cos(2 * math.pi * (i + turn) / n), z, r * math.sin(2 * math.pi * (i + turn) / n)) for i in range(n)]
    v = ring(0.56, 0.62) + ring(0.98, 0.26, turn=0.5) + [(0, -1.0, 0)]
    f = [tuple(range(7, -1, -1))]
    for i in range(8):
        j = (i + 1) % 8
        f += [(i, j, 8 + i), (j, 8 + j, 8 + i), (8 + i, 8 + j, 16)]
    m = bpy.data.meshes.new("g")
    m.from_pydata(v, [], f)
    m.update()
    ob = link(m)
    b = ob.modifiers.new("b", "BEVEL")
    b.width, b.segments, b.limit_method = 0.035, 4, "NONE"
    ob.rotation_euler = (0.32, 0.3, 0)
    bpy.context.view_layer.update()
    return to_mesh(ob)


def p_lupa():
    ringo = stroke(arc(-0.18, 0.2, 0.62, 0, 360, 72)[:-1], 0.15, 0, closed=True)
    handle = stroke([(0.3, -0.28), (0.92, -0.9)], [0.13, 0.19])
    return [melt(ringo + handle, smooth=14), melt(puff(star(0.36, 0.13, 4), 0.02, 0.06, 0.02, smooth=False), smooth=10)]


def p_campana():
    body = lathe([(0.0, 0.86), (0.2, 0.84), (0.42, 0.7), (0.54, 0.4), (0.6, 0.0), (0.7, -0.34), (0.92, -0.58), (0.9, -0.7), (0.0, -0.7)])
    return [melt(body + [ball(0, 0.94, 0.14)], smooth=12), melt([ball(0, -0.8, 0.2)], smooth=2)]


# Planes: los mismos metales, con la luz de cada ambiente.
def p_disco():
    """Azulejos sueltos: cada espejo mira a un sitio un poco distinto."""
    import random
    rnd, verts, faces, rows = random.Random(7), [], [], 17
    for j in range(rows):
        a0, a1 = math.pi * (j + 0.06) / rows, math.pi * (j + 0.94) / rows
        n = max(6, round(36 * math.sin((a0 + a1) / 2)))
        for i in range(n):
            b0, b1 = 2 * math.pi * (i + 0.05) / n, 2 * math.pi * (i + 0.95) / n
            q = [Vector((math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b))) for a, b in ((a0, b0), (a1, b0), (a1, b1), (a0, b1))]
            tilt = Vector([rnd.uniform(-1, 1) for _ in range(3)]) * 0.11
            c = sum(q, Vector()) / 4
            k = len(verts)
            verts += [v * 1.02 + c * (v - c).dot(tilt) for v in q]
            faces.append((k, k + 3, k + 2, k + 1))
    m = bpy.data.meshes.new("d")
    m.from_pydata(verts, [], faces)
    tiles, core = link(m), ball(0, 0, 0.985)
    core["dark"] = 1
    for o in (tiles, core):
        o.rotation_euler = (0.35, 0.0, 0.22)
    return [tiles, core]


def p_montana():
    a = puff([(-1.1, -0.72), (-0.28, 0.72), (0.5, -0.72)], smooth=False, swell=0.34)
    b = puff([(-0.3, -0.76), (0.46, 0.3), (1.14, -0.76)], z=0.42, smooth=False, swell=0.28)
    return [melt(a, smooth=20), melt(b, smooth=20), melt([ball(0.66, 0.74, 0.27)], smooth=1)]


def p_cine():
    slab = puff(rrect(-0.98, -0.86, 0.98, 0.3, 0.16), smooth=False, swell=0.24)
    play = puff([(-0.24, -0.66), (-0.24, 0.06), (0.4, -0.3)], z=0.24, smooth=False, swell=0.14)
    top = []
    for i in range(4):
        x = -0.92 + i * 0.5
        top += puff([(x, 0.42), (x + 0.3, 0.42), (x + 0.42, 0.74), (x + 0.12, 0.74)], 0.08, 0.05, 0, smooth=False)
    bar = stroke([(-0.86, 0.4), (0.9, 0.4)], 0.05)
    topo = melt(top + bar, smooth=6)
    topo.rotation_euler.z = 0.14
    topo.location = (0.02, 0.1, 0)
    return [melt(slab, smooth=10), melt(play, smooth=10), topo]


def p_cena():
    outer = [(0.0, -0.98), (0.5, -0.97), (0.52, -0.92), (0.14, -0.86), (0.065, -0.74), (0.06, -0.2), (0.16, -0.06), (0.42, 0.16), (0.52, 0.46), (0.48, 0.8), (0.42, 1.0)]
    inner = [(0.385, 1.0), (0.44, 0.8), (0.48, 0.46), (0.38, 0.2), (0.14, 0.02), (0.0, 0.0)]
    copa = melt(lathe(outer + inner), voxel=0, smooth=2)
    copa.rotation_euler = (0.18, 0, -0.2)
    copa.location.x = -0.36
    otra = copa.copy()
    bpy.context.collection.objects.link(otra)
    otra.rotation_euler = (0.18, 0, 0.2)
    otra.location = (0.52, -0.06, -0.3)
    return [copa, otra]


def p_arte():
    pal = [(-0.98, 0.1), (-0.6, 0.74), (0.2, 0.86), (0.92, 0.42), (0.92, -0.16), (0.44, -0.26), (0.3, -0.62), (-0.2, -0.84), (-0.78, -0.56)]
    hole = arc(0.48, -0.02 + 0.2, 0.13, 0, 360, 14)[:-1]
    blobs = [ball(x, y, r, 0.2, 0.7) for x, y, r in ((-0.58, 0.16, 0.17), (-0.26, 0.5, 0.15), (0.16, 0.56, 0.13), (-0.42, -0.34, 0.2))]
    return [melt(puff(spline(pal), holes=(hole,), smooth=False, swell=0.22), smooth=10)] + [melt([b], smooth=1) for b in blobs]


def p_deporte():
    seams = [ball(0, 0, 0.97)]
    grooves = []
    for rot in ((0, 0, 0), (math.pi / 2, 0, 0)):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.97, minor_radius=0.03, major_segments=128, rotation=rot)
        grooves.append(bpy.context.object)
    for sx in (-1, 1):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.78, minor_radius=0.03, major_segments=128, location=(sx * 0.59, 0, 0), rotation=(0, math.pi / 2, 0))
        grooves.append(bpy.context.object)
    for o in grooves:
        o["dark"] = 1
        for p in o.data.polygons:
            p.use_smooth = True
    b = melt(seams, voxel=0, smooth=0)
    for o in [b] + grooves:
        o.rotation_euler = tuple(a + d for a, d in zip(o.rotation_euler, (0, 0, 0)))
    piv = link(None, "piv")
    for o in [b] + grooves:
        o.parent = piv
    piv.rotation_euler = (0.5, 0.45, 0.3)
    return [b] + grooves


PIECES = {k[2:]: v for k, v in list(globals().items()) if k.startswith("p_")}
SCENES = {  # color de las luces laterales de cada plan
    "disco": ((1.0, 0.12, 0.55), (0.2, 0.25, 1.0)), "montana": ((1.0, 0.45, 0.14), (0.25, 0.55, 1.0)),
    "cine": ((1.0, 0.16, 0.12), (1.0, 0.62, 0.25)), "cena": ((1.0, 0.36, 0.16), (0.75, 0.1, 0.25)),
    "arte": ((1.0, 0.3, 0.5), (0.15, 0.75, 0.75)), "deporte": ((0.35, 1.0, 0.4), (0.15, 0.6, 1.0)),
}


# ── Estudio ─────────────────────────────────────────────────────────────────
def metal(color=(0.9, 0.885, 0.9), rough=0.07, film=True):
    m = bpy.data.materials.new("mercurio")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = 1
    b.inputs["Roughness"].default_value = rough
    if film:
        nt = m.node_tree
        noise, bump = nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeBump")
        noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = 1.5, 0.0
        bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 0.5, 0.3
        tc = nt.nodes.new("ShaderNodeTexCoord")
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        nt.links.new(noise.outputs[0], bump.inputs["Height"])
        nt.links.new(bump.outputs[0], b.inputs["Normal"])
    if film and "Thin Film Thickness" in b.inputs:
        b.inputs["Thin Film Thickness"].default_value = 330
        b.inputs["Thin Film IOR"].default_value = 1.22
    return m


def panel(loc, size, color, power):
    d = bpy.data.lights.new("a", "AREA")
    d.shape, d.size, d.size_y, d.color, d.energy = "RECTANGLE", size[0], size[1], color, power
    o = link(d)
    o.location = loc
    o.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def studio(name):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples, sc.cycles.use_denoising = SAMPLES, True
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = SIZE
    sc.render.image_settings.file_format, sc.render.image_settings.color_mode = "PNG", "RGBA"
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Punchy"
    sc.view_settings.exposure = 0.35
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    n, l = w.node_tree.nodes, w.node_tree.links
    warm, cool = SCENES.get(name, ((1.0, 0.56, 0.56), (0.62, 0.58, 1.0)))
    # Horizonte de cromo: rebote cálido abajo, línea oscura en medio y cielo claro.
    co, sep, ramp = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeValToRGB")
    noise, mix = n.new("ShaderNodeTexNoise"), n.new("ShaderNodeMath")
    noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = 1.1, 0.0
    l.new(co.outputs["Generated"], sep.inputs[0])
    l.new(co.outputs["Generated"], noise.inputs["Vector"])
    half = n.new("ShaderNodeMath")
    half.operation, half.inputs[1].default_value, half.inputs[2].default_value = "MULTIPLY_ADD", 0.5, 0.36
    l.new(sep.outputs["Y"], half.inputs[0])
    mix.operation, mix.inputs[1].default_value = "MULTIPLY_ADD", 0.28
    l.new(noise.outputs[0], mix.inputs[0])
    l.new(half.outputs[0], mix.inputs[2])
    l.new(mix.outputs[0], ramp.inputs[0])
    plan = name in SCENES
    low = [c * 0.8 for c in warm] if plan else (0.5, 0.27, 0.33)
    high = [c * 0.9 for c in cool] if plan else (0.6, 0.58, 0.86)
    stops = [(0.0, low), (0.26, (1.0, 0.84, 0.83)), (0.4, [c * 0.35 for c in low]), (0.5, (0.012, 0.01, 0.016)),
             (0.56, (0.05, 0.045, 0.07)), (0.64, [c * 0.7 for c in high]), (0.76, (1.5, 1.5, 1.55)), (1.0, high)]
    e = ramp.color_ramp.elements
    e.remove(e[1])
    for k, (at, c) in enumerate(stops):
        el = e[0] if k == 0 else e.new(at)
        el.position, el.color = at, (*c, 1)
    l.new(ramp.outputs[0], n["Background"].inputs[0])
    k = 2.3 if name in SCENES else 1.0
    panel((-3.2, 4.2, 4.2), (2.6, 1.1), (1, 1, 1), 560)
    panel((1.2, 5.0, 1.5), (5.0, 0.7), (1, 0.98, 0.96), 420)
    panel((4.6, 0.4, 1.4), (0.9, 4.6), warm, 300 * k)
    panel((-4.6, -1.4, 0.8), (0.8, 4.2), cool, 300 * k)
    panel((0.6, -4.4, 2.6), (3.4, 0.6), (1, 0.86, 0.8), 130)
    cam = link(bpy.data.cameras.new("c"))
    cam.data.lens = 85
    cam.location = (0.9, 0.5, 8.6)
    back = cam.location.normalized()
    right = Vector((0, 1, 0)).cross(back).normalized()
    cam.rotation_euler = Matrix((right, back.cross(right), back)).transposed().to_euler()
    cam.data.angle = math.radians(19.2)
    sc.camera = cam


for name in WANTED or PIECES:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = PIECES[name]()
    obs = obs if isinstance(obs, list) else [obs]
    tone = (0.98, 0.79, 0.5) if name in ("moneda", "estrella", "plus") else (0.9, 0.885, 0.9)
    m = metal(tone, 0.03 if name == "disco" else 0.07, name not in SCENES)
    dark = metal((0.02, 0.02, 0.022), 0.4, False)
    for ob in obs:
        ob.data.materials.clear()
        ob.data.materials.append(dark if ob.get("dark") else m)
    studio(name)
    bpy.context.scene.render.filepath = f"{OUT}/{name}.png"
    bpy.ops.render.render(write_still=True)
    print("LISTO", name, flush=True)
