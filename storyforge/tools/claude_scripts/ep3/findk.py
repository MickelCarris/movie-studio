import json, numpy as np, librosa
L=json.load(open('lines.json'))
y,sr=librosa.load('/tmp/e3/ta.wav',sr=16000)
M=librosa.power_to_db(librosa.feature.melspectrogram(y=y,sr=sr,hop_length=160,n_mels=40))
M=(M-M.mean(0))
res=[]
for l in L:
    v,_=librosa.load(l['f'],sr=16000)
    best=(-9,0,0)
    a=int((l['en_s']-3)*100); b=int((l['en_s']+l['slot']+3)*100)
    W=M[:,max(0,a):b]
    for k in np.arange(1.0,2.21,0.05):
        vv=librosa.effects.time_stretch(v,rate=k)
        Q=librosa.power_to_db(librosa.feature.melspectrogram(y=vv,sr=sr,hop_length=160,n_mels=40)); Q=Q-Q.mean(0)
        n=Q.shape[1]
        if n>=W.shape[1]: continue
        qn=Q/ (np.linalg.norm(Q)+1e-9)
        for off in range(0,W.shape[1]-n,3):
            w=W[:,off:off+n]; c=(qn*w).sum()/(np.linalg.norm(w)+1e-9)
            if c>best[0]: best=(c,k,(max(0,a)+off)/100)
    res.append(dict(i=l['i'],k=round(float(best[1]),2),t=round(best[2],2),c=round(float(best[0]),2)))
    print(l['i'],l['sp'],'natural',l['ta'],'slot',l['slot'],'-> speed',res[-1])
json.dump(res,open('tamil_video_k.json','w'))
