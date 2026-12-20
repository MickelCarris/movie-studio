import numpy as np, soundfile as sf
from scipy.signal import resample_poly
import sfx as X, score as M
SR=X.SR
class Mixer:
    def __init__(s,plan,T,vodir):
        s.plan=plan; s.N=int((T+0.5)*SR); s.out=np.zeros(s.N); s.vo=np.zeros(s.N); s.mus=np.zeros(s.N); s.S={p['sid']:p for p in plan}; s.vodir=vodir
    def put(s,buf,t,x,g=1.0):
        i=int(t*SR)
        if i>=s.N or i<0: return
        m=min(len(x),s.N-i); buf[i:i+m]+=x[:m]*g
    def at(s,sid,dt,x,g=1.0): s.put(s.out,s.S[sid]['t0']+dt,x,g)
    def span(s,a,b): t0=s.S[a]['t0']; return t0, s.S[b]['t0']+s.S[b]['d']-t0
    def amb(s,a,b,fn,g): t0,d=s.span(a,b); s.put(s.out,t0,fn(d),g)
    def cue(s,a,b,layers,da=0.0,db=0.0):
        t0,d=s.span(a,b); t0+=da; d+=db-da
        for fn,g in layers: s.put(s.mus,t0,M.fade(fn(d),1.2,1.5),g)
    def hitat(s,sid,dt,g=0.8): s.put(s.mus,s.S[sid]['t0']+dt,M.hit(),g)
    def riserto(s,sid,dt,d=2.5,g=0.6): s.put(s.mus,s.S[sid]['t0']+dt-d,M.riser(d),g)
    def voices(s,tree_fx=True):
        for p in s.plan:
            if not p['line']: continue
            a,sr=sf.read(f"{s.vodir}/{p['sid']}.wav"); a=resample_poly(a,SR,sr); a=a/(np.sqrt((a**2).mean())+1e-9)*0.08
            off=0
            if p['sp']=='Tree':
                a=X.tree_fx(a)
            elif p['sp']=='Narrator': a=X.reverb(a,1.0,0.12)
            s.put(s.vo,p['t0']+p['lead']+off,a)
    def write(s,path):
        e=np.convolve(np.abs(s.vo),np.ones(int(0.15*SR))/int(0.15*SR),'same'); v=np.clip(e/0.05,0,1)
        mix=s.vo+s.out*0.55*(1-0.5*v)+s.mus*0.5*(1-0.55*v)
        sf.write(path,mix/(np.abs(mix).max()+1e-9)*0.9,SR)
