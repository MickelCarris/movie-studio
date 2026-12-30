"""The first 3D test: Malli walks up the street, stops, sees us and waves."""
import sys, math
from film import *

out, w, h, spp = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
only = [int(x) for x in sys.argv[5].split(',')] if len(sys.argv) > 5 else None
sc, cam = setup(w, h, spp)
g = Girl()
village.build()
village.light()
lamp = fill(cam)
A, B = 3.0, 4.9  # seconds
SPEED = 0.62


def shot1(t):
    x = -1.55 + SPEED * t
    p = walk(Pose(t=t), SPEED * t)
    p.x, p.y, p.turn = x, 0.0, math.pi / 2 - 0.38
    p.smile, p.blink = 0.72, blink(t, [1.1, 3.0])
    p.shake = 0.10 * math.sin(t * 1.1) - 0.15
    p.look = (0.25 * math.sin(t * 0.9), 0.08)
    g.pose(p)
    lamp.data.energy = 14
    aim(cam, (x + 0.55 - 0.10 * t, -3.7 + 0.12 * t, 0.98), (x + 0.10, 0, 0.72), 50, 4.0, (x, 0, 1.0))


def shot2(t):
    # the last step, then she turns to us
    q = smooth(0.0, 0.9, t)
    a = walk(Pose(t=t), SPEED * 0.35 * min(1.0, t / 0.45), 1 - smooth(0.0, 0.5, t))
    a.turn = 1.05 * (1 - smooth(0.15, 0.95, t)) + 0.10
    stand = Pose(t=t, turn=a.turn)
    br = math.sin(t * 2.0)
    stand.lift = -0.004 + 0.003 * br
    stand.sway, stand.lean = 0.020 * math.sin(t * 1.3), 0.01
    up = smooth(1.35, 1.95, t) * (1 - smooth(4.1, 4.75, t))
    wv = math.sin((t - 1.9) * 9.5) * smooth(1.8, 2.1, t) * (1 - smooth(3.8, 4.1, t))
    rest = np.array([0.168, -0.02, 0.505 + 0.002 * br])
    top = np.array([0.225 + 0.035 * wv, -0.085, 0.985])
    mid = np.array([0.055, -0.075, 0.03]) * math.sin(math.pi * up)
    stand.hands[1] = tuple(rest * (1 - up) + top * up + mid)
    stand.curl[1] = 0.35 * (1 - up) + 0.04 * up
    stand.curl[-1] = 0.35
    p = mixp(a, stand, q)
    p.t = t
    glad = smooth(0.9, 1.5, t)
    p.smile = 0.65 + 0.35 * glad
    p.mouth = 0.42 * smooth(1.2, 1.6, t) * (1 - 0.35 * smooth(4.0, 4.5, t)) + 0.05 * math.sin(t * 8) * smooth(1.9, 2.2, t) * (1 - smooth(3.6, 4, t))
    p.wide = 0.35 * glad
    p.brow = 0.75 * smooth(0.9, 1.2, t) * (1 - 0.6 * smooth(2.0, 2.6, t))
    p.shake = -0.42 * smooth(0.0, 0.45, t) * (1 - smooth(0.45, 1.0, t))
    p.look = (-0.55 * smooth(0, 0.25, t) * (1 - smooth(0.6, 1.0, t)), 0.05)
    p.tilt = 0.09 * smooth(1.4, 2.0, t) + 0.02 * math.sin(t * 1.7)
    p.nod = -0.03 + 0.05 * math.exp(-((t - 1.25) / 0.16) ** 2)
    p.blink = blink(t, [0.42, 2.55, 4.3])
    p.x = 0.93 - 0.93
    g.pose(p)
    lamp.data.energy = 7
    aim(cam, (0.16 - 0.03 * t, -2.75 + 0.12 * t, 1.02), (0.03, 0, 0.90), 58, 2.8, (0, -0.13, 1.03))


N = int((A + B) * FPS)
for f in only or range(N):
    t = f / FPS
    shot1(t) if t < A else shot2(t - A)
    sc.render.filepath = f'{out}/{f:04d}.png'
    if os.path.exists(sc.render.filepath) and not only:
        continue
    t0 = time.time()
    bpy.ops.render.render(write_still=True)
    print('FRAME', f, round(time.time() - t0, 1), flush=True)
