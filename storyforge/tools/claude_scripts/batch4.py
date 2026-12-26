# Episode 4 Tamil voices, the Episode 1 way: ONE request per character with all
# of that character's lines (2-second pauses), same model for everyone, then split.
import sys, json, os, numpy as np, soundfile as sf
sys.path.insert(0, '/home/claude/tamil'); import gem_tts as G
G.V.update({
 'Malli': ('Leda', 'a curious, brave 9-year-old Tamil village girl, natural and expressive'),
 'Bala': ('Achird', 'a friendly young Tamil boy with a high childlike voice, excited and a bit scared'),
 'Murugan': ('Fenrir', 'a loud, bossy but forgetful Tamil village headman, comic'),
 'Kaakai': ('Algenib', 'a dry, sarcastic, gravelly talking crow, deadpan'),
 'Tree': ('Algieba', 'an ancient magical tree speaking slowly in a deep, calm, eerie voice, every word clear, not whispering'),
 'Young Grandma': ('Kore', 'a brave 9-year-old Tamil girl from long ago, soft and sad'),
 'Valli': ('Aoede', 'a loud, sharp Tamil village wife scolding her husband, comic, quick tongue'),
 'Kandasamy': ('Puck', 'a fast-talking, cheerful, greedy Tamil moneylender, comic'),
})
MODEL = sys.argv[1] if len(sys.argv) > 1 else 'gemini-3.1-flash-tts-preview'
only = sys.argv[2].split(',') if len(sys.argv) > 2 else None
TA = json.load(open('ta4.json'))
L = json.load(open('/home/claude/ep4/lines_en.json'))
by = {}
for l in L:
    sp = 'Malli' if l['sp'] == "Malli's Voice" else l['sp']
    by.setdefault(sp, []).append(l['id'])
os.makedirs('vo_ta', exist_ok=True)
def split(a, sr, n):
    hop = int(0.02 * sr); e = np.array([np.sqrt((a[i:i+hop]**2).mean()) for i in range(0, len(a)-hop, hop)])
    th = max(e.max() * 0.03, 1e-4); sil = e < th; runs = []; i = 0
    while i < len(sil):
        if sil[i]:
            j = i
            while j < len(sil) and sil[j]: j += 1
            if i > 0 and j < len(sil): runs.append((j-i, i, j))
            i = j
        else: i += 1
    runs = sorted(runs, reverse=True)[:n-1]; cuts = sorted(((i+j)//2)*hop for _, i, j in runs)
    edges = [0] + cuts + [len(a)]
    return [a[edges[k]:edges[k+1]] for k in range(n)], sorted(r[0]*0.02 for r in runs)
report = {}
for sp, ids in by.items():
    if only and sp not in only: continue
    lines = [TA[i] for i in ids]
    voice, style = G.V[sp]
    style += os.environ.get('EXTRA_'+sp.replace(' ','_'), '')
    G.V['_b'] = (voice, style + (f'. There are {len(lines)} separate lines; leave a long silent pause of two seconds between each line' if len(lines) > 1 else ''))
    a, sr = G.tts_old('_b', '\n\n'.join(lines), model=MODEL)
    sf.write(f'vo_ta/_{sp}.wav', a, sr)
    segs, gaps = split(a, sr, len(lines))
    exp = np.array([len(x) for x in lines], float); got = np.array([len(s)/sr for s in segs])
    ratio = got / (exp / exp.sum() * got.sum())
    print(sp, 'gaps', [round(g, 2) for g in gaps], 'ratio', np.round(ratio, 2), flush=True)
    for i, s in zip(ids, segs):
        nz = np.where(np.abs(s) > np.abs(s).max() * 0.02)[0]
        s = s[max(0, nz[0]-int(0.05*sr)):nz[-1]+int(0.1*sr)] if len(nz) else s
        sf.write(f'vo_ta/{i}.wav', s, sr)
    report[sp] = [round(float(r), 2) for r in ratio]
json.dump(report, open(f'report_{"_".join(only) if only else "all"}.json', 'w'))
