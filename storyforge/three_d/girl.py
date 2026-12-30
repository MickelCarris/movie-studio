"""Malli in 3D. Metres; she looks towards -Y; feet at z = 0."""
import numpy as np
from shapes import *
import looks

H = 1.25
R = 0.158  # head
HEAD_Z = 1.045
SHOULDER = (0.093, 0.0, 0.812)
HIP = (0.047, 0.0, 0.50)
UPPER, FORE = 0.158, 0.150
THIGH, SHIN = 0.232, 0.226


class Pose:
    """Everything that can move. Angles in radians."""

    def __init__(self, **k):
        self.x = self.y = self.turn = 0.0  # where, and which way
        self.lift = 0.0                    # hips up or down
        self.lean = self.sway = self.twist = 0.0
        self.nod = self.shake = self.tilt = 0.0  # head
        self.mouth = 0.0
        self.wide = 0.0  # mouth: -1 round .. 1 wide
        self.smile = 0.5
        self.blink = 0.0
        self.look = (0.0, 0.0)
        self.brow = 0.0  # -1 worried .. 1 raised
        self.hands = {1: (0.17, -0.01, 0.50), -1: (-0.17, -0.01, 0.50)}  # from the feet, before the body leans
        self.feet = {1: (0.055, 0.0, 0.0, 0.0), -1: (-0.055, 0.0, 0.0, 0.0)}  # x, y, z, toe up
        self.curl = {1: 0.35, -1: 0.35}
        self.skirt = (0.0, 0.0)
        self.t = 0.0
        self.__dict__.update(k)


def head_shape(dx, dy, dz, p):
    """Points of the head for directions; and their colours."""
    front = smooth(0.05, 0.55, -dy)
    x, z = dx, dz
    r = np.ones_like(dx)
    ax = np.abs(x)
    r += front * 0.050 * bell(ax, z, 0.46, -0.34, 0.26, 0.24)            # cheeks
    r += front * 0.040 * bell(x, z, 0, -0.80, 0.22, 0.16)               # chin
    r -= front * 0.075 * bell(ax, z, 0.36, 0.045, 0.20, 0.17)           # eye hollows
    r += front * 0.018 * bell(ax, z, 0.34, 0.33, 0.24, 0.10)            # brows
    r += front * 0.030 * bell(x, z, 0, 0.02, 0.07, 0.20)                # bridge of the nose
    r += front * 0.105 * bell(x, z, 0, -0.185, 0.085, 0.080)            # tip
    r += front * 0.050 * bell(ax, z, 0.085, -0.215, 0.050, 0.045)       # wings
    r -= front * 0.030 * bell(ax, z, 0.045, -0.262, 0.022, 0.016)       # nostrils
    r += front * 0.030 * bell(x, z, 0, -0.45, 0.24, 0.15)               # round the mouth
    # the mouth: a real opening, lips round it
    o = np.clip(p.mouth, 0, 1)
    w = 0.185 * (1 + 0.22 * p.wide + 0.16 * p.smile) * (1 - 0.10 * o)
    q = np.clip(x / w, -1, 1)
    arch = np.sqrt(np.clip(1 - q ** 2, 0, 1))
    mid = -0.455 + p.smile * 0.055 * (q ** 2 - 0.25)
    up = mid + 0.030 * o * arch
    dn = mid - (0.004 + 0.205 * o) * arch
    inside = smooth(-0.004, 0.010, np.minimum(up - z, z - dn)) * (np.abs(x) < w) * front if o > 0.02 else np.zeros_like(x)
    taper = np.sqrt(np.clip(1 - (x / (w * 1.06)) ** 2, 0, 1))
    bow = 1 - 0.30 * bell(x, 0, 0, 0, 0.022, 1)
    lu = np.exp(-((z - up - 0.020 * taper) / 0.019) ** 2) * taper * bow
    ld = np.exp(-((z - dn + 0.025 * taper) / 0.024) ** 2) * taper
    lips = np.clip(np.maximum(lu, ld), 0, 1) * front
    r += 0.026 * lips - 0.30 * inside
    line = np.exp(-((z - mid) / 0.007) ** 2) * taper * front * (o <= 0.02)
    r -= 0.020 * line
    corner = bell(ax, z, w * 1.07, mid.max() if np.ndim(mid) else mid, 0.030, 0.035) * front
    r -= 0.014 * corner * (0.4 + p.smile)
    drop = 0.055 * o * smooth(-0.30, -0.75, z) * front                  # the jaw goes down
    # the skull is narrower at the jaw
    nx = 0.96 - 0.15 * smooth(-0.10, -0.95, z)
    pts = np.stack([dx * r * nx, dy * r * (0.97 - 0.05 * smooth(-0.2, -0.9, z)), dz * r * 1.03 - drop], -1) * R
    # colours
    sk = np.array(looks.lin('#9c5f3e'))
    col = np.ones(dx.shape + (3,)) * sk

    def paint(c, a):
        nonlocal col
        col = col * (1 - a[..., None]) + np.array(looks.lin(c)) * a[..., None]

    paint('#b3573f', 0.45 * front * bell(ax, z, 0.55, -0.28, 0.21, 0.17))
    paint('#a9583f', 0.40 * front * bell(x, z, 0, -0.19, 0.10, 0.08))
    paint('#7a452d', 0.35 * front * bell(ax, z, 0.36, 0.05, 0.25, 0.20))
    paint('#a2433f', 0.80 * np.clip(lips * 1.5, 0, 1))
    paint('#4c1f1a', 0.75 * line)
    paint('#5a2018', np.clip(inside * 2, 0, 1))
    paint('#2a0b0a', smooth(0.5, 1.0, inside) * 0.85)
    paint('#b3122b', smooth(0.036, 0.028, np.hypot(x, z - 0.36)) * front)  # pottu
    return pts, col


