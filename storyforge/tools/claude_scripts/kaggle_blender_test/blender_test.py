# Golden Seed 3D test: Blender (free) + MPFB/MakeHuman (CC0 humans) + Poly Haven (CC0) on Kaggle GPU.
import os, re, subprocess, json, time, urllib.request, tarfile, shutil, traceback
W = '/kaggle/working'; T = '/kaggle/tmp'; os.makedirs(T, exist_ok=True)
LOG = open(f'{W}/log.txt', 'w')
def log(*a):
    s = ' '.join(str(x) for x in a); print(s, flush=True); LOG.write(s + '\n'); LOG.flush()
def get(url, path=None):
    req = urllib.request.Request(url, headers={'User-Agent': 'GoldenSeedTest/1.0'})
    with urllib.request.urlopen(req, timeout=300) as r:
        data = r.read()
    if path:
        open(path, 'wb').write(data)
    return data
t0 = time.time()
# 1. latest Blender 4.2 LTS for Linux
try:
    idx = get('https://download.blender.org/release/Blender4.2/').decode()
    names = sorted(set(re.findall(r'blender-4\.2\.(\d+)-linux-x64\.tar\.xz', idx)), key=int)
    ver = f'4.2.{names[-1]}'
except Exception as e:
    log('listing failed', e); ver = '4.2.3'
tb = f'{T}/b.tar.xz'
log('Blender', ver); get(f'https://download.blender.org/release/Blender4.2/blender-{ver}-linux-x64.tar.xz', tb)
with tarfile.open(tb) as tf: tf.extractall(T)
BL = f'{T}/blender-{ver}-linux-x64/blender'
log('download+unpack s', round(time.time() - t0))
def bl(*args, timeout=3000):
    r = subprocess.run([BL, '-b', '--factory-startup', *args], capture_output=True, text=True, timeout=timeout)
    log(r.stdout[-3000:]); log(r.stderr[-2000:]); return r.returncode
# 2. MPFB extension (try the online extensions repo)
ok = False
for cmd in (['--command', 'extension', 'sync'], ['--command', 'extension', 'install', '--enable', 'mpfb']):
    r = subprocess.run([BL, *cmd], capture_output=True, text=True, timeout=900)
    log(' '.join(cmd), r.returncode, r.stdout[-1500:], r.stderr[-800:])
    ok = r.returncode == 0
if not ok:
    try:
        api = json.loads(get('https://extensions.blender.org/api/v1/extensions/'))
        ext = [e for e in api.get('data', []) if e.get('id') == 'mpfb'][0]
        get(ext['archive_url'], f'{T}/mpfb.zip')
        r = subprocess.run([BL, '--command', 'extension', 'install-file', '-r', 'user_default', '--enable', f'{T}/mpfb.zip'], capture_output=True, text=True, timeout=900)
        log('install-file', r.returncode, r.stdout[-1500:], r.stderr[-800:])
    except Exception as e:
        log('mpfb zip install failed', e)
# 3. MakeHuman CC0 system assets (skins, hair, clothes) - optional
for u in ('https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip',):
    try:
        get(u, f'{T}/mh_assets.zip'); log('mh assets ok', os.path.getsize(f'{T}/mh_assets.zip'))
    except Exception as e:
        log('mh assets failed', e)
# 4. Poly Haven: a chair model and an interior HDRI (CC0)
assets = {}
try:
    models = json.loads(get('https://api.polyhaven.com/assets?t=models'))
    chair = sorted([k for k in models if 'chair' in k.lower()])
    log('chairs', chair[:10])
    pick = next((k for k in chair if 'wood' in k.lower()), chair[0])
    files = json.loads(get(f'https://api.polyhaven.com/files/{pick}'))
    g = files['gltf']['1k']['gltf']
    d = f'{T}/chair'; os.makedirs(d, exist_ok=True)
    get(g['url'], f'{d}/model.gltf')
    for rel, inc in g.get('include', {}).items():
        os.makedirs(os.path.dirname(f'{d}/{rel}'), exist_ok=True); get(inc['url'], f'{d}/{rel}')
    assets['chair'] = f'{d}/model.gltf'
    pots = sorted([k for k in models if 'pot' in k.lower() or 'vase' in k.lower() or 'jug' in k.lower()]); log('pots', pots[:10])
    if pots:
        files = json.loads(get(f'https://api.polyhaven.com/files/{pots[0]}')); g = files['gltf']['1k']['gltf']
        d = f'{T}/pot'; os.makedirs(d, exist_ok=True); get(g['url'], f'{d}/model.gltf')
        for rel, inc in g.get('include', {}).items():
            os.makedirs(os.path.dirname(f'{d}/{rel}'), exist_ok=True); get(inc['url'], f'{d}/{rel}')
        assets['pot'] = f'{d}/model.gltf'
    hd = json.loads(get('https://api.polyhaven.com/assets?t=hdris&c=indoor'))
    h = sorted(hd)[0]; hf = json.loads(get(f'https://api.polyhaven.com/files/{h}'))
    get(hf['hdri']['2k']['hdr']['url'], f'{T}/room.hdr'); assets['hdri'] = f'{T}/room.hdr'; log('hdri', h)
except Exception as e:
    log('polyhaven failed', traceback.format_exc())
