import json, numpy as np, soundfile as sf
A=json.load(open('align.json')); S=json.load(open('split.json'))
info={}
for n in S:
    y,sr=sf.read(f'vo_raw/{n}.wav'); y=y if y.ndim==1 else y.mean(1)
    hop=int(sr*0.01); e=np.array([np.sqrt(np.mean(y[i:i+hop]**2)) for i in range(0,len(y)-hop,hop)]); db=20*np.log10(e+1e-9)
    L=sorted(A[n]['lines'],key=lambda l:l['n'])
    if n=='young_grandma': L[0]['start']=0.9  # drop gasp before
    bounds=[]
    for k,l in enumerate(L):
        s=l['start']; en=l['end']
        lo=max(0,s-0.5) if k==0 else (L[k-1]['end']+s)/2-0.35
        # start: first frame above thr after the min point between previous end and this start
        def quiet_point(a,b):
            a=int(max(0,a)*100); b=int(min(len(db)-1,b*100)); 
            return (a+int(np.argmin(db[a:b+1])))/100 if b>a else a/100
        st = quiet_point(L[k-1]['end']-0.1, s+0.15) if k else max(0,s-0.4)
        nd = quiet_point(en-0.15, L[k+1]['start']+0.1) if k<len(L)-1 else min(len(y)/sr, en+0.6)
        # trim silence inside [st,nd]
        a=int(st*100); b=int(nd*100); thr=db.max()-42
        seg=np.where(db[a:b]>thr)[0]
        ts=(a+seg[0])/100-0.06; te=(a+seg[-1])/100+0.12
        ts=max(ts,st); te=min(te,nd)
        z=y[int(ts*sr):int(te*sr)].copy(); f=int(0.012*sr); z[:f]*=np.linspace(0,1,f); z[-f:]*=np.linspace(1,0,f)
        fn=f'vo/{n}_{k+1:02d}.wav'; sf.write(fn,z,sr)
        info[fn]=round(te-ts,2)
    print(n,[info[f'vo/{n}_{k+1:02d}.wav'] for k in range(len(L))])
json.dump(info,open('vo_dur.json','w'),indent=0)
