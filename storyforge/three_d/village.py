"""A Tamil village street in the late afternoon, all of it real shapes."""
import math, random
import bpy, numpy as np
from mathutils import Vector, Matrix
from shapes import *
import looks


def _mesh(name, v, f, mat, smooth_=True, uv=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(x) for x in v], [], [tuple(x) for x in f])
    if smooth_:
        me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _copy(ob, loc, rz=0, s=1.0, rot_=None):
    o = bpy.data.objects.new(ob.name, ob.data)
    o.location = loc
    o.rotation_euler = rot_ or (0, 0, rz)
    o.scale = (s, s, s) if np.isscalar(s) else s
    bpy.context.scene.collection.objects.link(o)
    return o


def _box(name, x0, x1, y0, y1, z0, z1, mat, bevel=0.01, parent=None):
    v = [(x, y, z) for z in (z0, z1) for y in (y0, y1) for x in (x0, x1)]
    ob = _mesh(name, v, [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)], mat, False)
    if bevel:
        b = ob.modifiers.new('b', 'BEVEL')
        b.width, b.segments = bevel, 2
    ob.parent = parent
    return ob


def _tube(name, path, rad, m, mat, parent=None):
    p = tube(path, rad, m)
    n = p.shape[0]
    ob = _mesh(name, p.reshape(-1, 3), grid_faces(n, m, True), mat)
    ob.parent = parent
    return ob


