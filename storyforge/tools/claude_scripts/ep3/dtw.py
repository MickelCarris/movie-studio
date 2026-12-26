import json, numpy as np, librosa
P=json.load(open('plan.json')); segs=P['segs']
y,sr=librosa.load('/tmp/e3/ta.wav',sr=16000); H=160; fps=sr/H
def feat(x):
    m=librosa.feature.mfcc(y=x,sr=sr,hop_length=H,n_mfcc=20)[1:]
    return (m-m.mean(1,keepdims=True))/(m.std(1,keepdims=True)+1e-6)
for i,s in enumerate(segs):
    v,_=librosa.load(s['f_old'],sr=sr)
    # trim pads by energy
    e=librosa.feature.rms(y=v,hop_length=H)[0]; thr=e.max()*0.05; idx=np.where(e>thr)[0]
    v=v[idx[0]*H:(idx[-1]+1)*H]
    prv=segs[i-1]['end'] if i else 0
    nxt=segs[i+1]['t'] if i+1<len(segs) else 289.8
    a=max(prv-0.1,s['t']-0.6); b=min(nxt+0.4,s['t']+len(v)/sr+1.5)
    w=y[int(a*sr):int(b*sr)]
    X=feat(v); Y=feat(w)
    D,wp=librosa.sequence.dtw(X,Y,subseq=True,metric='cosine')
    j0=wp[-1,1]; j1=wp[0,1]
    s['vs']=round(a+j0/fps,3); s['ve']=round(a+j1/fps,3); s['kd']=round((len(v)/sr)/max(0.1,s['ve']-s['vs']),2)
    s['cost']=round(float(D[-1,j1]/len(wp)),3)
    flag=' <<' if s['ve']>s['end']+0.1 or s['vs']<s['t']-0.15 else ''
    print(i,s['sp'][:8],'k',round(s['k'],2),'kd',s['kd'],'t',round(s['t'],2),'vs',s['vs'],'end',round(s['end'],2),'ve',s['ve'],'cost',s['cost'],flag)
json.dump(P,open('plan_d.json','w'))
