import numpy as np
from scipy.signal import butter, sosfilt
SR=48000; R=np.random.default_rng(1)
def t_(d): return np.arange(int(d*SR))/SR
def bp(x,lo,hi,o=2): return sosfilt(butter(o,[lo,hi],'band',fs=SR,output='sos'),x)
def lp(x,f,o=2): return sosfilt(butter(o,f,'low',fs=SR,output='sos'),x)
def hp(x,f,o=2): return sosfilt(butter(o,f,'high',fs=SR,output='sos'),x)
def env(n,a,d):
    e=np.ones(n); na=max(1,int(a*SR)); e[:na]=np.linspace(0,1,na); e*=np.exp(-np.arange(n)/SR/max(d,1e-3)); return e
def norm(x,p=0.9): m=np.abs(x).max()+1e-9; return x/m*p
def bell(f,d=1.5,parts=((1,1),(2.76,0.5),(5.4,0.25),(8.9,0.12))):
    t=t_(d); return norm(sum(a*np.sin(2*np.pi*f*m*t)*np.exp(-t*(2.5+m)) for m,a in parts))
def jingle(d=0.35):
    x=np.zeros(int(d*SR))
    for k in range(4):
        b=bell(R.uniform(3500,5200),0.25); o=int(R.uniform(0,0.08)*SR); x[o:o+len(b)]+=b[:len(x)-o]*R.uniform(0.4,1)
    return norm(x,0.5)
def step(soft=1.0):
    n=int(0.12*SR); x=lp(R.standard_normal(n),900)*env(n,0.002,0.03)
    return norm(x,0.6*soft)
def scrape(d=1.2):
    n=int(d*SR); x=R.standard_normal(n); f=np.linspace(600,1400,n)
    y=bp(x,500,2500)*(0.6+0.4*np.sin(2*np.pi*np.cumsum(f)/SR*0.01)); e=np.minimum(1,np.minimum(np.arange(n)/(0.1*SR),(n-np.arange(n))/(0.15*SR)))
    return norm(y*e*(0.7+0.3*R.random(n)),0.55)
def flap(d=0.9,beats=4):
    n=int(d*SR); x=np.zeros(n)
    for k in range(beats):
        m=int(0.12*SR); o=int(k*d/beats*SR); b=lp(R.standard_normal(m),700)*np.sin(np.linspace(0,np.pi,m))**2
        x[o:o+m]+=b[:n-o]
    return norm(x,0.7)
def hum(d=3,f=55):
    t=t_(d); x=np.sin(2*np.pi*f*t)+0.5*np.sin(2*np.pi*f*2.01*t)+0.25*np.sin(2*np.pi*f*3*t)
    x*= (0.7+0.3*np.sin(2*np.pi*0.8*t)); e=np.minimum(1,np.minimum(t/0.6,(d-t)/0.6))
    return norm(x*e,0.5)
def shimmer(d=2.5):
    t=t_(d); x=sum(np.sin(2*np.pi*f*t+R.uniform(0,6))*(0.5+0.5*np.sin(2*np.pi*R.uniform(2,6)*t)) for f in (2093,2637,3136,3951))
    e=np.minimum(1,np.minimum(t/0.4,(d-t)/0.5)); return norm(x*e,0.3)
def drip():
    t=t_(0.25); f=900+1400*np.exp(-t*25); x=np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t*18); return norm(x,0.5)
def ripple_wash(d=3): n=int(d*SR); x=bp(R.standard_normal(n),200,1200)*(0.5+0.5*np.sin(np.linspace(0,8,n))); e=np.minimum(1,np.minimum(np.arange(n)/SR/0.5,(n-np.arange(n))/SR/0.5)); return norm(x*e,0.15)
def crickets(d):
    t=t_(d); x=np.zeros_like(t)
    for f,rate,ph in ((4300,7.3,0),(4700,6.1,1),(3900,8.2,2)):
        g=(np.sin(2*np.pi*rate*t+ph)>0.6)*(np.sin(2*np.pi*0.4*t+ph)>-0.3)
        x+=np.sin(2*np.pi*f*t)*lp(g.astype(float),60)
    return norm(x,0.12)
def birds(d):
    x=np.zeros(int(d*SR))
    for k in range(int(d*1.2)):
        m=int(R.uniform(0.08,0.2)*SR); tt=np.arange(m)/SR; f0=R.uniform(2500,4200)
        f=f0+R.uniform(-900,900)*np.sin(2*np.pi*R.uniform(8,20)*tt)
        b=np.sin(2*np.pi*np.cumsum(f)/SR)*np.sin(np.pi*tt/tt[-1]); o=int(R.uniform(0,d-0.3)*SR); x[o:o+m]+=b*R.uniform(0.3,1)
    return norm(x,0.12)
