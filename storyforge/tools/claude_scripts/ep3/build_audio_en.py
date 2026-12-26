import json, numpy as np, soundfile as sf, subprocess
P=json.load(open('plan_en.json')); pieces=P['pieces']; X=P['segs']
FPS=30; SR=48000
E,_=sf.read('en2_48.wav'); N=len(E)
EN=[x for x in json.load(open('en_tx.json')) if x['speaker']!='SFX']
REG=[0,19.12,26.25,40.47,93.7,170.7,191.2,232.7,258.5,269.9,1e9]
reg=lambda t: max(i for i,r in enumerate(REG) if r<=t)
fr=lambda t: int(max(0,min(N,t*SR)))
ez=np.zeros(N,bool)
for x in EN: ez[fr(x['start']-0.15):fr(x['end']+0.35)]=True
hop=int(0.05*SR)
def rms(z): return np.sqrt(np.mean(z**2))+1e-7
# english voice active level
act=[]
for x in EN:
    z=E[fr(x['start']):fr(x['end'])].mean(1)
    r=np.array([rms(z[i:i+hop]) for i in range(0,len(z)-hop,hop)])
    if len(r): act+=list(r[r>np.percentile(r,60)])
target=np.median(act); print('english active rms %.4f'%target)
RB={}
def region_bed(R):
    if R in RB: return RB[R]
    a,b=fr(REG[R]),fr(min(REG[R+1],N/SR)); parts=[]; i=a
    while i<b-hop:
        if not ez[i]:
            j=i
            while j<b-hop and not ez[j]: j+=hop
            if j-i>=int(0.4*SR):
                seg=E[i:j]; r=np.array([rms(seg[k:k+hop]) for k in range(0,len(seg)-hop,hop)])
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
base=E.copy(); i=0
while i<N:
    if ez[i]:
        j=i
        while j<N and ez[j]: j+=1
        bb=bed(reg(i/SR),j-i); f=min(int(0.03*SR),(j-i)//3)
        if f>0:
            r=np.linspace(0,1,f)[:,None]; bb[:f]=E[i:i+f]*(1-r)+bb[:f]*r; bb[-f:]=bb[-f:]*(1-r[::-1]*0+ (1-r))+E[j-f:j]*r if False else bb[-f:]*(1-r)+E[j-f:j]*r
        base[i:j]=bb; i=j
    else: i+=1
def load(f):
    v,vsr=sf.read(f)
    if vsr!=SR:
        subprocess.run(['ffmpeg','-v','error','-y','-i',f,'-ar',str(SR),'/tmp/vv.wav']); v,_=sf.read('/tmp/vv.wav')
    if v.ndim==1: v=np.stack([v,v],1)
    z=v.mean(1); r=np.array([rms(z[i:i+hop]) for i in range(0,len(z)-hop,hop)])
    a=np.median(r[r>np.percentile(r,60)]); return v*(target/a)
chunks=[]
for p in pieces:
    if p['type']=='copy': chunks.append(base[int(p['a']/FPS*SR):int(p['b']/FPS*SR)].copy()); continue
    s=X[p['line']]; need=int(p['n']/FPS*SR)
    seg=bed(reg(p['a']/FPS),need); v=load(s['f'])
    off=int(max(0,s['t']-p['a']/FPS)*SR); m=min(len(v),need-off)
    seg[off:off+m]+=v[:m]; chunks.append(seg)
f=int(0.008*SR); out=[]
for k,c in enumerate(chunks):
    if len(c)>2*f:
        if k>0: c[:f]*=np.linspace(0.5,1,f)[:,None]
        if k<len(chunks)-1: c[-f:]*=np.linspace(1,0.5,f)[:,None]
    out.append(c)
Y=np.concatenate(out)
# replace intro / outro audio at their new positions
t=0; pos={}
for p in pieces:
    n=p['b']-p['a'] if p['type']=='copy' else p['n']
    if p['type']=='copy':
        for s0,name in ((787,'intro'),(8096,'outro')):
            if p['a']<=s0<p['b']: pos[name]=t+(s0-p['a'])
    t+=n
for name,fn,nf in (('intro','/mnt/user-data/outputs/Golden Seed Stories Tamil - intro.mp4',216),('outro','/mnt/user-data/outputs/Golden Seed Stories Tamil - outro.mp4',600)):
    subprocess.run(['ffmpeg','-v','error','-y','-i',fn,'-vn','-ac','2','-ar',str(SR),'/tmp/io.wav']); a,_=sf.read('/tmp/io.wav')
    s=int(pos[name]/FPS*SR); L=int(nf/FPS*SR); a=a[:L]
    if len(a)<L: a=np.pad(a,((0,L-len(a)),(0,0)))
    g=int(0.02*SR); Y[s-g:s]*=np.linspace(1,0,g)[:,None]
    Y[s:s+L]=a[:len(Y)-s] if s+L>len(Y) else a
    print(name,'at %.2f s'%(pos[name]/FPS))
w=int(0.01*SR); env=np.abs(Y).max(1)
from numpy.lib.stride_tricks import sliding_window_view as sw
mx=sw(np.pad(env,(w,w)),2*w+1).max(1)[:len(env)]
gain=np.minimum(1,0.95/np.maximum(mx,1e-6)); gain=np.convolve(gain,np.ones(2*w)/(2*w),'same'); gain=np.minimum(gain,np.minimum(1,0.97/np.maximum(env,1e-6)))
Y=Y*gain[:,None]; print('limited %.2f%%'%(100*np.mean(gain<0.999)),'len %.2f'%(len(Y)/SR))
sf.write('new_audio_en.wav',Y,SR)
