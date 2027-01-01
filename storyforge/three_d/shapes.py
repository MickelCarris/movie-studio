"""Shapes made of numbers: every part of a figure is a grid of points that is
worked out anew for each picture, so anything can bend and nothing tears."""
import numpy as np, bpy


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bell(x, z, cx, cz, sx, sz):
    return np.exp(-((x - cx) / sx) ** 2 - ((z - cz) / sz) ** 2)


def grid_faces(n, m, wrap):
    """n rows of m points; wrap: each row is a ring."""
    i = np.arange(n - 1)[:, None]
    j = np.arange(m if wrap else m - 1)[None, :]
    k = (j + 1) % m
    return np.stack([i * m + j, i * m + k, (i + 1) * m + k, (i + 1) * m + j], -1).reshape(-1, 4)


class Part:
    """A grid mesh that can be given new points for every picture."""

    def __init__(self, name, n, m, wrap, mat, col=False):
        self.n, self.m = n, m
        f = grid_faces(n, m, wrap)
        me = self.me = bpy.data.meshes.new(name)
        me.vertices.add(n * m)
        me.loops.add(len(f) * 4)
        me.polygons.add(len(f))
        me.loops.foreach_set('vertex_index', f.ravel().astype(np.int32))
        me.polygons.foreach_set('loop_start', np.arange(0, len(f) * 4, 4, dtype=np.int32))
        me.polygons.foreach_set('use_smooth', np.ones(len(f), bool))
        uv = me.uv_layers.new(name='UVMap')
        ii, jj = f // m, f % m
        if wrap:  # the last column closes the ring at 1, not back at 0
            jj = jj.copy()
            jj[:, 1:3][jj[:, 1:3] == 0] = m
        uv.data.foreach_set('uv', np.stack([jj / (m if wrap else m - 1), ii / (n - 1)], -1).astype(np.float32).ravel())
        if col:
            me.color_attributes.new('Col', 'FLOAT_COLOR', 'POINT')
        me.attributes.new('rest', 'FLOAT_VECTOR', 'POINT')
        self.first = True
        me.materials.append(mat)
        self.ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(self.ob)
        me.update(calc_edges=True)

    def set(self, p, col=None):
        self.me.vertices.foreach_set('co', np.asarray(p, np.float32).reshape(-1))
        if self.first:  # pores and threads belong to the place on the body, they do not swim
            self.me.attributes['rest'].data.foreach_set('vector', np.asarray(p, np.float32).reshape(-1))
            self.first = False
        if col is not None:
            c = np.concatenate([np.asarray(col, np.float32).reshape(-1, 3), np.ones((self.n * self.m, 1), np.float32)], 1)
            self.me.color_attributes['Col'].data.foreach_set('color', c.ravel())
        self.me.update()


class Strands:
    """Real hairs: count curves of n points each."""

    def __init__(self, name, count, n, mat):
        self.count, self.n = count, n
        d = self.d = bpy.data.hair_curves.new(name)
        d.add_curves([n] * count)
        d.materials.append(mat)
        self.ob = bpy.data.objects.new(name, d)
        bpy.context.scene.collection.objects.link(self.ob)

    def set(self, p, rad):
        self.d.points.foreach_set('position', np.asarray(p, np.float32).reshape(-1))
        self.d.points.foreach_set('radius', np.broadcast_to(np.asarray(rad, np.float32), (self.count, self.n)).ravel().copy())
        self.d.update_tag()


def curve(pts, n):
    """A soft line through the points (Catmull-Rom)."""
    p = np.asarray(pts, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    t = np.linspace(0, len(p) - 3 - 1e-6, n)
    i = t.astype(int)
    f = (t - i)[:, None]
    a, b, c, d = p[i], p[i + 1], p[i + 2], p[i + 3]
    return 0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)


def frames(path, side=(1, 0, 0)):
    t = np.gradient(path, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9
    u = np.empty_like(t)
    v = np.asarray(side, float)
    for i in range(len(t)):
        v = v - t[i] * (v @ t[i])
        v /= np.linalg.norm(v) + 1e-9
        u[i] = v
    return t, u, np.cross(t, u)


def tube(path, rad, m, side=(1, 0, 0), flat=1.0, caps=True):
    """Rings round a path. rad: one per point. Rounded ends."""
    path, rad = np.asarray(path, float), np.asarray(rad, float) * np.ones(len(path))
    t, u, w = frames(path, side)
    if caps:
        k = 5
        a = np.linspace(0, np.pi / 2, k + 1)[:-1]
        s0 = path[0] - t[0] * (np.cos(a) * rad[0])[:, None]
        s1 = path[-1] + t[-1] * (np.sin(np.linspace(0, np.pi / 2, k + 1)[1:]) * rad[-1])[:, None]
        path = np.vstack([s0, path, s1])
        rad = np.concatenate([np.sin(a) * rad[0] + 1e-5, rad, np.cos(np.linspace(0, np.pi / 2, k + 1)[1:]) * rad[-1] + 1e-5])
        u = np.vstack([np.repeat(u[:1], k, 0), u, np.repeat(u[-1:], k, 0)])
        w = np.vstack([np.repeat(w[:1], k, 0), w, np.repeat(w[-1:], k, 0)])
    f = np.linspace(0, 2 * np.pi, m, endpoint=False)
    return path[:, None] + rad[:, None, None] * (np.cos(f)[None, :, None] * u[:, None] + flat * np.sin(f)[None, :, None] * w[:, None])


def rot(axis, a):
    c, s = np.cos(a), np.sin(a)
    return np.array({'x': [[1, 0, 0], [0, c, -s], [0, s, c]], 'y': [[c, 0, s], [0, 1, 0], [-s, 0, c]], 'z': [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[axis])


def bend_joint(a, b, l1, l2, pole):
    """The elbow or knee between a and b, on the side of pole."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    L = min(np.linalg.norm(d), (l1 + l2) * 0.999)
    d = d / (np.linalg.norm(d) + 1e-9)
    b = a + d * L
    x = (l1 ** 2 - l2 ** 2 + L ** 2) / (2 * L)
    h = np.sqrt(max(0, l1 ** 2 - x ** 2))
    p = np.asarray(pole, float)
    p = p - d * (p @ d)
    p /= np.linalg.norm(p) + 1e-9
    return a + d * x + p * h, b
