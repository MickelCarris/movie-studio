"""Shots: where the camera is, and what she does at every moment."""
import sys, os, math, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np
from mathutils import Vector
from girl import Girl, Pose
from shapes import smooth, rot
import looks, village

FPS = 24


def setup(w=960, h=540, samples=24, scale=100):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = samples
    sc.cycles.use_adaptive_sampling = True
    sc.cycles.adaptive_threshold = 0.05
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces, sc.cycles.diffuse_bounces, sc.cycles.glossy_bounces = 5, 2, 2
    sc.cycles.transparent_max_bounces = 4
    sc.cycles.caustics_reflective = sc.cycles.caustics_refractive = False
    sc.render.use_persistent_data = True
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, scale
    sc.view_settings.view_transform = 'AgX'
    sc.view_settings.look = 'AgX - Medium High Contrast'
    sc.view_settings.exposure = 0.25
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.dof.use_dof = True
    return sc, cam


def aim(cam, loc, tgt, lens, stop=4.0, focus=None):
    cam.location = loc
    cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    cam.data.dof.aperture_fstop = stop
    cam.data.dof.focus_distance = (Vector(focus or tgt) - Vector(loc)).length


def blink(t, times):
    return max([0.0] + [math.exp(-((t - a) / 0.055) ** 2) for a in times])


def walk(p, dist, amount=1.0, stride=0.62):
    """Feet that stay where they are put; dist: how far she has walked."""
    ph = dist / stride  # one step of each foot
    for s, off in ((1, 0.0), (-1, 0.5)):
        q = (ph + off) % 1.0
        half = stride * 0.30 * amount
        if q < 0.6:  # on the ground, carried backwards
            u = q / 0.6
            y, z, toe = -half + 2 * half * u, 0.0, 0.22 * (1 - u / 0.15) if u < 0.15 else -0.75 * smooth(0.72, 1.0, u)
            z = 0.045 * smooth(0.72, 1.0, u)
        else:
            u = (q - 0.6) / 0.4
            y = half - 2 * half * (u * u * (3 - 2 * u))
            z = 0.045 * (1 - u) + 0.055 * math.sin(math.pi * u)
            toe = -0.75 * (1 - smooth(0, 0.6, u)) + 0.22 * smooth(0.5, 1, u)
        p.feet[s] = (s * 0.040, y, z * amount, toe * amount)
    c = 2 * math.pi * ph
    p.lift = (-0.010 - 0.012 * math.cos(2 * c - 0.9)) * amount
    p.sway = 0.030 * math.sin(c + 0.5) * amount
    p.twist = 0.09 * math.cos(c - 0.4) * amount
    p.lean = 0.045 * amount
    for s in (1, -1):
        sw = s * math.cos(c - 0.4) * amount
        p.hands[s] = (s * (0.165 - 0.012 * abs(sw)), -0.015 + 0.105 * sw, 0.515 + 0.035 * max(0, -sw) + 0.012 * abs(sw))
    p.skirt = (0.012 * math.sin(c) * amount, 0.020 * amount + 0.010 * math.sin(2 * c) * amount)
    p.tilt = -0.028 * math.sin(c + 0.5) * amount
    p.nod = -0.02 + 0.016 * math.sin(2 * c) * amount
    return p


def fill(cam_ob, power=9.0):
    """A soft light beside the camera: the sparkle in the eyes."""
    l = bpy.data.lights.new('fill', 'AREA')
    l.energy, l.size, l.color = power, 0.5, (1.0, 0.93, 0.84)
    o = bpy.data.objects.new('fill', l)
    bpy.context.scene.collection.objects.link(o)
    o.parent = cam_ob
    o.location = (-0.45, 0.45, -0.2)
    return o


def mixp(a, b, q):
    """From one pose into another."""
    p = Pose()
    for k, v in a.__dict__.items():
        w = b.__dict__[k]
        if isinstance(v, dict):
            p.__dict__[k] = {i: tuple(np.array(v[i]) * (1 - q) + np.array(w[i]) * q) if np.ndim(v[i]) else v[i] * (1 - q) + w[i] * q for i in v}
        elif isinstance(v, tuple):
            p.__dict__[k] = tuple(np.array(v) * (1 - q) + np.array(w) * q)
        else:
            p.__dict__[k] = v * (1 - q) + w * q
    return p
