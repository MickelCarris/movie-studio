import json, numpy as np, soundfile as sf
P=json.load(open('plan.json')); pieces=P['pieces']
X=json.load(open('plan_de.json'))['segs']
FPS=30; SR=48000
A,_=sf.read('orig48.wav'); E,_=sf.read('en48.wav'); N=min(len(A),len(E)); A=A[:N]; E=E[:N]
EN=[x for x in json.load(open('en_tx.json')) if x['speaker']!='SFX']
REG=[0,19.12,26.25,40.47,93.7,170.7,191.2,232.7,258.5,269.9,1e9]
reg=lambda t: max(i for i,r in enumerate(REG) if r<=t)
fr=lambda t: int(max(0,min(N,t*SR)))
tz=np.zeros(N,bool); keepT=np.zeros(N,bool); ez=np.zeros(N,bool)
for i,s in enumerate(X):
    nt=X[i+1]['t'] if i+1<len(X) else 289.8
    vs=s['vs'] if s['cost']<0.3 else s['t']
    ve=s['ve'] if s['cost']<0.3 else s['end']
    e2=min(s['end2'],nt)
    a=min(s['t'],s['t0'],vs)-0.12; b=max(s['end'],s['end0'],ve,e2)+0.25
    tz[fr(a):fr(b)]=True
    if False: keepT[fr(min(s['t'],s['t0'],vs)-0.08):fr(max(s['end'],ve)+0.2)]=True
for x in EN: ez[fr(x['start']-0.12):fr(x['end']+0.3)]=True
# per-region gain for English: compare where both free
hop=int(0.05*SR)
def rms(z): return np.sqrt(np.mean(z**2))+1e-7
G={}
for R in range(len(REG)-1):
    a,b=fr(REG[R]),fr(min(REG[R+1],289.8)); rat=[]
    for i in range(a,b-hop,hop):
        if not tz[i:i+hop].any() and not ez[i:i+hop].any():
            rat.append(20*np.log10(rms(A[i:i+hop])/rms(E[i:i+hop])))
    G[R]=float(np.clip(np.median(rat),-8,8)) if len(rat)>10 else 0.0
print('E gain dB by region',{k:round(v,1) for k,v in G.items()})
gE=np.ones(N)
for R in G: gE[fr(REG[R]):fr(min(REG[R+1],N/SR))]=10**(G[R]/20)
# source map: 0=T 1=E 2=bed
src=np.where(keepT|~tz,0,np.where(~ez,1,2))
# bed pool per region from free samples (T free or E free), calm only
RB={}
def region_bed(R):
    if R in RB: return RB[R]
    a,b=fr(REG[R]),fr(min(REG[R+1],289.8)); parts=[]
    i=a
    while i<b-hop:
        if src[i]!=2 and not keepT[i]:
            j=i
            while j<b-hop and src[j]==src[i] and not keepT[j]: j+=hop
            if j-i>=int(0.4*SR):
                seg=(A[i+int(0.03*SR):j] if src[i]==0 else E[i+int(0.03*SR):j]*gE[i])
                r=np.array([rms(seg[k:k+hop]) for k in range(0,len(seg)-hop,hop)])
                calm=r<=1.6*np.median(r); k=0
                while k<len(calm):
                    if calm[k]:
                        m=k
                        while m<len(calm) and calm[m]: m+=1
                        if m-k>=6: parts.append(seg[k*hop:m*hop].copy())
                        k=m
                    else: k+=1
            i=j
        else: i+=hop
    if not parts: raise SystemExit(f'no bed {R}')
    xf=int(0.08*SR); out=parts[0]
    for p in parts[1:]:
        r=np.linspace(0,1,xf)[:,None]; out=np.concatenate([out[:-xf],out[-xf:]*(1-r)+p[:xf]*r,p[xf:]])
    RB[R]=out; return out
POS={}
def bed(R,need):
    b=region_bed(R); pos=POS.get(R,0); out=np.zeros((need,2)); o=0
    while o<need:
        if pos>=len(b)-1: pos=0
        m=min(need-o,len(b)-pos); out[o:o+m]=b[pos:pos+m]; o+=m; pos+=m
    POS[R]=pos; return out
# base track
base=np.zeros((N,2))
base[src==0]=A[src==0]; m1=src==1; base[m1]=E[m1]*gE[m1][:,None]
# fill bed runs
i=0
while i<N:
    if src[i]==2:
        j=i
        while j<N and src[j]==2: j+=1
        base[i:j]=bed(reg(i/SR),j-i); i=j
    else: i+=1
# smooth source switches: 30ms crossfade by blending around change points
ch=np.where(np.diff(src)!=0)[0]
xf=int(0.03*SR)
for c in ch:
    a=max(0,c-xf); b=min(N,c+xf)
    def get(s,lo,hi):
        if s==0: return A[lo:hi]
        if s==1: return E[lo:hi]*gE[lo:hi][:,None]
        return base[lo:hi]
    s0=src[c]; s1=src[c+1]
    if 2 in (s0,s1): 
        w=np.linspace(0,1,b-a)[:,None]; base[a:b]=base[a:b]  # bed already continuous enough; soft dip
        continue
    w=np.linspace(0,1,b-a)[:,None]; base[a:b]=get(s0,a,b)*(1-w)+get(s1,a,b)*w
print('source share T/E/bed %:',[round(100*np.mean(src==k),1) for k in range(3)])
# assemble new timeline
chunks=[]
for p in pieces:
    if p['type']=='copy': chunks.append(base[int(p['a']/FPS*SR):int(p['b']/FPS*SR)]); continue
    s=X[p['line']]; need=int(p['n']/FPS*SR)
    seg=bed(reg(p['a']/FPS),need)
    v,vsr=sf.read(s['f']); 
    if vsr!=SR:
        import subprocess; subprocess.run(['ffmpeg','-v','error','-y','-i',s['f'],'-ar',str(SR),'/tmp/vv.wav']); v,_=sf.read('/tmp/vv.wav')
    if v.ndim==1: v=np.stack([v,v],1)
    off=int(max(0,s['t']-p['a']/FPS)*SR); m=min(len(v),need-off); g=1.05
    pk=np.abs(seg[off:off+m]+v[:m]*g).max()
    if pk>0.97: g*=0.97/pk
    seg[off:off+m]+=v[:m]*g; chunks.append(seg)
f=int(0.008*SR); out=[]
for k,c in enumerate(chunks):
    c=c.copy()
    if len(c)>2*f:
        if k>0: c[:f]*=np.linspace(0.5,1,f)[:,None]
        if k<len(chunks)-1: c[-f:]*=np.linspace(1,0.5,f)[:,None]
    out.append(c)
Y=np.concatenate(out); pk=np.abs(Y).max(); print('peak %.2f len %.2f'%(pk,len(Y)/SR))
w=int(0.01*SR); env=np.abs(Y).max(1)
pad=np.pad(env,(w,w)); from numpy.lib.stride_tricks import sliding_window_view as sw
mx=sw(pad,2*w+1).max(1)[:len(env)]
gain=np.minimum(1,0.95/np.maximum(mx,1e-6))
k=np.ones(w*2)/(w*2); gain=np.convolve(gain,k,'same'); gain=np.minimum(gain,np.minimum(1,0.97/np.maximum(env,1e-6)))
Y=Y*gain[:,None]; print('limited samples %.2f%%'%(100*np.mean(gain<0.999)))
sf.write('new_audio.wav',Y,SR)