def house(x, y, wall, width=4.4, seed=0):
    rnd = random.Random(seed)
    M = looks
    e = bpy.data.objects.new('house', None)
    bpy.context.scene.collection.objects.link(e)
    e.location = (x, y, 0)
    W = width / 2
    plaster = M.plain('plaster', wall, 0.95, vary=0.10, vscale=1.6, old=0.9)
    wood = M.plain('wood', '#4f2f1c', 0.70, bump=(16, 0.8, 0.010), vary=0.45, vscale=16, grain=(1.6, 1.6, 0.09))
    floor = M.plain('redoxide', '#7f2c20', 0.72, vary=0.15, old=0.9)
    white = M.plain('chunam', '#e4dac8', 0.95, old=1.0)
    dark = M.plain('dark', '#120b08', 0.9)
    tile = M.plain('tile', '#b4532c', 0.75, vary=0.45, vscale=2.7, old=0.7)
    _box('base', -W - 0.15, W + 0.15, -1.3, 3.2, 0, 0.42, floor, 0.03, e)
    _box('step', -0.55, 0.55, -1.65, -1.25, 0, 0.21, floor, 0.02, e)
    for i in range(int((width + 0.3) / 0.3)):
        _box('band', -W - 0.15 + i * 0.3, -W - 0.15 + (i + 0.5) * 0.3, -1.307, -1.29, 0.02, 0.40, white, 0, e)
    _box('wall', -W, W, 0, 3, 0.42, 2.65, plaster, 0.02, e)
    # door, with its carved frame, and windows with bars
    _box('frame', -0.50, 0.50, -0.07, 0.02, 0.42, 2.18, wood, 0.012, e)
    _box('opening', -0.38, 0.38, -0.085, 0.0, 0.44, 2.05, dark, 0, e)
    for s in (-1, 1):
        lf = _box('leaf', 0 if s < 0 else -0.37, 0.37 if s < 0 else 0, -0.03, 0.0, 0.45, 2.04, wood, 0.008, e)
        lf.location = (s * 0.38, -0.08, 0)
        lf.rotation_euler = (0, 0, s * -0.25 if s > 0 else 0.25)
        for k in range(3):
            pn = _box('panel', (0.07 if s < 0 else -0.30), (0.30 if s < 0 else -0.07), -0.045, -0.02, 0.55 + k * 0.5, 0.95 + k * 0.5, wood, 0.012, lf)
        wx = s * (W * 0.62)
        _box('wframe', wx - 0.42, wx + 0.42, -0.05, 0.02, 1.15, 2.0, wood, 0.012, e)
        _box('whole', wx - 0.34, wx + 0.34, -0.06, 0.0, 1.23, 1.92, dark, 0, e)
        for k in range(6):
            _tube('bar', [(wx - 0.28 + k * 0.112, -0.075, 1.22), (wx - 0.28 + k * 0.112, -0.075, 1.93)], [0.012] * 2, 8, wood, e)
    # mango leaves over the door
    lm = M.leaf('thoranam', '#5a8f2a')
    for k in range(9):
        a = -0.44 + k * 0.11
        z = 2.10 - 0.06 * (1 - (a / 0.44) ** 2)
        lv = _mesh('mleaf', [(0, 0, 0), (0.028, -0.01, -0.07), (0, -0.014, -0.17), (-0.028, -0.01, -0.07)], [(0, 1, 2, 3)], lm)
        lv.location, lv.rotation_euler, lv.parent = (a, -0.12, z), (0.1, rnd.uniform(-0.2, 0.2), rnd.uniform(-0.4, 0.4)), e
    # pillars of the thinnai
    for px in (-W + 0.1, -W * 0.36, W * 0.36, W - 0.1):
        _tube('pillar', [(px, -1.05, 0.42), (px, -1.05, 0.52), (px, -1.05, 0.56), (px, -1.05, 1.2), (px, -1.05, 2.0), (px, -1.05, 2.06), (px, -1.05, 2.25)], [0.11, 0.11, 0.075, 0.085, 0.066, 0.11, 0.12], 20, wood, e)
    _box('beam', -W - 0.2, W + 0.2, -1.12, -0.98, 2.22, 2.36, wood, 0.01, e)
    # the roof, tile by tile
    k = 10
    ang = np.linspace(0, np.pi, k)
    L = 0.36
    v = [(0.088 * (1 - 0.10 * j) * math.cos(a), -j * L, 0.075 * (1 - 0.1 * j) * math.sin(a)) for j in (0, 1) for a in ang]
    th = [(x0 * 0.86, y0, z0 * 0.8 - 0.006) for x0, y0, z0 in v]
    f = [(i, i + 1, k + i + 1, k + i) for i in range(k - 1)] + [(2 * k + i, 3 * k + i, 3 * k + i + 1, 2 * k + i + 1) for i in range(k - 1)] + [(k + i, k + i + 1, 3 * k + i + 1, 3 * k + i) for i in range(k - 1)]
    t0 = _mesh('tile', v + th, f, tile)
    t0.location = (0, 0, -50)
    slope = math.atan2(1.55, 3.15)
    under = M.plain('underroof', '#8a5a3a', 0.9)      # the far eave is seen from below: rafters in soft light, not a black hole
    b = under.node_tree.nodes['Principled BSDF']; b.inputs['Emission Color'].default_value = (.16, .085, .045, 1); b.inputs['Emission Strength'].default_value = .8
    for side, y0, rz in ((1, -1.62, 0), (-1, 4.6, math.pi)):
        sl = _box('slab', -W - 0.4, W + 0.4, 0, 3.45, -0.05, 0.0, wood if side > 0 else under, 0, e)
        sl.location, sl.rotation_euler = (0, y0, 2.14), (slope if side > 0 else slope, 0, rz)
        cols = int((width + 0.8) / 0.165)
        rows = 12
        for c in range(cols + 1):
            for q in range(rows if side > 0 else 0):
                o = _copy(t0, (0, 0, 0))
                o.parent = sl
                o.location = (-W - 0.4 + c * 0.165 + rnd.uniform(-0.006, 0.006), q * 0.29 + 0.31, 0.012 + rnd.uniform(0, 0.008))
                o.rotation_euler = (0.055, 0, rnd.uniform(-0.03, 0.03))
    _tube('ridge', [(-W - 0.45, 1.49, 3.74), (W + 0.45, 1.49, 3.74)], [0.11, 0.11], 16, tile, e)
    for s in (-1, 1):
        _mesh('gable', [(s * W, 0, 2.6), (s * W, 3, 2.6), (s * W, 1.5, 3.66)], [(0, 1, 2)], plaster, False).parent = e
    return e


