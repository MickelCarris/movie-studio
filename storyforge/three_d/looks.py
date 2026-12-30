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


def skin(name='skin', col=None):
    """Painted skin (Col) or one colour; light goes a little way in."""
    m, t, b = _mat(name)
    if col is None:
        a = t.nodes.new('ShaderNodeVertexColor')
        a.layer_name = 'Col'
        t.links.new(a.outputs[0], b.inputs['Base Color'])
    else:
        b.inputs['Base Color'].default_value = _lin(col)
    b.inputs['Roughness'].default_value = 0.42
    b.inputs['Subsurface Weight'].default_value = 0.22
    b.inputs['Subsurface Radius'].default_value = (1.0, 0.32, 0.16)
    b.inputs['Subsurface Scale'].default_value = 0.012
    b.inputs['Coat Weight'].default_value = 0.08
    b.inputs['Coat Roughness'].default_value = 0.35
    n = _noise(t, 420, 2)
    _bump(t, b, n.outputs[0], 0.08, 0.001)
    return m


def hair(name='hair', col='#17100d', stretch=(170, 2.2, 1)):
    m, t, b = _mat(name)
    n = _noise(t, 1, 3, stretch, 'UV')
    r = t.nodes.new('ShaderNodeValToRGB')
    r.color_ramp.elements[0].position = 0.35
    r.color_ramp.elements[1].position = 0.75
    c = _lin(col)
    r.color_ramp.elements[0].color = (*[x * 0.55 for x in c[:3]], 1)
    r.color_ramp.elements[1].color = (*[min(1, x * 2.6 + 0.006) for x in c[:3]], 1)
    t.links.new(n.outputs[0], r.inputs[0])
    t.links.new(r.outputs[0], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.34
    b.inputs['Anisotropic'].default_value = 0.6
    b.inputs['Sheen Weight'].default_value = 0.15
    _bump(t, b, n.outputs[0], 0.75, 0.006)
    return m


def cloth(name, col, col2=None, edge=0.0, weave=900):
    """Woven cloth; col2: a band at the end of the piece (edge: its share)."""
    m, t, b = _mat(name)
    if col2:
        co = t.nodes.new('ShaderNodeTexCoord')
        s = t.nodes.new('ShaderNodeSeparateXYZ')
        t.links.new(co.outputs['UV'], s.inputs[0])
        r = t.nodes.new('ShaderNodeValToRGB')
        r.color_ramp.interpolation = 'CONSTANT'
        e = r.color_ramp.elements
        e[0].color, e[1].color = _lin(col), _lin(col2)
        e[1].position = 1 - edge
        g = e.new(1 - edge - 0.018)
        g.color = _lin('#f3cf5a')
        t.links.new(s.outputs[1], r.inputs[0])
        t.links.new(r.outputs[0], b.inputs['Base Color'])
    else:
        b.inputs['Base Color'].default_value = _lin(col)
    b.inputs['Roughness'].default_value = 0.72
    b.inputs['Sheen Weight'].default_value = 0.35
    n = _noise(t, weave, 1)
    _bump(t, b, n.outputs[0], 0.18, 0.001)
    return m


def plain(name, col, rough=0.5, metal=0.0, coat=0.0, bump=None, vary=0.0, vscale=3):
    m, t, b = _mat(name)
    c = _lin(col)
    b.inputs['Base Color'].default_value = c
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    b.inputs['Coat Weight'].default_value = coat
    b.inputs['Coat Roughness'].default_value = 0.03
    if vary:
        n = _noise(t, vscale, 8)
        r = t.nodes.new('ShaderNodeValToRGB')
        r.color_ramp.elements[0].position = 0.3
        r.color_ramp.elements[1].position = 0.7
        r.color_ramp.elements[0].color = (*[x * (1 - vary) for x in c[:3]], 1)
        r.color_ramp.elements[1].color = (*[min(1, x * (1 + vary)) for x in c[:3]], 1)
        t.links.new(n.outputs[0], r.inputs[0])
        t.links.new(r.outputs[0], b.inputs['Base Color'])
    if bump:
        n = _noise(t, bump[0], 8)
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
