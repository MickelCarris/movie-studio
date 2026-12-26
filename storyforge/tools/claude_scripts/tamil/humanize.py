import numpy as np, pyworld as pw, soundfile as sf, sys
sys.path.insert(0,'/home/claude/ep1'); import sfx as X
from scipy.signal import butter, sosfilt
from ttsta import speak
R=np.random.default_rng(7)
def humanize(text,spk,pitch_mul=1.0,formant=1.0,range_mul=1.6,tremor=0.0,breath=0.0,speed=1.0,question=False):
    x,sr=speak(text,spk); x=x.astype(np.float64)
    f0,t=pw.harvest(x,sr,frame_period=5.0); sp=pw.cheaptrick(x,f0,t,sr); ap=pw.d4c(x,f0,t,sr)
    v=f0>0; m=np.exp(np.mean(np.log(f0[v])))
    lf=np.log(np.where(v,f0,m)); dev=lf-np.log(m)
    n=len(f0); drift=np.convolve(R.standard_normal(n),np.ones(80)/80,'same')*0.35
    contour=np.zeros(n)
    # gentle phrase arc: up a little at the start, fall at the end (or rise for a question)
    tt=np.linspace(0,1,n); contour+=0.06*np.sin(np.pi*np.clip(tt*1.3,0,1)) - (0.10*tt**3 if not question else -0.18*np.clip((tt-0.75)/0.25,0,1)**2)
    newlf=np.log(m*pitch_mul)+dev*range_mul+drift*0.08+contour+tremor*np.sin(2*np.pi*5.5*t)
    f0n=np.where(v,np.exp(newlf),0)
    if formant!=1.0:
        fbins=sp.shape[1]; src=np.clip(np.arange(fbins)/formant,0,fbins-1)
        sp=np.array([np.interp(src,np.arange(fbins),row) for row in sp])
    if breath>0: ap=np.clip(ap+breath,0,1)
    if speed!=1.0:
        idx=np.clip(np.round(np.arange(0,n,speed)).astype(int),0,n-1); f0n,sp,ap=f0n[idx],sp[idx],ap[idx]
    y=pw.synthesize(f0n,sp,ap,sr,5.0)
    # presence EQ + gentle compression + small room
    sos=butter(2,[2500,5000],'band',fs=sr,output='sos'); y=y+0.25*sosfilt(sos,y)
    y=np.tanh(y/np.abs(y).max()*1.6)/np.tanh(1.6)
    from scipy.signal import resample_poly
    y48=resample_poly(y,48000,sr); y48=X.reverb(y48,0.6,0.08)
    return (y48/np.abs(y48).max()*0.9).astype(np.float32)
if __name__=='__main__':
    L=[('Malli','female','ஒரு விதை... ஆனா சூடா இருக்கு! உள்ள இதயம் துடிக்கிற மாதிரி.',dict(pitch_mul=1.28,formant=1.12,range_mul=1.9,speed=0.95)),
       ('Grandma','female','இது உனக்கு எங்க கிடைச்சுது?',dict(pitch_mul=0.9,formant=0.97,range_mul=1.4,tremor=0.025,breath=0.08,speed=1.12,question=True))]
    out=[]
    from scipy.signal import resample_poly
    for name,spk,tx,kw in L:
        raw,sr=speak(tx,spk); raw=resample_poly(raw,48000,sr); raw=raw/np.abs(raw).max()*0.9
        out+=[raw,np.zeros(int(0.8*48000)),humanize(tx,spk,**kw),np.zeros(int(1.4*48000))]
    sf.write('/tmp/human_test.wav',np.concatenate(out),48000); print('ok')
