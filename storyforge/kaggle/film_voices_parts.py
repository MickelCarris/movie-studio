"""Code of step 0 (AI voices, Indic Parler-TTS) of storyforge_film.ipynb,
used by make_film_nb.py."""

TTS_SETUP = r'''import json, base64, subprocess, os
from pathlib import Path
tts = FULL.get('tts') or {}
VOUT = Path('/kaggle/working/voices')
VOUT.mkdir(parents=True, exist_ok=True)
vres = {'ok': False, 'done': [], 'errors': {}, 'error': None}
def vsave():
    Path('/kaggle/working/voices.json').write_text(json.dumps(vres, indent=1), encoding='utf-8')

def vsh(cmd, env=None):
    print('$', cmd[:200])
    r = subprocess.run(cmd, shell=True, text=True, capture_output=True,
                       env=dict(os.environ, MPLBACKEND='Agg', **(env or {})))
    print(r.stdout[-3000:], r.stderr[-3000:])
    if r.returncode != 0:
        globals()['LAST_ERROR'] = ' '.join((r.stderr or r.stdout or '').strip().splitlines()[-3:])[-400:]
    return r.returncode

# Indic Parler-TTS pins transformers 4.46.1: its own Python 3.11 env (uv).
Path('/kaggle/temp').mkdir(parents=True, exist_ok=True)
TENV = Path('/kaggle/temp/ttsenv')
TPY = str(TENV / 'bin' / 'python')
tts_ok = vsh('pip install -q uv') == 0 and vsh(f'uv venv -q -p 3.11 {TENV}') == 0
tts_ok = tts_ok and vsh(f'uv pip install -q -p {TPY} "torch==2.6.0" "torchaudio==2.6.0" "numpy<2" '
                        'soundfile "parler-tts @ git+https://github.com/huggingface/parler-tts.git"') == 0
if not tts_ok:
    vres['error'] = 'Could not install Indic Parler-TTS on Kaggle. ' + globals().get('LAST_ERROR', '')
    vsave()
'''

TTS_GEN = r'''GEN = r"""
import json, sys, torch, soundfile as sf
from parler_tts import ParlerTTSForConditionalGeneration
from transformers import AutoTokenizer
job = json.load(open(sys.argv[1], encoding='utf-8'))
out = sys.argv[2]
dev = 'cuda' if torch.cuda.is_available() else 'cpu'
name = 'ai4bharat/indic-parler-tts'
model = ParlerTTSForConditionalGeneration.from_pretrained(name).to(dev)
tok = AutoTokenizer.from_pretrained(name)
dtok = AutoTokenizer.from_pretrained(model.config.text_encoder._name_or_path)
res = {'done': [], 'errors': {}}
for l in job['lines']:
    n = int(l['scene_number'])
    try:
        torch.manual_seed(int(l.get('seed', 0)))  # same seed + description = same voice
        d = dtok(l['description'], return_tensors='pt').to(dev)
        p = tok(l['text'], return_tensors='pt').to(dev)
        g = model.generate(input_ids=d.input_ids, attention_mask=d.attention_mask,
                           prompt_input_ids=p.input_ids, prompt_attention_mask=p.attention_mask)
        sf.write(f'{out}/scene_{n:03d}.wav', g.cpu().numpy().squeeze(), model.config.sampling_rate)
        res['done'].append(n)
        print('voice', n, 'ok', flush=True)
    except Exception as e:
        res['errors'][str(n)] = repr(e)[:300]
        print('voice', n, 'failed:', e, flush=True)
json.dump(res, open(sys.argv[3], 'w'))
"""
if tts_ok:
    Path('/kaggle/temp/tts_gen.py').write_text(GEN, encoding='utf-8')
    Path('/kaggle/temp/tts_job.json').write_text(
        json.dumps({'lines': tts.get('lines', [])}, ensure_ascii=False), encoding='utf-8')
    vsh(f'{TPY} /kaggle/temp/tts_gen.py /kaggle/temp/tts_job.json {VOUT} /kaggle/temp/tts_res.json',
        env={'HF_TOKEN': tts.get('hf_token', '')})
    try:
        r = json.loads(Path('/kaggle/temp/tts_res.json').read_text())
        vres['done'], vres['errors'] = r['done'], r['errors']
    except Exception:
        pass
    vres['ok'] = bool(vres['done'])
    if not vres['ok']:
        err = globals().get('LAST_ERROR', '') or next(iter(vres['errors'].values()), '')
        if '401' in err or '403' in err or 'gated' in err.lower():
            err = ('Hugging Face refused the model: open huggingface.co/ai4bharat/indic-parler-tts, '
                   'tap "Agree and access", and check the key in StoryForge Settings. ') + err[-200:]
        vres['error'] = 'AI voices failed. ' + err
    vsave()
    print('AI voices:', vres['done'], 'failed:', list(vres['errors']))
'''

LIPSYNC_USES_AI_VOICES = r'''import base64
for _s in (FULL.get('lipsync') or {}).get('scenes', []):
    _v = Path(f"/kaggle/working/voices/scene_{int(_s['scene_number']):03d}.wav")
    if _v.exists():
        _s['voice_b64'] = base64.b64encode(_v.read_bytes()).decode()
        print('Lip sync uses the AI voice for scene', _s['scene_number'])
'''
