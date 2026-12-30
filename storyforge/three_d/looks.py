"""What things are made of."""
import bpy


def _mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    return m, m.node_tree, m.node_tree.nodes['Principled BSDF']


def _lin(c):
    if isinstance(c, str):
        c = [int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return (*[x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c], 1)


def _bump(t, b, height, strength, dist):
    n = t.nodes.new('ShaderNodeBump')
    n.inputs['Strength'].default_value = strength
    n.inputs['Distance'].default_value = dist
    t.links.new(height, n.inputs['Height'])
    t.links.new(n.outputs[0], b.inputs['Normal'])


def _noise(t, scale, detail=4, stretch=None, coord='Object'):
    co = t.nodes.new('ShaderNodeTexCoord')
    n = t.nodes.new('ShaderNodeTexNoise')
    n.inputs['Scale'].default_value = scale
    n.inputs['Detail'].default_value = detail
    if stretch:
        mp = t.nodes.new('ShaderNodeMapping')
        mp.inputs['Scale'].default_value = stretch
        t.links.new(co.outputs[coord], mp.inputs[0])
        t.links.new(mp.outputs[0], n.inputs['Vector'])
    else:
        t.links.new(co.outputs[coord], n.inputs['Vector'])
    return n


def _rest(t, scale, detail=4, rough=0.5, stretch=None):
    a = t.nodes.new('ShaderNodeAttribute')
    a.attribute_name = 'rest'
    n = t.nodes.new('ShaderNodeTexNoise')
    n.inputs['Scale'].default_value, n.inputs['Detail'].default_value, n.inputs['Roughness'].default_value = scale, detail, rough
    if stretch:
        mp = t.nodes.new('ShaderNodeMapping')
        mp.inputs['Scale'].default_value = stretch
        t.links.new(a.outputs['Vector'], mp.inputs[0])
        t.links.new(mp.outputs[0], n.inputs['Vector'])
    else:
        t.links.new(a.outputs['Vector'], n.inputs['Vector'])
    return n.outputs[0]


def _math(t, op, a, b, c=None):
    m = t.nodes.new('ShaderNodeMath')
    m.operation = op
    for k, v in enumerate((a, b, c)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            m.inputs[k].default_value = v
        else:
            t.links.new(v, m.inputs[k])
    return m.outputs[0]


def _mix(t, f, a, b, mode='MIX'):
    m = t.nodes.new('ShaderNodeMixRGB')
    m.blend_type = mode
    for k, v in enumerate((f, a, b)):
        if isinstance(v, (int, float, tuple)):
            m.inputs[k].default_value = v
        else:
            t.links.new(v, m.inputs[k])
    return m.outputs[0]


def _ramp(t, x, a, b, ca=(0, 0, 0, 1), cb=(1, 1, 1, 1)):
    r = t.nodes.new('ShaderNodeValToRGB')
    e = r.color_ramp.elements
    e[0].position, e[1].position, e[0].color, e[1].color = a, b, ca, cb
    t.links.new(x, r.inputs[0])
    return r.outputs[0]


def skin(name='skin', col=None):
    """Living skin: never one colour, matt with a little oil here and there,
    pores, and light that goes in and comes out redder."""
    m, t, b = _mat(name)
    if col is None:
        a = t.nodes.new('ShaderNodeVertexColor')
        a.layer_name = 'Col'
        c = a.outputs[0]
    else:
        rgb = t.nodes.new('ShaderNodeRGB')
        rgb.outputs[0].default_value = _lin(col)
        c = rgb.outputs[0]
    blot = _ramp(t, _rest(t, 13, 6, 0.6), 0.36, 0.66, (0.80, 0.76, 0.74, 1), (1.12, 1.10, 1.06, 1))
    c = _mix(t, 0.75, c, blot, 'MULTIPLY')
    red = _ramp(t, _rest(t, 38, 3), 0.50, 0.70, (1, 1, 1, 1), (1.10, 0.88, 0.84, 1))
    c = _mix(t, 0.55, c, red, 'MULTIPLY')
    mole = _ramp(t, _rest(t, 260, 1), 0.70, 0.78, (1, 1, 1, 1), (0.72, 0.62, 0.58, 1))
    c = _mix(t, 0.5, c, mole, 'MULTIPLY')
    t.links.new(c, b.inputs['Base Color'])
    t.links.new(_math(t, 'MULTIPLY_ADD', _rest(t, 24, 4), 0.42, 0.34), b.inputs['Roughness'])
    b.inputs['Specular IOR Level'].default_value = 0.32
    b.inputs['Subsurface Weight'].default_value = 0.18
    b.inputs['Subsurface Radius'].default_value = (1.0, 0.36, 0.20)
    b.inputs['Subsurface Scale'].default_value = 0.008
    b.inputs['Sheen Weight'].default_value = 0.16   # the down on a child's face
    b.inputs['Sheen Roughness'].default_value = 0.4
    b.inputs['Sheen Tint'].default_value = (1.0, 0.80, 0.66, 1)
    h = _math(t, 'MULTIPLY_ADD', _rest(t, 620, 2, 0.7), 0.6, _math(t, 'MULTIPLY', _rest(t, 90, 4), 0.8))
    _bump(t, b, h, 0.55, 0.0020)
    return m


def hair(name='hair', col='#17100d', stretch=None):
    """What lies under the strands: only darkness."""
    m, t, b = _mat(name)
    b.inputs['Base Color'].default_value = _lin('#0b0706')
    b.inputs['Roughness'].default_value = 0.9
    b.inputs['Specular IOR Level'].default_value = 0.05
    return m


def strands(name='strands', melanin=0.93, rough=0.32):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    h = t.nodes.new('ShaderNodeBsdfHairPrincipled')
    h.parametrization = 'MELANIN'
    h.inputs['Melanin'].default_value = melanin
    h.inputs['Melanin Redness'].default_value = 0.45
    h.inputs['Roughness'].default_value = rough
    h.inputs['Radial Roughness'].default_value = 0.5
    h.inputs['Random Color'].default_value = 0.35
    h.inputs['Random Roughness'].default_value = 0.4
    t.links.new(h.outputs[0], t.nodes['Material Output'].inputs[0])
    return m


def cloth(name, col, col2=None, edge=0.0, prints=None, threads=(420, 200)):
    """Hand-loom cotton: threads that are not all alike, worn soft, a small
    block print (prints: colour) and a woven border at the end (edge)."""
    m, t, b = _mat(name)
    co = t.nodes.new('ShaderNodeTexCoord')
    sp = t.nodes.new('ShaderNodeSeparateXYZ')
    t.links.new(co.outputs['UV'], sp.inputs[0])
    u, v = sp.outputs[0], sp.outputs[1]
    c = t.nodes.new('ShaderNodeRGB')
    c.outputs[0].default_value = _lin(col)
    c = c.outputs[0]
    if prints:
        n, k = 34, 15
        row = _math(t, 'FLOOR', _math(t, 'MULTIPLY', v, k), 0)
        x = _math(t, 'SUBTRACT', _math(t, 'FRACT', _math(t, 'MULTIPLY_ADD', u, n, _math(t, 'MULTIPLY', row, 0.5)), 0), 0.5)
        y = _math(t, 'SUBTRACT', _math(t, 'FRACT', _math(t, 'MULTIPLY', v, k), 0), 0.5)
        ang = _math(t, 'ARCTAN2', y, x)
        pet = _math(t, 'MULTIPLY_ADD', _math(t, 'COSINE', _math(t, 'MULTIPLY', ang, 5), 0), 0.05, 0.17)
        rad = _math(t, 'SQRT', _math(t, 'ADD', _math(t, 'MULTIPLY', x, x), _math(t, 'MULTIPLY', y, y)), 0)
        inside = _math(t, 'LESS_THAN', rad, pet)
        core = _math(t, 'LESS_THAN', rad, 0.05)
        ink = _math(t, 'MULTIPLY', _math(t, 'SUBTRACT', inside, core), _ramp(t, _rest(t, 150, 4), 0.30, 0.45))
        c = _mix(t, _math(t, 'MULTIPLY', ink, 0.85), c, _lin(prints))
    if col2:
        c = _mix(t, _math(t, 'GREATER_THAN', v, 1 - edge), c, _lin(col2))
        for a, w, k in ((1 - edge - 0.012, 0.010, '#8f2412'), (1 - edge * 0.78, 0.010, '#e2b64a'), (1 - edge * 0.30, 0.016, '#e2b64a')):
            band = _math(t, 'LESS_THAN', _math(t, 'ABSOLUTE', _math(t, 'SUBTRACT', v, a), 0), w / 2)
            c = _mix(t, band, c, _lin(k))
    worn = _ramp(t, _rest(t, 9, 8, 0.65), 0.32, 0.70, (0.74, 0.72, 0.70, 1), (1.10, 1.09, 1.06, 1))
    c = _mix(t, 0.8, c, worn, 'MULTIPLY')
    # threads: two waves crossing, thick and thin
    slub = _rest(t, 60, 5)
    warp = _math(t, 'SINE', _math(t, 'MULTIPLY_ADD', u, threads[0] * 6.283, _math(t, 'MULTIPLY', slub, 5)), 0)
    weft = _math(t, 'SINE', _math(t, 'MULTIPLY_ADD', v, threads[1] * 6.283, _math(t, 'MULTIPLY', slub, 5)), 0)
    th = _math(t, 'MULTIPLY', warp, weft)
    c = _mix(t, 0.30, c, _ramp(t, _math(t, 'MULTIPLY_ADD', th, 0.5, 0.5), 0.1, 0.9, (0.70, 0.68, 0.66, 1), (1.12, 1.12, 1.12, 1)), 'MULTIPLY')
    t.links.new(c, b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.92
    b.inputs['Specular IOR Level'].default_value = 0.12
    b.inputs['Sheen Weight'].default_value = 0.30
    b.inputs['Sheen Roughness'].default_value = 0.55
    h = _math(t, 'ADD', _math(t, 'MULTIPLY', th, 0.22), _math(t, 'MULTIPLY', _rest(t, 34, 6, 0.62), 2.6))
    _bump(t, b, h, 0.42, 0.0022)
    # thin: the sun shines a little through it
    tr = t.nodes.new('ShaderNodeBsdfTranslucent')
    t.links.new(c, tr.inputs[0])
    mx = t.nodes.new('ShaderNodeMixShader')
    mx.inputs[0].default_value = 0.16
    t.links.new(b.outputs[0], mx.inputs[1])
    t.links.new(tr.outputs[0], mx.inputs[2])
    t.links.new(mx.outputs[0], t.nodes['Material Output'].inputs[0])
    return m


def plain(name, col, rough=0.5, metal=0.0, coat=0.0, bump=None, vary=0.0, vscale=3, old=0.0, grain=None):
    """One material. old: how weathered (stains, dust from the ground, worn
    paint); grain: stretch of the noise, for wood."""
    m, t, b = _mat(name)
    c = _lin(col)
    b.inputs['Base Color'].default_value = c
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    b.inputs['Coat Weight'].default_value = coat
    b.inputs['Coat Roughness'].default_value = 0.03
    out = None
    if vary:
        n = _noise(t, vscale, 8, grain)
        out = _ramp(t, n.outputs[0], 0.3, 0.7, (*[x * (1 - vary) for x in c[:3]], 1), (*[min(1, x * (1 + vary)) for x in c[:3]], 1))
    if old:
        if out is None:
            r = t.nodes.new('ShaderNodeRGB')
            r.outputs[0].default_value = c
            out = r.outputs[0]
        g = t.nodes.new('ShaderNodeNewGeometry')
        sp = t.nodes.new('ShaderNodeSeparateXYZ')
        t.links.new(g.outputs['Position'], sp.inputs[0])

        def noise(scale, stretch=(1, 1, 1), d=9):
            mp = t.nodes.new('ShaderNodeMapping')
            mp.inputs['Scale'].default_value = stretch
            t.links.new(g.outputs['Position'], mp.inputs[0])
            n = t.nodes.new('ShaderNodeTexNoise')
            n.inputs['Scale'].default_value, n.inputs['Detail'].default_value, n.inputs['Roughness'].default_value = scale, d, 0.62
            t.links.new(mp.outputs[0], n.inputs[0])
            return n.outputs[0]

        big, fine = noise(1.3), noise(11)
        # rain has run down here
        run = _ramp(t, noise(4.5, (1.6, 1.6, 0.10)), 0.48, 0.74)
        out = _mix(t, _math(t, 'MULTIPLY', run, 0.55 * old), out, tuple(x * 0.42 for x in c[:3]) + (1,))
        out = _mix(t, 0.85 * old, out, _ramp(t, big, 0.33, 0.68, (0.62, 0.59, 0.55, 1), (1.12, 1.11, 1.08, 1)), 'MULTIPLY')
        chip = _ramp(t, fine, 0.60, 0.66)
        out = _mix(t, _math(t, 'MULTIPLY', chip, 0.45 * old), out, _lin('#a98c6d'))
        # earth splashed up from the street
        low = _ramp(t, _math(t, 'MULTIPLY_ADD', fine, 0.35, sp.outputs[2]), 0.14, 0.52, (1, 1, 1, 1), (0, 0, 0, 1))
        out = _mix(t, _math(t, 'MULTIPLY', low, 0.75 * old), out, _lin('#8f6440'))
        b.inputs['Specular IOR Level'].default_value = 0.25
        t.links.new(_math(t, 'MULTIPLY_ADD', fine, 0.5, rough - 0.2), b.inputs['Roughness'])
        _bump(t, b, _math(t, 'ADD', fine, _math(t, 'MULTIPLY', noise(60), 0.35)), 0.55, 0.02)
    if out is not None:
        t.links.new(out, b.inputs['Base Color'])
    if bump and not old:
        n = _noise(t, bump[0], 8, grain)
        _bump(t, b, n.outputs[0], bump[1], bump[2])
    return m


def painted(name, rough=0.05, coat=1.0):
    m, t, b = _mat(name)
    a = t.nodes.new('ShaderNodeVertexColor')
    a.layer_name = 'Col'
    t.links.new(a.outputs[0], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough
    b.inputs['Coat Weight'].default_value = coat
    b.inputs['Coat Roughness'].default_value = 0.02
    return m


def leaf(name, col):
    m, t, b = _mat(name)
    b.inputs['Base Color'].default_value = _lin(col)
    b.inputs['Roughness'].default_value = 0.45
    tr = t.nodes.new('ShaderNodeBsdfTranslucent')
    tr.inputs[0].default_value = tuple(min(1, x * 1.6) for x in _lin(col)[:3]) + (1,)
    mx = t.nodes.new('ShaderNodeMixShader')
    mx.inputs[0].default_value = 0.35
    t.links.new(b.outputs[0], mx.inputs[1])
    t.links.new(tr.outputs[0], mx.inputs[2])
    t.links.new(mx.outputs[0], t.nodes['Material Output'].inputs[0])
    return m


def lin(c):
    return _lin(c)[:3]
