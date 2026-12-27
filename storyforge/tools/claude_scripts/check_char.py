# Checks one character's new Tamil lines against their FIRST APPEARANCE:
# split lengths, voice (vmatch MFCC+pitch distance), pitch, pitch range, speed,
# and a hear-back transcription (gemini-flash-lite, text quota).
# usage: python3 check_char.py SPEAKER DIR [--hear]
import sys, os, json, re, base64, urllib.request, numpy as np, soundfile as sf, librosa
sys.path.insert(0, '/home/claude/ep4ta'); sys.path.insert(0, '/home/claude/ep1'); sys.path.insert(0, '/home/claude/tamil')
from modm import ep1, stats, ltr
from vmatch import feats, dist
sp, d = sys.argv[1], sys.argv[2]
TA = json.load(open('/home/claude/ep4ta/ta4.json')); L = json.load(open('/home/claude/ep4/lines_en.json'))
ids = [l['id'] for l in L if (('Malli' if l['sp'] == "Malli's Voice" else l['sp']) == sp)]
items = [(f'{d}/{i}.wav', TA[i]) for i in ids if os.path.exists(f'{d}/{i}.wav')]
def first_refs(sp):
    if sp in ('Valli', 'Kandasamy'):
        e3 = json.load(open('/home/claude/ep3/lines.json'))
        key = 'wife' if sp == 'Valli' else 'kandasamy'
        return [('/home/claude/ep3/' + l['f_old'], None) for l in e3 if l['sp'] == key]
    return ep1(sp)[:8]
refs = first_refs(sp)
def so(p):
    a, sr = sf.read(p); a = np.asarray(a, np.float32); a = a.mean(1) if a.ndim > 1 else a
    iv = librosa.effects.split(a, top_db=32); return (np.concatenate([a[s:e] for s, e in iv]), sr)
D = dist(feats([so(p) for p, _ in items]), feats([so(p) for p, _ in refs]))
def summ(it):
    rows = []
    for p, t in it:
        r, rate, f0 = stats(p, t if t else 'x' * 10)
        rows.append((r, rate if t else np.nan, f0))
    a = np.array(rows); return np.nanmedian(a[:, 0]), np.nanmedian(a[:, 1]), np.nanmedian(a[:, 2])
nr, ns, nf = summ(items); rr, rs, rf = summ(refs)
out = {'speaker': sp, 'lines': len(items), 'voice_distance': round(float(D), 2),
       'pitch': [round(float(nf)), round(float(rf))], 'range_st': [round(float(nr), 1), round(float(rr), 1)],
       'speed': [round(float(ns), 2), None if np.isnan(rs) else round(float(rs), 2)]}
if '--hear' in sys.argv:
    parts = [{'text': f'You will hear {len(items)} short Tamil audio clips in order. Write exactly what is said in each, in Tamil script. Answer ONLY a JSON list of {len(items)} strings.'}]
    for k, (p, _) in enumerate(items):
        parts += [{'text': f'Clip {k+1}:'}, {'inlineData': {'mimeType': 'audio/wav', 'data': base64.b64encode(open(p, 'rb').read()).decode()}}]
    req = urllib.request.Request('https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-lite-latest:generateContent',
        data=json.dumps({'contents': [{'role': 'user', 'parts': parts}], 'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0}}).encode(),
        headers={'x-goog-api-key': os.environ['GK'], 'Content-Type': 'application/json'})
    txt = ''.join(p.get('text', '') for p in json.load(urllib.request.urlopen(req, timeout=240))['candidates'][0]['content']['parts'])
    heard = json.loads(txt[txt.index('['):txt.rindex(']') + 1])
    def sim(a, b):
        a = re.sub(r'[\s\W]', '', a); b = re.sub(r'[\s\W]', '', b)
        import difflib; return difflib.SequenceMatcher(None, a, b).ratio()
    out['hear'] = {i: round(sim(t, h), 2) for (p, t), i, h in zip(items, ids, heard + [''] * len(items))}
print(json.dumps(out, ensure_ascii=False))
