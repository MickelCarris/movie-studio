# Re-split each character's batch at the pauses that best match the expected
# line lengths (DP over all candidate silences), instead of just the longest gaps.
import sys, json, numpy as np, soundfile as sf
TA = json.load(open('ta4.json')); L = json.load(open('/home/claude/ep4/lines_en.json'))
by = {}
for l in L:
    by.setdefault('Malli' if l['sp'] == "Malli's Voice" else l['sp'], []).append(l['id'])
def cands(a, sr):
    hop = int(0.02 * sr); e = np.array([np.sqrt((a[i:i+hop]**2).mean()) for i in range(0, len(a)-hop, hop)])
    th = max(e.max() * 0.03, 1e-4); sil = e < th; out = []; i = 0
    while i < len(sil):
        if sil[i]:
            j = i
            while j < len(sil) and sil[j]: j += 1
            if i > 0 and j < len(sil) and (j - i) * 0.02 >= 0.25: out.append(((i + j) // 2 * hop, (j - i) * 0.02))
            i = j
        else: i += 1
    return out
for sp in (sys.argv[1:] or by):
    ids = by[sp]; n = len(ids)
    a, sr = sf.read(f'vo_ta/_{sp}.wav'); a = a.astype(np.float32)
    if n == 1:
        segs = [a]
    else:
        C = cands(a, sr); pos = [0] + [c[0] for c in C] + [len(a)]; gap = [0] + [c[1] for c in C] + [0]
        w = np.array([len(TA[i]) for i in ids], float); w /= w.sum()
        tot = len(a); exp_ = w * tot
        # dp[k][j]: best cost using k segments ending at boundary j
        m = len(pos); INF = 1e18
        dp = np.full((n + 1, m), INF); bk = np.zeros((n + 1, m), int); dp[0][0] = 0
        for k in range(1, n + 1):
            for j in range(1, m):
                if k == n and j != m - 1: continue
                if k < n and j == m - 1: continue
                for i in range(j):
                    if dp[k-1][i] >= INF: continue
                    seg = pos[j] - pos[i]
                    cost = dp[k-1][i] + (np.log(seg / exp_[k-1]))**2 - (0.3 * gap[j] if j < m - 1 else 0)
                    if cost < dp[k][j]: dp[k][j] = cost; bk[k][j] = i
        cuts = []; j = m - 1
        for k in range(n, 0, -1):
            i = bk[k][j]; cuts.append((pos[i], pos[j])); j = i
        cuts = cuts[::-1]; segs = [a[s:e] for s, e in cuts]
    w = np.array([len(TA[i]) for i in ids], float)
    got = np.array([len(s) / sr for s in segs]); ratio = got / (w / w.sum() * got.sum())
    print(sp, np.round(ratio, 2))
    for i, s in zip(ids, segs):
        nz = np.where(np.abs(s) > np.abs(s).max() * 0.02)[0]
        s = s[max(0, nz[0] - int(0.05 * sr)):nz[-1] + int(0.12 * sr)] if len(nz) else s
        sf.write(f'vo_ta/{i}.wav', s, sr)