def wind(d,amt=0.12):
    n=int(d*SR); x=lp(R.standard_normal(n),500)*(0.6+0.4*np.sin(np.linspace(0,d*0.7,n)))
    return norm(x,amt)
def crackle(d):
    n=int(d*SR); x=lp(R.standard_normal(n),300)*0.3
    for k in range(int(d*12)):
        o=int(R.uniform(0,d-0.02)*SR); m=int(0.004*SR); x[o:o+m]+=hp(R.standard_normal(m),2000)*R.uniform(0.5,2)
    return norm(x,0.22)
def bubbles(d):
    x=np.zeros(int(d*SR))
    for k in range(int(d*9)):
        m=int(0.05*SR); tt=np.arange(m)/SR; f=R.uniform(300,700)*(1+tt*20)
        b=np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-tt*60); o=int(R.uniform(0,d-0.06)*SR); x[o:o+m]+=b
    return norm(x,0.35)
def click(): t=t_(0.08); return norm(hp(R.standard_normal(len(t)),1500)*np.exp(-t*90)+0.6*np.sin(2*np.pi*180*t)*np.exp(-t*60),0.6)
def thud(): t=t_(0.25); return norm(np.sin(2*np.pi*(90-40*t)*t)*np.exp(-t*20)+0.3*lp(R.standard_normal(len(t)),400)*np.exp(-t*30),0.6)
def creak(d=0.9):
    t=t_(d); f=160+60*np.sin(2*np.pi*1.3*t); car=np.sin(2*np.pi*np.cumsum(f)/SR)
    grain=(np.sin(2*np.pi*np.cumsum(f*0.25)/SR)>0.7).astype(float)
    x=bp(car*lp(grain,800),150,3000)*np.minimum(1,np.minimum(t/0.05,(d-t)/0.1)); return norm(x,0.45)
def chimes(d):
    x=np.zeros(int(d*SR)); notes=[1046,1175,1318,1568,1760,2093]
    for k in range(int(d*3)):
        b=bell(R.choice(notes),1.6); o=int(R.uniform(0,max(0.01,d-0.3))*SR); m=min(len(b),len(x)-o); x[o:o+m]+=b[:m]*R.uniform(0.3,0.8)
    return norm(x,0.3)
def rustle(d): n=int(d*SR); x=bp(R.standard_normal(n),1500,6000)*(0.4+0.6*np.abs(np.sin(np.linspace(0,d*3,n)))); return norm(x,0.12)
def whoosh(d=1.0): n=int(d*SR); t=np.arange(n)/SR; x=bp(R.standard_normal(n),300,3000)*np.sin(np.pi*t/d)**2; return norm(x,0.35)
def sparkle(d=1.2):
    x=np.zeros(int(d*SR))
    for k in range(10):
        b=bell(R.uniform(2500,5000),0.4); o=int(k/10*d*SR*0.8); m=min(len(b),len(x)-o); x[o:o+m]+=b[:m]*0.5
    return norm(x,0.3)
def rumble(d=2.0): n=int(d*SR); t=np.arange(n)/SR; x=lp(R.standard_normal(n),120,4)*np.minimum(1,np.minimum(t/0.3,(d-t)/0.5)); return norm(x,0.5)
def reverb(x,decay=1.8,mix=0.45):
    n=int(decay*SR); ir=R.standard_normal(n)*np.exp(-np.arange(n)/SR*4/decay); ir=lp(ir,4000)
    from scipy.signal import fftconvolve; y=fftconvolve(x,ir)[:len(x)+n]; y=norm(y,np.abs(x).max()); out=np.zeros(len(y)); out[:len(x)]+=x*(1-mix); return out+y*mix

def tree_fx(a):
    """Clear but eerie Tree voice: deeper, slower, light echo, a quiet whisper and sub-octave layer."""
    from scipy.signal import resample_poly
    deep=resample_poly(a,13,12)
    env=np.convolve(np.abs(deep),np.ones(800)/800,'same')
    whisper=bp(R.standard_normal(len(deep)),2000,6000)*env*2.0
    sub=resample_poly(deep,2,1)[:len(deep)]; sub=np.pad(sub,(0,len(deep)-len(sub)))
    core=deep+0.1*whisper+0.1*lp(sub,1500)
    y=reverb(core,2.0,0.2)
    act=y[np.abs(y)>np.abs(y).max()*0.05]
    return y/(np.sqrt((act**2).mean())+1e-9)*0.09
