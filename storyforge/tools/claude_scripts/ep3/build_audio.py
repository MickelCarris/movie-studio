import json, numpy as np, soundfile as sf, subprocess
P=json.load(open('plan.json')); segs=P['segs']; pieces=P['pieces']
FPS=30; SR=48000
subprocess.run(['ffmpeg','-v','error','-y','-i','/mnt/user-data/uploads/3d445378-episode3_tamil.mp4','-vn','-ac','2','-ar',str(SR),'orig48.wav'])
A,_=sf.read('orig48.wav')
subprocess.run(['ffmpeg','-v','error','-y','-i','/mnt/user-data/uploads/61ffcda0-episode3_english_v5.mp4','-vn','-ac','2','-ar',str(SR),'en48.wav'])
E,_=sf.read('en48.wav')
EN=[x for x in json.load(open('en_tx.json')) if x['speaker']!='SFX']
REG=[0,19.12,26.25,40.47,93.7,170.7,191.2,232.7,258.5,269.9,1e9]
reg=lambda t: max(i for i,r in enumerate(REG) if r<=t)
vint=[(s['t']-0.08,s['end']+0.1) for s in segs]
# gaps
gaps=[]; prev=0
for a,b in sorted(vint):
    if a-prev>0.6: gaps.append((prev+0.05,a-0.05))
    prev=max(prev,b)
gaps.append((prev+0.05,269.8))
gaps=[(a,b,'T') for a,b in gaps]
prev=0
for x in EN:
    if x['start']-0.1-prev>0.6: gaps.append((prev+0.1,x['start']-0.1,'E'))
    prev=x['end']+0.12
def stab(a,b,S):
    x=S[int(a*SR):int(b*SR)].mean(1); n=int(0.05*SR); r=np.array([np.sqrt(np.mean(x[i:i+n]**2))+1e-6 for i in range(0,len(x)-n,n)])
    return np.percentile(r,95)/np.median(r)
RB={}; DBG=[]
def region_bed(R):
    if R in RB: return RB[R]
    parts=[]
    for a,b,w in gaps:
        a=max(a,REG[R]); b=min(b,REG[R+1])
        if b-a<0.35: continue
        S=A if w=='T' else E
        x=S[int(a*SR):int(b*SR)]; n=int(0.05*SR)
        r=np.array([np.sqrt(np.mean(x[i:i+n]**2))+1e-6 for i in range(0,len(x)-n,n)])
        calm=r<=1.6*np.median(r)
        i=0
        while i<len(calm):
            if calm[i]:
                j=i
                while j<len(calm) and calm[j]: j+=1
                if j-i>=6: parts.append((x[i*n:j*n].copy(),a+i*0.05,w))
                i=j
            else: i+=1
    if not parts: print('NO BED',R,[d for d in DBG if d[0]==R]); raise SystemExit
    parts.sort(key=lambda x:x[1])
    xf=int(0.08*SR); out=parts[0][0]
    for p,_,_ in parts[1:]:
        r=np.linspace(0,1,xf)[:,None]
        out=np.concatenate([out[:-xf],out[-xf:]*(1-r)+p[:xf]*r,p[xf:]])
    RB[R]=(out,len(parts)); return RB[R]
POS={}
def bed_for(t0,t1,need,seed):
    R=reg(t0); bed,np_=region_bed(R)
    pos=POS.get(R,0); out=np.zeros((need,2)); o=0; xf=int(0.08*SR)
    while o<need:
        if pos>=len(bed)-xf: pos=0
        m=min(need-o,len(bed)-pos); out[o:o+m]=bed[pos:pos+m]; o+=m; pos+=m
    POS[R]=pos
    return out,(R,round(len(bed)/SR,1),np_)
chunks=[]; report=[]
for p in pieces:
    if p['type']=='copy':
        chunks.append(A[int(p['a']/FPS*SR):int(p['b']/FPS*SR)].copy()); continue
    s=segs[p['line']]; need=int(p['n']/FPS*SR)
    bed,src=bed_for(p['a']/FPS,p['b']/FPS,need,p['line'])
    v,vsr=sf.read(s['f']); assert vsr in (24000,48000,44100)
    if vsr!=SR:
        subprocess.run(['ffmpeg','-v','error','-y','-i',s['f'],'-ar',str(SR),'/tmp/vv.wav']); v,_=sf.read('/tmp/vv.wav')
    if v.ndim==1: v=np.stack([v,v],1)
    off=int(max(0,(s['t']-p['a']/FPS))*SR*1.0)
    seg=bed.copy(); m=min(len(v),need-off); g=1.05
    pk=np.abs(seg[off:off+m]+v[:m]*g).max()
    if pk>0.97: g*=0.97/pk
    seg[off:off+m]+=v[:m]*g
    chunks.append(seg); report.append((p['line'],s['sp'])+src)
# join with 15ms crossfade-less fades at joins
f=int(0.012*SR); out=[]
for c in chunks:
    c=c.copy()
    if len(c)>2*f: c[:f]*=np.linspace(0.3,1,f)[:,None]; c[-f:]*=np.linspace(1,0.3,f)[:,None]
    out.append(c)
Y=np.concatenate(out); pk=np.abs(Y).max(); print('peak',pk, 'len',len(Y)/SR)
if pk>0.98: Y*=0.98/pk
sf.write('new_audio.wav',Y,SR)
for r in report: print(r)