class Girl:
    def __init__(self):
        M = self.mats = dict(
            head=looks.skin('head'), skin=looks.skin('limbs', '#9c5f3e'), hair=looks.hair(), braid=looks.hair('braid', stretch=(34, 60, 1)),
            eye=looks.painted('eye'), lash=looks.plain('lash', '#0d0807', 0.6), dress=looks.cloth('dress', '#f0ad17', '#c8391c', 0.10),
            sleeve=looks.cloth('sleeve', '#f0ad17', '#c8391c', 0.16), gold=looks.plain('gold', '#e8b13c', 0.22, 1.0), ribbon=looks.cloth('ribbon', '#d42f2a'),
            teeth=looks.plain('teeth', '#f4efe4', 0.25, coat=0.5), tongue=looks.plain('tongue', '#b9525a', 0.4), nail=looks.plain('nail', '#b98068', 0.3))
        # head: rings round the nose, closer together on the face
        self.hn, self.hm = 230, 220
        a = np.pi * np.linspace(0.0004, 1, self.hn) ** 1.35
        f = np.linspace(0, 2 * np.pi, self.hm, endpoint=False)
        A, F = np.meshgrid(a, f, indexing='ij')
        ca, sa = np.cos(A), np.sin(A)
        # the middle of the rings sits a little below the eyes
        d = np.stack([sa * np.cos(F), -ca, sa * np.sin(F)], -1) @ rot('x', -0.22).T
        self.hd = d
        P = self.p = {}
        P['head'] = Part('head', self.hn, self.hm, True, M['head'], True)
        for s in (1, -1):
            P['eye', s] = Part('eye', 48, 48, True, M['eye'], True)
            P['lid', s] = Part('lid', 26, 40, False, M['skin'])
            P['lidlow', s] = Part('lidlow', 16, 40, False, M['skin'])
            P['lash', s] = Part('lash', 34, 8, True, M['lash'])
            P['brow', s] = Part('brow', 34, 10, True, M['lash'])
            P['ear', s] = Part('ear', 40, 14, True, M['skin'])
            P['earin', s] = Part('earin', 24, 24, True, M['skin'])
            P['ring', s] = Part('jhumka', 20, 20, True, M['gold'])
            for k in range(3):
                P['braid', s, k] = Part('braid', 190, 12, True, M['braid'])
            P['tie', s] = Part('tie', 14, 16, True, M['ribbon'])
            P['bow', s] = Part('bow', 26, 18, True, M['ribbon'])
            P['bow2', s] = Part('bow2', 26, 18, True, M['ribbon'])
            P['tuft', s] = Part('tuft', 30, 16, True, M['braid'])
            P['arm', s] = Part('arm', 60, 24, True, M['skin'])
            P['sleeve', s] = Part('sleeve', 26, 40, True, M['sleeve'])
            P['palm', s] = Part('palm', 24, 20, True, M['skin'])
            for k in range(5):
                P['finger', s, k] = Part('finger', 24, 12, True, M['skin'])
            for k in range(3):
                P['bangle', s, k] = Part('bangle', 28, 8, True, M['gold'])
            P['leg', s] = Part('leg', 70, 26, True, M['skin'])
            P['foot', s] = Part('foot', 40, 26, True, M['skin'])
            P['anklet', s] = Part('anklet', 30, 8, True, M['gold'])
            for k in range(5):
                P['toe', s, k] = Part('toe', 16, 10, True, M['skin'])
        P['hair'] = Part('hair', 90, 200, True, M['hair'])
        P['teeth'] = Part('teeth', 10, 30, False, M['teeth'])
        P['tongue'] = Part('tongue', 20, 20, True, M['tongue'])
        P['neck'] = Part('neck', 24, 28, True, M['skin'])
        P['dress'] = Part('dress', 120, 220, True, M['dress'])
        P['chain'] = Part('chain', 60, 8, True, M['gold'])

    def pose(self, p):
        P = self.p
        root = rot('z', p.turn)
        at = np.array([p.x, p.y, 0.0])
        hipc = np.array([0, 0, HIP[2] + p.lift])
        B = rot('z', p.twist) @ rot('y', p.sway) @ rot('x', p.lean)

        def world(v):
            return np.asarray(v) @ root.T + at

        def body(v):  # leaning with the back; more the higher up
            v = np.asarray(v, float)
            return (v - [0, 0, HIP[2]]) @ B.T + hipc

        N = body([0, 0.012, 0.845])
        HM = B @ rot('z', p.shake) @ rot('y', p.tilt) @ rot('x', p.nod)

        def head(v):  # v from the middle of the head
            return world((np.asarray(v, float) + [0, -0.012, HEAD_Z - 0.845]) @ HM.T + N)

        d = self.hd
        pts, col = head_shape(d[..., 0], d[..., 1], d[..., 2], p)
        P['head'].set(head(pts), col)
        # ---- eyes
        er = 0.315 * R
        for s in (1, -1):
            c = np.array([s * 0.350, -0.622, 0.045]) * R
            yaw, pit = p.look[0] * 0.42 - s * 0.03, p.look[1] * 0.35
            E = rot('z', yaw) @ rot('x', -pit)
            a = np.linspace(0.001, np.pi, 48)[:, None] ** 1.0
            f = np.linspace(0, 2 * np.pi, 48, endpoint=False)[None]
            bulge = 1 + 0.035 * np.exp(-(a / 0.42) ** 2)
            v = np.stack([np.sin(a) * np.cos(f) * bulge, -np.cos(a) * bulge * np.ones_like(f), np.sin(a) * np.sin(f) * bulge], -1) * er
            deg = np.degrees(a) * np.ones_like(f)
            white, iris, rim, pup = (np.array(looks.lin(k)) for k in ('#f6f1ea', '#6b3516', '#160a05', '#020101'))
            streak = 0.75 + 0.5 * np.sin(f * 23 + 2 * np.sin(f * 7)) ** 2 * smooth(10, 24, deg)
            cc = np.ones(deg.shape + (3,)) * white
            iw = smooth(35.5, 33, deg)[..., None]
            cc = cc * (1 - iw) + iw * (iris * streak[..., None] * (1 + 1.6 * (smooth(0.3, -1, np.sin(f)) * np.ones_like(deg))[..., None]))
            rw = (smooth(26, 33, deg) * smooth(36, 34.5, deg))[..., None]
            cc = cc * (1 - rw) + rw * rim
            pw = smooth(20.5, 18.5, deg)[..., None]
            cc = cc * (1 - pw) + pw * pup
            P['eye', s].set(head(v @ E.T + c), cc)
            # lids: shells round the eye, opening like a helmet
            bl = np.clip(p.blink + 0.25 * max(0, p.smile - 0.75), 0, 1)
            g = np.linspace(-1, 1, 40)
            top = np.radians((34 + 6 * p.brow) * (1 - bl) - 33 * bl + 8 * p.look[1] * (1 - bl)) * (1 - 0.72 * np.abs(g) ** 2.4) + np.radians(-6) * np.abs(g) ** 2
            low = np.radians(-31 + 4 * bl + 14 * max(0, p.smile - 0.4)) * (1 - 0.80 * np.abs(g) ** 2.6) + np.radians(-6) * np.abs(g) ** 2
            az = g * np.radians(80)

            def shell(el0, el1, n, rr):
                el = el0[None] + (el1 - el0)[None] * np.linspace(0, 1, n)[:, None]
                k = rr * er * (1 + 0.02 * np.linspace(0, 1, n)[:, None] ** 6)
                # lines of the lid run from corner to corner
                return np.stack([np.sin(az)[None] * k * np.ones_like(el), -np.cos(az)[None] * np.cos(el) * k, np.cos(az)[None] * np.sin(el) * k], -1) * [1.0, 1, 1] + c

            P['lid', s].set(head(shell(np.full(40, np.radians(105)), top, 26, 1.075)))
            P['lidlow', s].set(head(shell(np.full(40, np.radians(-100)), low, 16, 1.035)))
            e = shell(top, top, 2, 1.095)[0]
            out = e[::s][4:-1] if s > 0 else e[::-1][4:-1]
            tip = out[-1] + np.array([s * 0.020, 0.010, 0.012])
            lp = curve(np.vstack([out[::4], out[-1:], tip[None]]), 24)
            P['lash', s].set(head(tube(lp, np.interp(np.linspace(0, 1, 24), [0, 0.5, 0.85, 1], [0.0012, 0.0036, 0.0042, 0.0006]), 8)))
            # brow, lying on the forehead
            bx = np.linspace(0.13, 0.62, 24)
            q = (bx - 0.13) / 0.49
            bz = 0.440 + 0.070 * np.sin(0.35 + q * 2.45) - 0.025 + 0.05 * p.brow - 0.07 * max(0, -p.brow) * q + 0.02 * max(0, -p.brow) * (1 - q)
            by = -np.sqrt(np.clip(1 - bx ** 2 - bz ** 2, 0.05, 1))
            bp, _ = head_shape(s * bx, by, bz, p)
            P['brow', s].set(head(tube(bp * 1.012, np.interp(q, [0, 0.25, 1], [0.0036, 0.0046, 0.0010]), 10, flat=0.55)))
            # ear
            th = np.linspace(-0.2, 1.72 * np.pi, 30)
            ec = np.array([s * 0.955, 0.06, -0.06]) * R
            ep = np.stack([ec[0] + s * 0.012 * np.sin(th * 0.5), ec[1] + 0.022 * np.cos(th) * 0.9 + 0.008, ec[2] + 0.036 * np.sin(th)], -1)
            P['ear', s].set(head(tube(ep, 0.0075, 14)))
            u, w = np.meshgrid(np.linspace(0, np.pi, 24), np.linspace(0, 2 * np.pi, 24, endpoint=False), indexing='ij')
            ball = np.stack([np.sin(u) * np.cos(w), np.sin(u) * np.sin(w), np.cos(u)], -1)
            P['earin', s].set(head(ball * [0.012, 0.022, 0.033] + ec + [0, 0.006, 0]))
            jh = np.linspace(0, 1, 20)[:, None]
            jr = np.interp(jh, [0, 0.15, 0.3, 0.45, 0.8, 0.9, 1], [0.001, 0.0045, 0.002, 0.007, 0.0135, 0.0135, 0.002])
            jf = np.linspace(0, 2 * np.pi, 20, endpoint=False)[None]
            hang = np.linalg.inv(HM)  # hangs straight down whatever the head does
            jp = np.stack([jr * np.cos(jf), jr * np.sin(jf), -jh * 0.036 * np.ones_like(jf)], -1) @ hang.T
            P['ring', s].set(head(jp + ec + [s * 0.012, -0.004, -0.040]))
        # ---- teeth and tongue
        o = np.clip(p.mouth, 0, 1)
        g = np.linspace(-1, 1, 30)[None]
        v = np.linspace(0, 1, 10)[:, None]
        tw = 0.135 * (1 + 0.15 * p.wide)
        arcy = -0.80 + 0.12 * g ** 2
        P['teeth'].set(head(np.stack([g * tw * np.ones_like(v), arcy * np.ones_like(v) - 0.012 * np.sin(v * np.pi), -0.435 + 0.045 * p.smile * (g ** 2 - 0.25) - v * 0.052], -1) * R * (1 if o > 0.03 else 0.8)))
        u, w = np.meshgrid(np.linspace(0, np.pi, 20), np.linspace(0, 2 * np.pi, 20, endpoint=False), indexing='ij')
        ball = np.stack([np.sin(u) * np.cos(w), np.sin(u) * np.sin(w), np.cos(u)], -1)
        P['tongue'].set(head((ball * [0.10, 0.16, 0.035] + [0, -0.66, -0.50 - 0.15 * o]) * R * (1 if o > 0.03 else 0.8)))
        # ---- hair: from the parting down to the hairline and the nape
        az = np.linspace(-np.pi, np.pi, 200, endpoint=False)  # 0 = front
        c = np.abs(az)
        end = np.interp(c, [0, 0.25, 0.6, 0.95, 1.25, 1.5, 1.9, 2.4, np.pi], [0.70, 0.72, 0.82, 1.08, 1.45, 1.62, 2.02, 2.22, 2.28])
        r0 = np.linspace(0, 1, 90)[:, None]
        el = r0 * end[None] + 1e-4
        dx, dy, dz = np.sin(el) * np.sin(az)[None], -np.sin(el) * np.cos(az)[None], np.cos(el) * np.ones_like(az)[None]
        base, _ = head_shape(dx, dy, dz, Pose())
        thick = 1.0 + 0.085 * np.sqrt(np.clip(1 - np.clip((r0 - 0.80) / 0.20, 0, 1) ** 2, 0, 1)) * np.ones_like(az)[None] + 0.002
        part = np.exp(-(dx / 0.030) ** 2) * smooth(0.15, -0.1, dy)
        thick = thick - 0.050 * part
        wave = 0.0035 * np.sin(az * 46 + 2.2 * np.sin(az * 9))[None] * smooth(0, 0.25, r0) * smooth(1.0, 0.85, r0)
        P['hair'].set(head(base * (thick + wave)[..., None]))
        # ---- plaits: three real strands, from behind the ears over the shoulders
        for s in (1, -1):
            sw = 0.010 * np.sin(p.t * 3.1 + s) + p.skirt[0] * 0.25
            a0 = head(np.array([s * 0.80, 0.42, -0.40]) * R)
            a1 = head(np.array([s * 1.06, 0.10, -0.86]) * R)
            sh = [s * 0.108, -0.078, 0.775]
            path = curve([a0, a1, world(body(sh)), world(body([s * 0.112 + sw * 0.4, -0.112, 0.67])), world(body([s * 0.115 + sw, -0.118 + p.skirt[1] * 0.2, 0.55]))], 180)
            _, U, W = frames(path)
            L = np.linspace(0, 1, 180)
            ph = L * 2 * np.pi * 5.6
            thick = np.interp(L, [0, 0.1, 0.8, 1], [0.017, 0.0165, 0.0125, 0.008])
            for k in range(3):
                q = ph + k * 2 * np.pi / 3
                off = U * (np.sin(q) * thick * 0.82)[:, None] + W * (np.sin(2 * q) * thick * 0.42)[:, None]
                P['braid', s, k].set(tube(path + off, thick * 0.72, 12))
            e, down = path[-1], path[-1] - path[-9]
            down /= np.linalg.norm(down)
            P['tie', s].set(tube(np.array([e - down * 0.012 + down * i * 0.007 for i in range(4)]), [0.0125, 0.0145, 0.0145, 0.0125], 16))
            for key, side in (('bow', 1), ('bow2', -1)):
                bp = curve([e, e + np.array([side * 0.020, -0.012, 0.014]), e + np.array([side * 0.043, -0.010, 0.010]), e + np.array([side * 0.040, -0.008, -0.008]), e + np.array([side * 0.015, -0.010, -0.002])], 16)
                P[key, s].set(tube(bp, np.interp(np.linspace(0, 1, 16), [0, 0.5, 1], [0.004, 0.0085, 0.004]), 18, flat=1.5))
            P['tuft', s].set(tube(curve([e, e + down * 0.03, e + down * 0.075 + [0.004 * np.sin(p.t * 3), 0, 0]], 20), np.interp(np.linspace(0, 1, 20), [0, 0.3, 1], [0.009, 0.0125, 0.0015]), 16))
        # ---- neck, dress
        P['neck'].set(world(tube(curve([body([0, 0.010, 0.79]), body([0, 0.010, 0.85]), (np.array([0, 0.02, -0.72]) * R + [0, -0.012, HEAD_Z - 0.845]) @ HM.T + N], 14), np.interp(np.linspace(0, 1, 14), [0, 0.4, 1], [0.062, 0.043, 0.047]), 28)))
        z = np.interp(np.linspace(0, 1, 120), [0, 0.45, 1], [0.852, 0.60, 0.335])
        zz, F = np.meshgrid(z, np.linspace(0, 2 * np.pi, 220, endpoint=False), indexing='ij')
        rx = np.interp(zz, [0.335, 0.42, 0.52, 0.605, 0.64, 0.74, 0.80, 0.832, 0.852], [0.205, 0.182, 0.142, 0.098, 0.0985, 0.114, 0.112, 0.088, 0.054])
        ry = np.interp(zz, [0.335, 0.42, 0.52, 0.605, 0.64, 0.74, 0.80, 0.832, 0.852], [0.180, 0.158, 0.122, 0.082, 0.082, 0.088, 0.077, 0.063, 0.050])
        skirt = smooth(0.605, 0.40, zz)
        fold = 0.075 * skirt * (np.sin(F * 17 + 0.9 * np.sin(F * 3 + 1)) + 0.35 * np.sin(F * 34 + 1.3))
        belt = 0.045 * np.exp(-((zz - 0.612) / 0.007) ** 2)
        wrinkle = 0.012 * np.sin(zz * 95 + 2.5 * np.sin(F * 2)) * bell(zz, 0, 0.655, 0, 0.035, 1)
        k = 1 + fold + belt + wrinkle
        X, Y = rx * np.cos(F) * k, ry * np.sin(F) * k
        flow = skirt ** 1.4
        v = np.stack([X + p.skirt[0] * flow, Y + p.skirt[1] * flow, zz + 0.008 * skirt * np.sin(F * 17)], -1)
        # the hem goes where the knees push it
        for s in (1, -1):
            fx, fy = p.feet[s][:2]
            hp0 = np.array([s * HIP[0], 0, HIP[2] + p.lift])
            kn0, _ = bend_joint(hp0, np.array([fx, fy + 0.012, p.feet[s][2] + 0.052]), THIGH, SHIN, np.array([s * 0.06, -1.0, 0.1]))
            reach = kn0[1] * np.clip((HIP[2] - zz) / max(0.05, HIP[2] - kn0[2]), 0, 1.0)
            side_ = smooth(-0.07, 0.06, s * X)
            v[..., 1] += side_ * np.where(F > np.pi, np.minimum(0, reach * 1.15 + 0.045 * flow), np.maximum(0, reach * 1.0 + 0.03 * flow))
        up = smooth(0.50, 0.62, zz)[..., None]
        P['dress'].set(world(body(v) * up + (v + [0, 0, p.lift]) * (1 - up)))
        cf = np.linspace(0, 2 * np.pi, 50)
        cp = body(np.stack([0.060 * np.cos(cf), 0.002 + 0.060 * np.sin(cf) - 0.012 * (np.sin(cf) < 0) * -np.sin(cf), 0.832 + 0.030 * np.sin(cf)], -1))
        P['chain'].set(world(tube(cp, 0.0026, 8)))
        # ---- arms
        for s in (1, -1):
            S = body([s * SHOULDER[0], SHOULDER[1], SHOULDER[2] - 0.022])
            hand = body(p.hands[s])
            pole = np.array([s * 0.55, 0.9, -0.35])
            el, hand = bend_joint(S, hand, UPPER, FORE, pole)
            path = curve([S, S + (el - S) * 0.5, el + (S - el) * 0.10, el + (hand - el) * 0.12, el + (hand - el) * 0.55, hand], 50)
            P['arm', s].set(world(tube(path, np.interp(np.linspace(0, 1, 50), [0, 0.3, 0.5, 0.62, 1], [0.034, 0.030, 0.0255, 0.028, 0.0185]), 24)))
            sp = curve([body([s * 0.070, 0, 0.792]), S, S + (el - S) * 0.28, S + (el - S) * 0.56], 26)
            q = np.linspace(0, 1, 26)
            sr = np.interp(q, [0, 0.3, 0.7, 0.92, 1], [0.030, 0.043, 0.050, 0.041, 0.043])
            sl = tube(sp, sr, 40, caps=False)
            mid = sp[:, None]
            ff = np.linspace(0, 2 * np.pi, 40, endpoint=False)
            sl = mid + (sl - mid) * (1 + 0.05 * np.sin(ff * 9)[None, :, None] * np.sin(q * np.pi)[:, None, None])
            P['sleeve', s].set(world(sl))
            # hand: palm and fingers, along the arm
            f = hand - el
            f /= np.linalg.norm(f)
            raised = smooth(0.74, 0.90, p.hands[s][2])  # a lifted palm looks forward
            inn = np.array([-s * 1.0, -0.25, 0.0]) * (1 - raised) + np.array([0, -1.0, 0]) * raised
            inn = inn - f * (inn @ f)
            inn /= np.linalg.norm(inn)
            wd = np.cross(f, inn) * s  # towards the thumb = forwards
            thumb = np.array([0, -1.0, 0]) * (1 - raised) + np.array([-s * 1.0, 0, 0.2]) * raised
            if wd @ thumb < 0:
                wd = -wd
            u, w = np.meshgrid(np.linspace(0, np.pi, 24), np.linspace(0, 2 * np.pi, 20, endpoint=False), indexing='ij')
            ball = np.stack([np.sin(u) * np.cos(w), np.sin(u) * np.sin(w), np.cos(u)], -1)
            M3 = np.stack([wd * 0.0245, inn * 0.0125, f * 0.032])
            pc = hand + f * 0.024
            P['palm', s].set(world(ball @ M3 + pc))
            for k in range(4):
                b0 = pc + f * (0.021 - 0.004 * abs(k - 1.2)) + wd * (0.0168 - 0.0112 * k)
                ln = [0.036, 0.040, 0.037, 0.029][k]
                cu = p.curl[s] * (1 + 0.12 * k)
                pts, dirv, a = [b0 - f * 0.012, b0], f, 0.0
                for seg in (0.42, 0.32, 0.26):
                    a += cu * 0.95
                    pts.append(pts[-1] + (f * np.cos(a) + inn * np.sin(a)) * ln * seg)
                P['finger', s, k].set(world(tube(curve(pts, 14), np.linspace(0.0076, 0.0058, 14), 12)))
            tb = pc + wd * 0.018 - f * 0.012
            P['finger', s, 4].set(world(tube(curve([tb, tb + wd * 0.013 + f * 0.014 + inn * 0.004, tb + wd * 0.014 + f * 0.034 + inn * (0.006 + 0.012 * p.curl[s])], 14), np.linspace(0.0092, 0.0066, 14), 12)))
            for k in range(3):
                bc = hand - f * (0.012 + 0.009 * k)
                bf = np.linspace(0, 2 * np.pi, 18)
                rr = 0.0235 + 0.0008 * k
                P['bangle', s, k].set(world(tube(np.stack([bc + rr * (np.cos(q) * wd + np.sin(q) * inn) for q in bf]), 0.0022, 8, side=f)))
            # ---- legs
            fx, fy, fz, toe = p.feet[s]
            hp = np.array([s * HIP[0], 0, HIP[2] + p.lift])
            ank = np.array([fx, fy + 0.012, fz + 0.052 + 0.03 * max(0, -toe)])
            kn, ank = bend_joint(hp, ank, THIGH, SHIN, np.array([s * 0.06, -1.0, 0.1]))
            path = curve([hp, hp + (kn - hp) * 0.55, kn + (hp - kn) * 0.10, kn + (ank - kn) * 0.12, kn + (ank - kn) * 0.42, ank], 60)
            P['leg', s].set(world(tube(path, np.interp(np.linspace(0, 1, 60), [0, 0.3, 0.5, 0.56, 0.72, 0.95, 1], [0.058, 0.050, 0.039, 0.037, 0.040, 0.0255, 0.026]), 26)))
            T = rot('x', -toe) @ rot('z', s * 0.16).T
            fp = curve(np.array([[0, 0.030, -0.028], [0, 0.012, -0.012], [0, -0.030, -0.018], [0, -0.070, -0.032]]) @ T.T + ank, 30)
            P['foot', s].set(world(tube(fp, np.interp(np.linspace(0, 1, 30), [0, 0.3, 0.7, 1], [0.022, 0.026, 0.0245, 0.019]), 26, flat=1.0) * [1, 1, 1]))
            for k in range(5):
                b0 = np.array([s * (-0.019 + 0.0105 * k), -0.078 + 0.0035 * k * k * 0.7, -0.040])
                tp = np.array([b0 + [0, 0.012, 0.004], b0, b0 + [0, -0.013, -0.002]]) @ T.T + ank
                P['toe', s, k].set(world(tube(curve(tp, 6), 0.0088 if k == 0 else 0.0066, 10)))
            bf = np.linspace(0, 2 * np.pi, 20)
            P['anklet', s].set(world(tube(np.stack([ank + [0.030 * np.cos(q), 0.031 * np.sin(q) + 0.002, 0.018 - 0.005 * np.sin(q)] for q in bf]), 0.0026, 8, side=(0, 0, 1))))