def palm(x, y, h=6.0, lean=(0.8, 0.1), seed=1, sway=None):
    rnd = random.Random(seed)
    bark = looks.plain('bark', '#7a6450', 0.95, bump=(9, 1.0, 0.05), vary=0.5, vscale=7, grain=(1, 1, 3.0))
    lf = looks.leaf('frond', '#4d8427')
    n = 90
    t = np.linspace(0, 1, n)
    path = np.stack([x + lean[0] * t ** 1.8, y + lean[1] * t ** 1.8, h * t], -1)
    rad = 0.17 - 0.07 * t + 0.10 * np.exp(-t * 16) + 0.012 * (np.arange(n) % 3 == 0)
    _tube('trunk', path, rad, 18, bark)
    top = path[-1]
    fr = []
    for i in range(17):
        V, F = [], []
        a = i * 2.399 + rnd.uniform(-0.2, 0.2)
        up = 0.95 - 1.15 * i / 17 + rnd.uniform(-0.1, 0.1)
        ln = rnd.uniform(2.0, 2.6)
        out = np.array([math.cos(a), math.sin(a), 0])
        m = 46
        u = np.linspace(0, 1, m)
        rib = out[None] * (ln * u * math.cos(up * 0.8))[:, None] + np.array([0, 0, 1.0])[None] * (ln * (math.sin(up) * u - 0.62 * u ** 2.2))[:, None]
        side = np.cross(out, [0, 0, 1.0])
        for j in range(3, m):
            w = 0.52 * math.sin(math.pi * min(1, u[j] * 0.86 + 0.13)) ** 0.7
            tang = rib[j] - rib[j - 1]
            tang /= np.linalg.norm(tang)
            for s in (-1, 1):
                d = side * s * 0.80 + tang * 0.55 + np.array([0, 0, -0.32 - 0.5 * u[j]]) + np.array([rnd.uniform(-0.06, 0.06) for _ in range(3)])
                d /= np.linalg.norm(d)
                b = len(V)
                p0, p1, p2 = rib[j], rib[j] + d * w * 0.5 + np.array([0, 0, 0.02]), rib[j] + d * w - np.array([0, 0, 0.05])
                V += [p0 - tang * 0.018, p0 + tang * 0.018, p1 + tang * 0.020, p1 - tang * 0.020, p2]
                F += [(b, b + 1, b + 2, b + 3), (b + 3, b + 2, b + 4)]
        ob = _mesh('frond', V, F, lf, False)
        ob.location = top
        _tube('rib', rib[:-4] + top, np.linspace(0.028, 0.005, m - 4), 6, lf)
        fr.append((ob, a))
    nut = looks.plain('coconut', '#8a7a2c', 0.5, vary=0.2)
    for i in range(6):
        a = i * 1.05
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.13, location=top + np.array([0.19 * math.cos(a), 0.19 * math.sin(a), -0.17]))
        o = bpy.context.object
        o.scale = (1, 1, 1.2)
        o.data.materials.append(nut)
        bpy.ops.object.shade_smooth()
    return fr


