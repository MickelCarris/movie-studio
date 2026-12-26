# Episode 4 English voices (Kokoro, offline). Tamil names and Tamil foods are spoken
# with Tamil pronunciation: those words are replaced by Tamil phonemes (IPA) inside
# the line, the rest of the line is phonemised normally.
import json, os, re, numpy as np, soundfile as sf
from kokoro_onnx import Kokoro
V = {'Malli': ('af_sky', 1.0), 'Bala': ('am_puck', 1.08), 'Grandma': ('bf_emma', .86), 'Murugan': ('am_fenrir', 1.0),
     'Kaakai': ('bm_fable', .98), 'Tree': ('bm_george', .72), 'Narrator': ('am_onyx', .92),
     'Young Grandma': ('af_nicole', 1.0), 'Valli': ('af_bella', 1.0), 'Kandasamy': ('am_santa', 0.97),
     "Malli's Voice": ('af_sky', 0.9)}
TAMIL = {  # Tamil pronunciation (as Tamil people say them)
    'murugan': 'mˈʊɾʊɡən', 'valli': 'vˈʌlːi', 'kandasamy': 'kˈʌndʌsaːmi', 'malli': 'mˈʌlːi',
    'kaakai': 'kˈaːkaɪ', 'vadai': 'vˈʌɖaɪ', 'payasam': 'pˈaːjʌsʌm', 'sambar': 'sˈaːmbaːɾ',
    'murukku': 'mˈʊɾʊkːʊ', 'paati': 'pˈaːʈːi',
}
k = Kokoro('/home/claude/ep1/models/kokoro.onnx', '/home/claude/ep1/models/voices.bin')
WORD = re.compile(r"\b(" + "|".join(TAMIL) + r")\b", re.I)

def phon(text, lang):
    out, pos = [], 0
    for m in WORD.finditer(text):
        part = text[pos:m.start()]
        if part.strip():
            out.append(k.tokenizer.phonemize(part, lang))
        out.append(TAMIL[m.group(1).lower()])
        pos = m.end()
    if text[pos:].strip():
        out.append(k.tokenizer.phonemize(text[pos:], lang))
    s = ' '.join(x.strip() for x in out)
    return re.sub(r'\s+([,.!?…])', r'\1', s)

os.makedirs('vo_en', exist_ok=True); lines = []
for p in (1, 2):
    n = 0
    for ln in open(f'ep4_part{p}.txt'):
        m = re.match(r"^([A-Z][A-Za-z' ]+): (.+)$", ln.strip())
        if not m or m.group(1) in ('TITLE',): continue
        n += 1; sp, tx = m.groups(); vid = f'p{p}_{n:02d}'
        voice, spd = V[sp]
        lang = 'en-gb' if voice.startswith('b') else 'en-us'
        a, sr = k.create(phon(tx, lang), voice=voice, speed=spd, lang=lang, is_phonemes=True)
        a = np.asarray(a, np.float32)
        if sp == "Malli's Voice":  # far away inside the tree: soft echo
            d1, d2 = int(sr * 0.11), int(sr * 0.23)
            e = a.copy(); e[d1:] += 0.45 * a[:-d1]; e[d2:] += 0.25 * a[:-d2]
            a = 0.8 * e / max(1e-6, np.abs(e).max())
        sf.write(f'vo_en/{vid}.wav', a, sr, subtype='PCM_16')
        lines.append({'id': vid, 'sp': sp, 'text': tx, 'dur': round(len(a)/sr, 2)})
json.dump(lines, open('lines_en.json', 'w'), indent=1)
print(len(lines), round(sum(l['dur'] for l in lines), 1), 's of speech')
print(phon('Good morning Murugan, Valli and Kandasamy. Vadai, payasam, sambar, murukku.', 'en-us'))
