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
ENGINE = tts.get('engine', 'parler')
if ENGINE in ('chatterbox', 'kokoro'):
    # English: Chatterbox (Resemble AI, MIT) + Kokoro (Apache-2.0) for each
    # character's base voice. Versions checked to install together on 3.11.
    vsh('apt-get -qq -y install espeak-ng > /dev/null 2>&1')
    tts_ok = tts_ok and vsh(f'uv pip install -q -p {TPY} "torch==2.6.0" "torchaudio==2.6.0" '
                            + ('"chatterbox-tts @ git+https://github.com/resemble-ai/chatterbox.git" '
                               if ENGINE == 'chatterbox' else '') +
                            '"kokoro>=0.9.4" soundfile '
                            # misaki needs this spaCy model and would try to pip-install it at
                            # run time, but a uv env has no pip: install it now.
                            '"en-core-web-sm @ https://github.com/explosion/spacy-models/releases/download/en_core_web_sm-3.8.0/en_core_web_sm-3.8.0-py3-none-any.whl"') == 0
else:
    tts_ok = tts_ok and vsh(f'uv pip install -q -p {TPY} "torch==2.6.0" "torchaudio==2.6.0" "numpy<2" '
                            # protobuf ends up at 4.25 here; sentencepiece 0.2.1+ needs 5.26+
                            # (ImportError: runtime_version). 0.2.0 works with 4.25.
                            '"sentencepiece==0.2.0" '
                            'soundfile "parler-tts @ git+https://github.com/huggingface/parler-tts.git"') == 0
if not tts_ok:
    vres['error'] = f'Could not install the AI voices ({ENGINE}) on Kaggle. ' + globals().get('LAST_ERROR', '')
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
CB_GEN = r"""
import json, sys, numpy as np, soundfile as sf, torch, torchaudio as ta
from kokoro import KPipeline
job = json.load(open(sys.argv[1], encoding='utf-8'))
out = sys.argv[2]
dev = 'cuda' if torch.cuda.is_available() else 'cpu'
res = {'done': [], 'errors': {}}
pipes = {}
def kokoro(text, voice, speed=0.95):
    lc = voice[0]  # 'a' American, 'b' British
    if lc not in pipes:
        pipes[lc] = KPipeline(lang_code=lc)
    parts = [a for _, _, a in pipes[lc](text, voice=voice, speed=speed)]
    return np.concatenate([p.numpy() if hasattr(p, 'numpy') else p for p in parts])
# 1) a ~10 s reference clip per voice, spoken by Kokoro
REF = ('Some secrets are hidden in plain sight. Listen closely, because tonight, '
       'everything is going to change, and nothing will ever be the same again.')
refs = {}
for v in sorted({l['voice'] for l in job['lines']}):
    try:
        path = f'/kaggle/temp/ref_{v}.wav'
        sf.write(path, kokoro(REF, v), 24000)
        refs[v] = path
    except Exception as e:
        print('ref failed', v, e, flush=True)
# 2) every line with Chatterbox, cloning that voice, with emotion
cb = None
if job.get('engine') == 'chatterbox':
    try:
        from chatterbox.tts import ChatterboxTTS
        cb = ChatterboxTTS.from_pretrained(device=dev)
    except Exception as e:
        print('Chatterbox not loaded, Kokoro only:', repr(e), flush=True)
for l in job['lines']:
    n = int(l['scene_number'])
    dest = f'{out}/scene_{n:03d}.wav'
    try:
        if cb is not None and l['voice'] in refs:
            torch.manual_seed(1234)
            ex = float(l.get('exaggeration', 0.5))
            wav = cb.generate(l['text'], audio_prompt_path=refs[l['voice']], exaggeration=ex,
                              cfg_weight=0.3 if ex >= 0.7 else 0.5)
            ta.save(dest, wav.cpu(), cb.sr)
        else:
            sf.write(dest, kokoro(l['text'], l['voice'], float(l.get('speed', 0.95))), 24000)
        res['done'].append(n)
        print('voice', n, 'ok', flush=True)
    except Exception as e:
        try:  # a line Chatterbox can't say: Kokoro alone
            sf.write(dest, kokoro(l['text'], l['voice'], float(l.get('speed', 0.95))), 24000)
            res['done'].append(n)
            print('voice', n, 'ok (Kokoro)', flush=True)
        except Exception as e2:
            res['errors'][str(n)] = repr(e)[:200] + ' / ' + repr(e2)[:100]
            print('voice', n, 'failed:', e, e2, flush=True)
json.dump(res, open(sys.argv[3], 'w'))
"""
if tts_ok:
    if globals().get('ENGINE') in ('chatterbox', 'kokoro'):
        GEN = CB_GEN
    Path('/kaggle/temp/tts_gen.py').write_text(GEN, encoding='utf-8')
    Path('/kaggle/temp/tts_job.json').write_text(
        json.dumps({'lines': tts.get('lines', []), 'engine': ENGINE}, ensure_ascii=False), encoding='utf-8')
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
# The app sends no phone voices with AI voices (keeps the job small): a scene
# whose AI voice failed has no sound to sync to, so it is left as it is.
if FULL.get('lipsync'):
    FULL['lipsync']['scenes'] = [s for s in FULL['lipsync']['scenes'] if s.get('voice_b64')]
'''
