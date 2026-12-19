import numpy as np
from sfx import SR, lp, hp, bp, norm, R
def _t(d): return np.arange(int(d*SR))/SR
def fade(x,a=1.0,b=1.2):
    n=len(x); e=np.ones(n); na=min(n,int(a*SR)); nb=min(n,int(b*SR))
    e[:na]=np.linspace(0,1,na)**2; e[n-nb:]*=np.linspace(1,0,nb)**2; return x*e
def saw(f,t,det=0.0):
    ph=(f*(1+det))*t; return 2*(ph-np.floor(ph+0.5))
def drone(d,f=36.7):
    t=_t(d); x=sum(saw(f*m,t,dt) for m,dt in ((1,0),(1,0.004),(2,-0.003),(1.5,0.002)))*0.25+np.sin(2*np.pi*f/2*t)*0.6
    cut=300+250*(0.5+0.5*np.sin(2*np.pi*0.07*t)); y=lp(x,450)
    return fade(norm(y*(0.85+0.15*np.sin(2*np.pi*0.3*t)),0.5),1.5,1.5)
def cluster(d,root=146.8):
    t=_t(d); x=np.zeros_like(t)
    for r,a in ((1,1),(16/15,0.8),(45/32,0.6),(2,0.4),(32/15,0.5)):
        for dt in (-0.003,0.003): x+=saw(root*r,t,dt)*a
    x=lp(x,1800)*(0.6+0.4*np.sin(2*np.pi*0.2*t+1)); x=hp(x,90)
    return fade(norm(x,0.35),2.0,1.5)
def glass(d):
    t=_t(d); x=np.zeros_like(t)
    for f in (1567.98,1661.2,2349.3,2489.0,3135.9):
        x+=np.sin(2*np.pi*f*t+R.uniform(0,6))*(0.5+0.5*np.sin(2*np.pi*R.uniform(0.15,0.5)*t+R.uniform(0,6)))
    return fade(norm(x,0.18),1.5,1.5)
def pulse(d,bpm=66,f=48):
    t=_t(d); x=np.zeros_like(t); per=60/bpm
    for k in range(int(d/per)+1):
        for o,a in ((0,1),(0.22,0.6)):
            s=int((k*per+o)*SR); n=int(0.35*SR); tt=np.arange(n)/SR
            b=np.sin(2*np.pi*(f+30*np.exp(-tt*30))*tt)*np.exp(-tt*9)*a
            m=min(n,len(x)-s)
            if m>0: x[s:s+m]+=b[:m]
    return norm(x,0.6)
def riser(d):
    t=_t(d); f=200*2**(t/d*3); x=np.sin(2*np.pi*np.cumsum(f)/SR)*0.4+bp(R.standard_normal(len(t)),500,6000)*(t/d)
    return norm(x*(t/d)**2,0.45)
def hit():
    t=_t(3.0); x=np.sin(2*np.pi*(55-25*t/3)*t)*np.exp(-t*1.4)+lp(R.standard_normal(len(t)),200)*np.exp(-t*3)*0.6
    x+=sum(np.sin(2*np.pi*f*t)*np.exp(-t*2.2)*0.15 for f in (233,311,415,523))
    return norm(x,0.9)
def musicbox(d,notes=(659.3,622.3,523.3,493.9,440,415.3),step=0.55):
    x=np.zeros(int(d*SR))
    for k in range(int(d/step)):
        f=notes[k%len(notes)]*(0.997+0.006*R.random()); n=int(1.6*SR); tt=np.arange(n)/SR
        b=(np.sin(2*np.pi*f*tt)+0.3*np.sin(2*np.pi*f*3.01*tt))*np.exp(-tt*3)
        s=int(k*step*SR); m=min(n,len(x)-s)
        if m>0: x[s:s+m]+=b[:m]
    return fade(norm(x,0.22),0.3,1.0)