def ground(seed=3):
    rng = np.random.default_rng(seed)
    n = 260
    gx, gy = np.meshgrid(np.linspace(-26, 26, n), np.linspace(-9, 44, n), indexing='ij')
    z = sum(a * np.sin(gx * f1 + p1) * np.sin(gy * f2 + p2) for a, f1, f2, p1, p2 in [(0.018, 0.9, 1.1, 1, 2), (0.010, 2.3, 1.9, 4, 1), (0.006, 5.1, 4.3, 0, 3)])
    z *= smooth(0.2, 1.6, np.abs(gy + 0.1))  # flat where people walk
    m, t, b = looks._mat('earth')
    n1, n2 = looks._noise(t, 0.55, 8), looks._noise(t, 9, 10)
    r = t.nodes.new('ShaderNodeValToRGB')
    e = r.color_ramp.elements
    e[0].position, e[1].position = 0.32, 0.72
    e[0].color, e[1].color = looks._lin('#8d5a35'), looks._lin('#c79663')
    mx = t.nodes.new('ShaderNodeMath')
    mx.operation = 'MULTIPLY_ADD'
    t.links.new(n1.outputs[0], mx.inputs[0])
    mx.inputs[1].default_value = 0.6
    ad = t.nodes.new('ShaderNodeMath')
    ad.operation = 'MULTIPLY'
    t.links.new(n2.outputs[0], ad.inputs[0])
    ad.inputs[1].default_value = 0.42
    t.links.new(ad.outputs[0], mx.inputs[2])
    t.links.new(mx.outputs[0], r.inputs[0])
    t.links.new(r.outputs[0], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.95
    looks._bump(t, b, n2.outputs[0], 0.7, 0.05)
    _mesh('ground', np.stack([gx, gy, z], -1).reshape(-1, 3), grid_faces(n, n, False)[:, ::-1], m)
    # pebbles
    st = looks.plain('pebble', '#8f7a64', 0.8, vary=0.3)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1, location=(0, 0, -50))
    p0 = bpy.context.object
    p0.data.materials.append(st)
    for _ in range(260):
        s = rng.uniform(0.006, 0.026)
        _copy(p0, (rng.uniform(-6, 6), rng.uniform(-2.2, 4.5), s * 0.2), rng.uniform(0, 6), (s * 1.3, s, s * 0.7))
    # tufts of grass, thick along the walls, none on the path
    gm = [looks.leaf('grass', c) for c in ('#6f9433', '#8aa03c', '#557d2b')]
    tufts = []
    for k in range(5):
        V, F = [], []
        for _ in range(34):
            a, l, w = rng.uniform(0, 6.28), rng.uniform(0.07, 0.20), rng.uniform(0.003, 0.006)
            c = rng.normal(0, 0.035, 2)
            o = np.array([math.cos(a), math.sin(a)]) * rng.uniform(0.2, 0.8) * l
            q = np.array([-math.sin(a), math.cos(a)]) * w
            b = len(V)
            V += [(*(c - q), 0), (*(c + q), 0), (*(c + o * 0.35 + q * 0.8), l * 0.6), (*(c + o * 0.35 - q * 0.8), l * 0.6), (*(c + o), l)]
            F += [(b, b + 1, b + 2, b + 3), (b + 3, b + 2, b + 4)]
        ob = _mesh('tuft', V, F, gm[k % 3], False)
        ob.location = (0, 0, -50)
        tufts.append(ob)
    for _ in range(900):
        gxx, gyy = rng.uniform(-13, 13), rng.choice([rng.uniform(0.9, 3.0), rng.uniform(-3.2, -1.1), rng.uniform(3, 12)])
        if rng.random() < 0.35 + 0.65 * abs(math.sin(gxx * 0.9 + gyy)):
            _copy(tufts[rng.integers(5)], (gxx, gyy, 0), rng.uniform(0, 6), rng.uniform(0.6, 1.4))


def pot(x, y, s=1.0):
    clay = looks.plain('clay', '#a04c2a', 0.92, vary=0.25, vscale=5, old=0.75)
    z = np.array([0, 0.01, 0.05, 0.14, 0.22, 0.28, 0.31, 0.335, 0.35, 0.34, 0.30])
    r = np.array([0.001, 0.09, 0.15, 0.185, 0.165, 0.11, 0.085, 0.10, 0.115, 0.095, 0.08])
    a = np.linspace(0, 2 * np.pi, 40, endpoint=False)
    q = np.linspace(0, len(z) - 1, 50)
    cz, cr = curve(np.stack([z, r], -1), 50).T
    v = np.stack([cr[:, None] * np.cos(a), cr[:, None] * np.sin(a), cz[:, None] * np.ones_like(a)], -1) * s + [x, y, 0]
    _mesh('pot', v.reshape(-1, 3), grid_faces(50, 40, True), clay)


