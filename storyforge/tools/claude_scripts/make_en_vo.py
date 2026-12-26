import json, os, re, numpy as np, soundfile as sf
from kokoro_onnx import Kokoro
V = {'Malli': ('af_sky', 1.0), 'Bala': ('am_puck', 1.08), 'Grandma': ('bf_emma', .86), 'Murugan': ('am_fenrir', 1.0),
     'Kaakai': ('bm_fable', .98), 'Tree': ('bm_george', .72), 'Narrator': ('am_onyx', .92),
     'Young Grandma': ('af_nicole', 1.0), 'Valli': ('af_bella', 1.0), 'Kandasamy': ('am_santa', 0.97)}
k = Kokoro('/home/claude/ep1/models/kokoro.onnx', '/home/claude/ep1/models/voices.bin')
os.makedirs('vo_en', exist_ok=True); lines = []
for p in (1, 2):
    n = 0
    for ln in open(f'ep4_part{p}.txt'):
        m = re.match(r'^([A-Z][A-Za-z ]+): (.+)$', ln.strip())
        if not m or m.group(1) in ('TITLE',): continue
        n += 1; sp, tx = m.groups(); vid = f'p{p}_{n:02d}'
        say = tx.replace('Malli', 'Mully').replace('Murugan', 'Moorugan')
        voice, spd = V[sp]
        a, sr = k.create(say, voice=voice, speed=spd, lang='en-gb' if voice.startswith('b') else 'en-us')
        sf.write(f'vo_en/{vid}.wav', np.asarray(a, np.float32), sr, subtype='PCM_16')
        lines.append({'id': vid, 'sp': sp, 'text': tx, 'dur': round(len(a)/sr, 2)})
json.dump(lines, open('lines_en.json', 'w'), indent=1)
print(len(lines), round(sum(l['dur'] for l in lines), 1), 's of speech')
