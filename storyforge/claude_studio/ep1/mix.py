import os
import numpy as np, soundfile as sf, json
from scipy.signal import resample_poly
import sfx as X
from render import load_plan
SR=X.SR; plan,T=load_plan(); N=int((T+0.5)*SR); out=np.zeros(N); vo=np.zeros(N)
def put(buf,t,x,g=1.0):
    i=int(t*SR); 
    if i>=N: return
    m=min(len(x),N-i); buf[i:i+m]+=x[:m]*g
S={s['sid']:s for s in plan}
def at(sid,dt,x,g=1.0): put(out,S[sid]['t0']+dt,x,g)
def span(sid1,sid2): a=S[sid1]['t0']; b=S[sid2]['t0']+S[sid2]['d']; return a,b-a
# voices
for s in plan:
    if not s['line']: continue
    a,sr=sf.read(f"{os.environ.get('VO_DIR','vo')}/{s['sid']}.wav"); a=resample_poly(a,SR,sr)
    a=a/ (np.sqrt((a**2).mean())+1e-9)*0.08
    if s['sp']=='Tree':
        a=X.tree_fx(a)
    if s['sp']=='Narrator': a=X.reverb(a,1.0,0.12)
    put(vo,s['t0']+s['lead'],a)
# ambience
a,d=span('s01','s02'); put(out,a,X.crickets(d),0.8); put(out,a,X.wind(d),0.5)
a,d=span('s03','s11'); put(out,a,X.birds(d),0.9); put(out,a,X.wind(d,0.08),0.6)
a,d=span('s12','s15'); put(out,a,X.crickets(d),0.5)
a,d=span('s16','s24'); put(out,a,X.crackle(d),0.5)
a,d=span('s25','s31'); put(out,a,X.crickets(d),0.8); put(out,a,X.wind(d,0.06),0.5)
a,d=span('s32','s37'); put(out,a,X.birds(d),0.6); put(out,a,X.wind(d,0.07),0.5)
# spot effects
at('s01',0.4,X.drip(),0.8); at('s01',1.9,X.drip(),0.6); at('s01',0,X.ripple_wash(3.2),1); at('s01',0,X.hum(3.2,48),0.5)
d=S['s03']['d']
for k in range(int(d/0.38)): at('s03',k*0.38,X.step(0.5),0.6); 
for k in range(0,int(d/0.38),2): at('s03',k*0.38+0.02,X.jingle(),0.5)
at('s04',0,X.hum(2.6,55),0.7); at('s04',0.3,X.shimmer(2.2),0.6)
at('s05',0.2,X.jingle(),0.5); at('s05',1.0,X.scrape(1.4),0.9); at('s05',1.6,X.shimmer(1.4),0.5)
at('s06',0,X.hum(S['s06']['d'],55),0.25)
at('s07',0,X.shimmer(2.6),0.8); at('s07',0.3,X.sparkle(1.6),0.6)
at('s08',0,X.flap(S['s08']['d']*0.6,6),0.9); at('s08',S['s08']['d']*0.6,X.thud(),0.5)
d=S['s12']['d']
for k in range(int(d/0.21)): at('s12',k*0.21,X.step(0.7),0.7)
for k in range(0,int(d/0.21),2): at('s12',k*0.21,X.jingle(),0.4)
at('s16',0,X.bubbles(2.6),0.9); at('s16',0,X.crackle(2.6),0.6)
at('s17',0,X.bubbles(S['s17']['d']),0.4); at('s17',1.45,X.whoosh(1.0),0.6); at('s17',1.5,X.shimmer(1.6),0.6)
at('s23',2.2,X.click(),0.9); at('s23',2.42,X.thud(),0.4)
at('s25',0.45,X.click(),0.7); at('s25',0.6,X.creak(1.1),0.9); at('s25',1.2,X.whoosh(1.6),0.45)
at('s26',0,X.shimmer(2.0),0.5); at('s26',1.75,X.scrape(0.4),0.35)
for kk in range(4): at('s26',2.05+kk*0.45,X.thud(),0.45)
at('s26',2.0,X.sparkle(1.2),0.5)
at('s28',0,X.flap(S['s28']['d']*0.6,6),0.9); at('s28',S['s28']['d']*0.6,X.thud(),0.5)
at('s30',0,X.rumble(3.2),0.8); at('s30',0,X.hum(3.2,50),0.6); at('s30',0.5,X.sparkle(2.0),0.6)
at('s32',0,X.chimes(4.0),1.0); at('s32',0,X.rumble(2.5),0.4)
for sid in ('s33','s34','s36'): at(sid,0,X.chimes(S[sid]['d']),0.35)
at('s35',0,X.whoosh(2.0),0.3); at('s35',1.95,X.sparkle(1.2),0.7); at('s35',2.0,X.hum(1.4,60),0.4)
at('s37',0,X.rustle(3.0),1.0); at('s37',0,X.chimes(3.0),0.6)
d38=S['s38']['d']; at('s38',0,X.hum(d38,40),0.8); at('s38',0,X.wind(d38,0.12),0.8); at('s38',1.6,X.rustle(d38-1.6),0.9)
at('s38',d38-1.0,X.rumble(1.4),1.0)
for k_ in range(3): at('s38',2.6+k_*0.85,X.thud(),0.7); at('s38',2.85+k_*0.85,X.thud(),0.45)

import score as M
mus=np.zeros(N)
def cue(a_,b_,layers):
    t0=S[a_]['t0']; d_=S[b_]['t0']+S[b_]['d']-t0
    for fn,g in layers: put(mus,t0,M.fade(fn(d_),1.2,1.5),g)
def hitat(sid,dt,g=0.8): put(mus,S[sid]['t0']+dt,M.hit(),g)
def riserto(sid,dt,d_=2.5,g=0.6): put(mus,S[sid]['t0']+dt-d_,M.riser(d_),g)
cue('s01','s02',[(M.drone,0.9),(M.glass,0.7)])
cue('s04','s07',[(lambda d:M.cluster(d,130.8),0.5),(M.glass,0.7)])
riserto('s17',1.5,1.5,0.5); hitat('s17',1.5,0.5)
cue('s21','s23',[(M.musicbox,0.9),(lambda d:M.drone(d,32.7),0.5)])
cue('s25','s31',[(M.drone,0.8),(M.glass,0.6),(lambda d:M.pulse(d,60),0.5)])
hitat('s32',0.1,0.9); cue('s32','s34',[(lambda d:M.cluster(d,110),0.6),(M.drone,0.7)])
cue('s35','s38',[(M.drone,1.0),(lambda d:M.pulse(d,74),0.7),(lambda d:M.cluster(d,123.5),0.5)])
riserto('s38',S['s38']['lead']+0.1,2.2,0.6); hitat('s38',S['s38']['lead']+1.6,1.0)
# duck sfx under voice
e=np.convolve(np.abs(vo),np.ones(int(0.15*SR))/int(0.15*SR),'same'); duck=1-0.5*np.clip(e/0.05,0,1)
mixd=vo+out*0.55*duck+mus*0.5*(1-0.55*np.clip(e/0.05,0,1))
sf.write(os.environ.get('MIX_OUT','/tmp/ep1_part1_mix.wav'),mixd/ (np.abs(mixd).max()+1e-9)*0.9,SR)
print('ok',round(T,2))
