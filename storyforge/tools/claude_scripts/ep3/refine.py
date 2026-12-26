import json, numpy as np, librosa
L=json.load(open('lines.json'))
y,sr=librosa.load('/tmp/e3/ta.wav',sr=16000)
H=80
def mel(x): 
    M=librosa.power_to_db(librosa.feature.melspectrogram(y=x,sr=sr,hop_length=H,n_mels=48),ref=1.0)
    return M-M.mean(0)
M=mel(y); fps=sr/H
out=[]
for l in L:
    v,_=librosa.load(l['f'],sr=16000)
    a=int((l['en_s']-1.5)*fps); b=int((l['en_s']+l['slot']+1.0)*fps); W=M[:,a:b]
    best=(-9,1,0)
    for k in np.arange(1.0,2.01,0.02):
        Q=mel(librosa.effects.time_stretch(v,rate=k)); n=Q.shape[1]
        if n>=W.shape[1]: continue
        qn=Q/np.linalg.norm(Q)
        # vectorized sliding
        cs=[(qn*W[:,o:o+n]).sum()/(np.linalg.norm(W[:,o:o+n])+1e-9) for o in range(0,W.shape[1]-n)]
        o=int(np.argmax(cs))
        if cs[o]>best[0]: best=(cs[o],k,(a+o)/fps)
    c,k,t=best
    out.append(dict(i=l['i'],k=round(float(k),2),t=round(float(t),3),end=round(float(t+l['ta']/k),3),c=round(float(c),3)))
    print(out[-1], l['sp'], 'slot',l['slot'],'ta',l['ta'],flush=True)
json.dump(out,open('kt.json','w'))
