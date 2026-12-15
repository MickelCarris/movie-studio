"""Builds storyforge_film.ipynb: video render + lip sync + AI music in ONE
Kaggle job (one queue wait instead of three), from the three single-job
notebooks next to this file. Run: python3 make_film_nb.py
"""
import json
from pathlib import Path

from film_voices_parts import TTS_SETUP, TTS_GEN, LIPSYNC_USES_AI_VOICES

HERE = Path(__file__).parent
cells = []


def md(t):
    cells.append({"cell_type": "markdown", "metadata": {}, "source": t})


def code(t):
    cells.append({"cell_type": "code", "metadata": {}, "execution_count": None,
                  "outputs": [], "source": t})


def src(name):
    nb = json.loads((HERE / f'storyforge_{name}.ipynb').read_text(encoding='utf-8'))
    return [''.join(c['source']) for c in nb['cells'] if c['cell_type'] == 'code']


def must_replace(text, old, new):
    assert old in text, old
    return text.replace(old, new)


def section(name, title, parts, on_fail, guard='True'):
    """Each part is saved to a file and run inside try/except, so a problem in
    one part can't stop the job: the clips already made still come back."""
    md(f'## {title}')
    files = []
    for i, p in enumerate(parts, 1):
        f = f'/tmp/sf_{name}_{i}.py'  # /tmp always exists; /kaggle/temp may not yet
        files.append(f)
        code(f'%%writefile {f}\n{p}')
    code(f"""_ok = run_part({name!r}, {files!r}) if {guard} else True
if not _ok:
{on_fail}""")


render = src('render')
lips = src('lipsync')
music = src('music')

md("""# StoryForge AI — Film (video + lip sync + music in one Kaggle job)

Pushed and run automatically by the StoryForge app. One GPU session does
everything, so the film waits in Kaggle's queue only once:

0. **AI voices** (Indic Parler-TTS) when the app asks → `voices/scene_NNN.wav`
1. **Video**: character pictures (SDXL + IP-Adapter), then each shot
   (LTX-Video fast, or CogVideoX/Wan) → `rendered_clips/scene_NNN.mp4`
2. **Lip sync** for talking scenes (LatentSync 1.5) → `lipsync/scene_NNN.mp4`
3. **Music by mood** (ACE-Step 1.5) → `music_<mood>.flac`

A step that fails doesn't stop the others; the app shows what came back.
""")
code(render[0])                     # pip install
job_cell = render[1]
code(job_cell + """
FULL = job
print('Lip sync scenes:', [s['scene_number'] for s in (FULL.get('lipsync') or {}).get('scenes', [])])
print('Music moods:', [t['mood'] for t in (FULL.get('music') or {}).get('tracks', [])])

import traceback as _tb
def run_part(section, files):
    for f in files:
        try:
            exec(compile(open(f, encoding='utf-8').read(), f, 'exec'), globals())
        except BaseException as e:
            print(f'❌ {section}: {f} stopped: {e!r}')
            _tb.print_exc()
            globals()['PART_ERROR'] = f'{section} stopped: {e!r}'[:500]
            return False
    return True
""")

code("DO_TTS = bool((FULL.get('tts') or {}).get('lines'))\nprint('AI voices:', DO_TTS)")
section('voices', '0. AI voices (Indic Parler-TTS)', [TTS_SETUP, TTS_GEN], guard='DO_TTS', on_fail=
        "    Path('/kaggle/working/voices.json').write_text(json.dumps({'ok': False, 'done': [], "
        "'error': 'AI voices stopped on Kaggle: ' + PART_ERROR}))")

