# Voice consistency check: compares a take with the reference voice of the same
# character (median pitch + average timbre). Lower = closer.
import numpy as np, soundfile as sf, librosa
def feats(paths):
    f0s, mf = [], []
    for p in paths:
        a, sr = sf.read(p) if isinstance(p, str) else p
        a = np.asarray(a, np.float32)
        if a.ndim > 1: a = a.mean(1)
        if sr != 24000: a = librosa.resample(a, orig_sr=sr, target_sr=24000); sr = 24000
        f, _, _ = librosa.pyin(a, fmin=60, fmax=600, sr=sr, frame_length=2048)
        f = f[~np.isnan(f)]
        if len(f): f0s.append(np.median(f))
        m = librosa.feature.mfcc(y=a, sr=sr, n_mfcc=20); mf.append(m[1:].mean(1))
    return float(np.median(f0s)), np.mean(mf, 0)
def dist(fa, fb):
    return abs(np.log(fa[0] / fb[0])) * 3 + np.linalg.norm(fa[1] - fb[1]) / 25