def bush(x, y, s, seed, col='#3f6b26'):
    rng = np.random.default_rng(seed)
    m = looks.leaf('bush', col)
    n = int(1500 * s)
    d = rng.normal(size=(n, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    d[:, 2] = np.abs(d[:, 2])
    lump = 1 + 0.22 * np.sin(d[:, 0] * 5 + seed) * np.sin(d[:, 1] * 4 + 1) + 0.16 * np.sin(d[:, 2] * 7 + d[:, 0] * 6)
    p = d * (lump * rng.uniform(0.75, 1.0, n) * s)[:, None] * [1.25, 1.0, 0.95]
    V, F = [], []
    for q, dd in zip(p, d):
        a = np.cross(dd, rng.normal(size=3))
        a /= np.linalg.norm(a)
        c = np.cross(dd, a)
        l = rng.uniform(0.07, 0.13) * (0.7 + 0.3 * s)
        b = len(V)
        V += [q, q + a * l * 0.5 + c * l * 0.27 + dd * l * 0.2, q + a * l + dd * l * 0.1, q + a * l * 0.5 - c * l * 0.27 + dd * l * 0.2]
        F.append((b, b + 1, b + 2, b + 3))
    _mesh('bush', np.array(V) + [x, y, 0], F, m, False)


def light(sun=(0.95, 0.0, -0.55), strength=4.4):
    sc = bpy.context.scene
    w = bpy.data.worlds.new('sky')
    sc.world = w
    w.use_nodes = True
    t = w.node_tree
    bg = t.nodes['Background']
    g = t.nodes.new('ShaderNodeTexGradient')
    co = t.nodes.new('ShaderNodeTexCoord')
    sp = t.nodes.new('ShaderNodeSeparateXYZ')
    r = t.nodes.new('ShaderNodeValToRGB')
    t.links.new(co.outputs['Generated'], sp.inputs[0])
    t.links.new(sp.outputs[2], r.inputs[0])
    e = r.color_ramp.elements
    e[0].position, e[0].color = 0.0, looks._lin('#fbdcae')
    e[1].position, e[1].color = 0.75, looks._lin('#3f86cf')
    k = e.new(0.10)
    k.color = looks._lin('#e9dcc6')
    k = e.new(0.30)
    k.color = looks._lin('#93bfe4')
    # soft clouds
    mp = t.nodes.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (1.6, 1.6, 5.5)
    n = t.nodes.new('ShaderNodeTexNoise')
    n.inputs['Scale'].default_value, n.inputs['Detail'].default_value = 1.7, 8
    t.links.new(co.outputs['Generated'], mp.inputs[0])
    t.links.new(mp.outputs[0], n.inputs[0])
    cr = t.nodes.new('ShaderNodeValToRGB')
    cr.color_ramp.elements[0].position, cr.color_ramp.elements[1].position = 0.52, 0.72
    t.links.new(n.outputs[0], cr.inputs[0])
    mx = t.nodes.new('ShaderNodeMixRGB')
    mx.inputs[2].default_value = looks._lin('#fff3e2')
    t.links.new(cr.outputs[0], mx.inputs[0])
    t.links.new(r.outputs[0], mx.inputs[1])
    tint = t.nodes.new('ShaderNodeMixRGB'); tint.name = 'tint'; tint.blend_type = 'MULTIPLY'      # the hour of the day colours the sky
    tint.inputs[0].default_value = 1; tint.inputs[2].default_value = (1, 1, 1, 1)
    t.links.new(mx.outputs[0], tint.inputs[1]); t.links.new(tint.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 0.95
    l = bpy.data.lights.new('sun', 'SUN')
    l.energy, l.angle, l.color = strength, 0.05, (1.0, 0.80, 0.56)
    o = bpy.data.objects.new('sun', l)
    o.rotation_euler = sun
    sc.collection.objects.link(o)
    return o


def build():
    ground()
    house(-3.4, 5.0, '#e9c98f', 4.6, 1)
    house(2.6, 5.6, '#a9cfd0', 4.4, 2)
    house(8.4, 5.2, '#e8a98b', 4.6, 3)
    house(-9.4, 5.6, '#cfd6a4', 4.4, 4)
    fr = palm(-0.55, 4.2, 5.8, (0.7, -0.2), 5) + palm(5.6, 4.4, 6.6, (-0.9, 0.2), 6) + palm(-6.4, 7.5, 7.4, (0.8, 0), 8)
    palm(12, 14, 8, (-1, 0), 9)
    palm(-13, 13, 8, (1, 0), 10)
    for i, (x, y, s) in enumerate([(-0.4, 5.4, 0.7), (5.5, 6.2, 0.8), (-6.6, 6.6, 0.9), (-1.0, 11, 2.2), (3.5, 13, 2.6), (-7, 13, 2.6), (9, 13, 2.5), (14, 11, 2.4), (-14, 11, 2.4)]):
        bush(x, y, s, i, ['#3f6b26', '#55802d', '#476f33'][i % 3])
    pot(-1.35, 3.1, 1.0)
    pot(-0.98, 2.9, 0.75)
    pot(4.4, 3.6, 1.05)
    return fr