code('''# A "new voices" job (video already made) reads the clips from the render
# notebook's output, attached as input; a full film job makes them in step 1.
DO_VIDEO = FULL.get('video', True) is not False
CLIPS_DIR = Path('/kaggle/working/rendered_clips')
if not DO_VIDEO:
    import shutil
    CLIPS_DIR = Path('/kaggle/temp/clips_in'); CLIPS_DIR.mkdir(parents=True, exist_ok=True)
    for _p in Path('/kaggle/input').rglob('scene_*.mp4'):
        if 'rendered_clips' in _p.parts:
            shutil.copy(_p, CLIPS_DIR / _p.name)
    print('Clips from the earlier render:', sorted(p.name for p in CLIPS_DIR.glob('*.mp4')))
''')
section('video', '1. Video', render[2:],
        "    print('Video step stopped early; the clips made so far are kept.')", guard='DO_VIDEO')

md('## Free the GPU and disk for the next steps')
code("""import gc, shutil, subprocess
for _n in ['sdxl', 'pipe', '_mdl', '_tok', 'refs']:
    globals().pop(_n, None)
gc.collect()
try:
    import torch; torch.cuda.empty_cache()
except Exception:
    pass
for _p in ['/kaggle/temp/ltxenv', '/kaggle/temp/LTX-Video',
           str(Path.home() / '.cache' / 'huggingface' / 'hub')]:
    shutil.rmtree(_p, ignore_errors=True)
print(subprocess.run(['df', '-h', '/kaggle/temp', '/kaggle/working'], text=True,
                     capture_output=True).stdout)
""")

# Lip sync: the job comes from FULL, the clips from step 1's folder.
l1 = lips[0]
l1 = must_replace(l1, "# The StoryForge app embeds the job here when it pushes the notebook.\nEMBEDDED_JOB_B64 = ''\n\n", '')
l1 = must_replace(l1, "job = json.loads(base64.b64decode(EMBEDDED_JOB_B64).decode('utf-8'))",
                  "job = FULL.get('lipsync') or {'scenes': []}")
l1 = must_replace(l1, "Path('/kaggle/input').rglob('scene_*.mp4')",
                  "CLIPS_DIR.glob('scene_*.mp4')")
md('Lip sync runs only when the app sent voices for it. AI voices (step 0) replace the phone voices.')
code(LIPSYNC_USES_AI_VOICES)
code("DO_LIPSYNC = bool((FULL.get('lipsync') or {}).get('scenes'))\nprint('Lip sync:', DO_LIPSYNC)")
section('lipsync', '2. Lip sync', [l1] + lips[1:], guard='DO_LIPSYNC', on_fail=
        "    Path('/kaggle/working/lipsync.json').write_text(json.dumps({'ok': False, 'done': [], "
        "'skipped': {}, 'error': 'Lip sync stopped on Kaggle: ' + PART_ERROR}))")

m1 = music[0]
m1 = must_replace(m1, "# The StoryForge app embeds the job here when it pushes the notebook.\nEMBEDDED_JOB_B64 = ''\n\n", '')
m1 = must_replace(m1, "job = json.loads(base64.b64decode(EMBEDDED_JOB_B64).decode('utf-8'))",
                  "job = FULL.get('music') or {'tracks': []}")
code("DO_MUSIC = bool((FULL.get('music') or {}).get('tracks'))\nprint('Music:', DO_MUSIC)")
section('music', '3. Music by mood', [m1] + music[1:], guard='DO_MUSIC', on_fail=
        "    Path('/kaggle/working/music.json').write_text(json.dumps({'ok': False, 'tracks': {}, "
        "'error': 'Music stopped on Kaggle: ' + PART_ERROR}))")

code("""print('Done. Outputs:')
for p in sorted(Path('/kaggle/working').rglob('*')):
    if p.is_file() and p.suffix in ('.mp4', '.flac', '.json', '.png'):
        print(' ', p.relative_to('/kaggle/working'), p.stat().st_size)
""")

nb = {"cells": cells, "metadata": {
    "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
    "language_info": {"name": "python"}}, "nbformat": 4, "nbformat_minor": 5}
(HERE / 'storyforge_film.ipynb').write_text(json.dumps(nb, indent=1, ensure_ascii=False), encoding='utf-8')
print('wrote storyforge_film.ipynb with', len(cells), 'cells')
