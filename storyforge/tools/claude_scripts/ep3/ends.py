import json, numpy as np, librosa
P=json.load(open('plan.json')); segs=P['segs']
y,sr=librosa.load('/tmp/e3/ta.wav',sr=16000)
S=np.abs(librosa.stft(y,n_fft=512,hop_length=160)); f=librosa.fft_frequencies(sr=sr,n_fft=512)
sp=20*np.log10(S[(f>250)&(f<4000)].sum(0)+1e-6)
fps=100
for i,s in enumerate(segs):
    nxt=segs[i+1]['t'] if i+1<len(segs) else 289.8
    a=int(s['end']*fps); lim=int((nxt-0.02)*fps)
    # bed level: 20th percentile in a window around the line
    w=sp[int((s['t']-3)*fps):int((nxt+2)*fps)]; bed=np.percentile(w,15); pk=np.percentile(sp[int(s['t']*fps):a],90)
    thr=bed+0.35*(pk-bed)
    e=a
    # extend while there is speech-like energy within next 0.25s
    while e<lim and (sp[e:e+25]>thr).any(): e+=1
    s['end2']=round(min(e,lim)/fps+0.03,3)
    if s['end2']-s['end']>0.08: print(i,s['sp'],'k%.2f'%s['k'],'end',round(s['end'],2),'->',s['end2'],'next',round(nxt,2))
json.dump(P,open('plan_e.json','w'))