json.dump(assets, open(f'{T}/assets.json', 'w'))
# 5. scene script run inside Blender
SCENE = r'''
import bpy, json, math, os, sys, time, traceback
A = json.load(open('/kaggle/tmp/assets.json'))
def log(*a): print('SCENE', *a, flush=True)
scn = bpy.context.scene
for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
# room: floor + two walls with simple materials
def mat(name, col, rough=0.6):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = rough
    return m
bpy.ops.mesh.primitive_plane_add(size=8); fl = bpy.context.object; fl.data.materials.append(mat('floor', (0.35, 0.10, 0.07), 0.35))
bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 3, 4), rotation=(math.pi/2, 0, 0)); bpy.context.object.data.materials.append(mat('wall', (0.80, 0.62, 0.45), 0.9))
bpy.ops.mesh.primitive_plane_add(size=8, location=(-3.5, 0, 4), rotation=(math.pi/2, 0, math.pi/2)); bpy.context.object.data.materials.append(mat('wall2', (0.78, 0.60, 0.44), 0.9))
def imp(path, loc, scale=1.0):
    bpy.ops.import_scene.gltf(filepath=path)
    for o in bpy.context.selected_objects:
        if o.parent is None: o.location = loc; o.scale = (scale,)*3
if 'chair' in A:
    try: imp(A['chair'], (0.9, 0.6, 0)); log('chair ok')
    except Exception: log('chair fail', traceback.format_exc())
if 'pot' in A:
    try: imp(A['pot'], (1.9, 1.2, 0)); log('pot ok')
    except Exception: log('pot fail', traceback.format_exc())
human = None
try:
    import addon_utils
    mods = [m.__name__ for m in addon_utils.modules() if 'mpfb' in m.__name__]
    log('mpfb modules', mods)
    for m in mods: addon_utils.enable(m, default_set=True)
    base = mods[0] if mods else 'bl_ext.blender_org.mpfb'
    import importlib
    HS = importlib.import_module(base + '.services.humanservice').HumanService
    human = HS.create_human(feet_on_ground=True, scale=0.1)
    try: HS.add_builtin_rig(human, 'default')
    except Exception: log('rig fail', traceback.format_exc())
    log('human ok', human.name, human.dimensions[:])
except Exception:
    log('human fail', traceback.format_exc())
if human is not None:
    root = human.parent or human
    root.location = (-0.4, 0.4, 0); root.rotation_euler = (0, 0, math.radians(20))
# lights: warm window key + soft fill + HDRI
bpy.ops.object.light_add(type='AREA', location=(-3.0, -2.5, 3.2)); k = bpy.context.object; k.data.energy = 900; k.data.size = 2.5; k.data.color = (1, 0.88, 0.72)
k.rotation_euler = (math.radians(60), 0, math.radians(-50))
bpy.ops.object.light_add(type='POINT', location=(1.6, -1.2, 1.2)); f = bpy.context.object; f.data.energy = 60; f.data.color = (1, 0.6, 0.3)
w = scn.world or bpy.data.worlds.new('w'); scn.world = w; w.use_nodes = True
if 'hdri' in A:
    nt = w.node_tree; env = nt.nodes.new('ShaderNodeTexEnvironment'); env.image = bpy.data.images.load(A['hdri'])
    nt.links.new(env.outputs['Color'], nt.nodes['Background'].inputs['Color']); nt.nodes['Background'].inputs['Strength'].default_value = 0.4
# camera with a slow dolly
bpy.ops.object.camera_add(location=(0.6, -4.2, 1.45)); cam = bpy.context.object; scn.camera = cam; cam.data.lens = 40
tgt = bpy.data.objects.new('tgt', None); scn.collection.objects.link(tgt); tgt.location = (0.4, 0.6, 0.95)
c = cam.constraints.new('TRACK_TO'); c.target = tgt
scn.frame_start, scn.frame_end = 1, int(os.environ.get('NF', '48'))
cam.keyframe_insert('location', frame=1); cam.location = (1.4, -3.7, 1.35); cam.keyframe_insert('location', frame=scn.frame_end)
# render settings: Cycles on the GPU
scn.render.engine = 'CYCLES'
prefs = bpy.context.preferences.addons['cycles'].preferences
for dev in ('OPTIX', 'CUDA'):
    try:
        prefs.compute_device_type = dev; prefs.get_devices()
        for d in prefs.devices: d.use = d.type == dev
        if any(d.use for d in prefs.devices): log('device', dev, [d.name for d in prefs.devices if d.use]); break
    except Exception: pass
scn.cycles.device = 'GPU'; scn.cycles.samples = 96; scn.cycles.use_denoising = True
scn.render.resolution_x, scn.render.resolution_y = 1920, 1080
scn.view_settings.view_transform = 'AgX'; scn.view_settings.look = 'AgX - Medium High Contrast'
bpy.ops.wm.save_as_mainfile(filepath='/kaggle/working/scene.blend')
'''
open(f'{T}/scene.py', 'w').write(SCENE)
t1 = time.time()
bl('--python', f'{T}/scene.py')
log('scene build s', round(time.time() - t1))
# still (frame 1), then the clip as PNG frames, timed
t2 = time.time()
bl(f'{W}/scene.blend', '-o', f'{W}/still_', '-F', 'PNG', '-f', '1')
t_still = time.time() - t2; log('still render s', round(t_still, 1))
t3 = time.time()
os.makedirs(f'{T}/fr', exist_ok=True)
bl(f'{W}/scene.blend', '-o', f'{T}/fr/f_####', '-F', 'PNG', '-a', timeout=10000)
t_clip = time.time() - t3; n = len(os.listdir(f'{T}/fr')); log('clip frames', n, 'seconds', round(t_clip), 'per frame', round(t_clip / max(n, 1), 2))
if n:
    subprocess.run(['ffmpeg', '-y', '-framerate', '24', '-i', f'{T}/fr/f_%04d.png', '-c:v', 'libx264', '-crf', '18', '-pix_fmt', 'yuv420p', f'{W}/clip.mp4'])
    per = t_clip / n
    log('ESTIMATE 5-min video (7200 frames at 24 fps):', round(per * 7200 / 3600, 2), 'hours at this quality')
log('total s', round(time.time() - t0))
