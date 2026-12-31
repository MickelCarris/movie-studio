"""Hears a voice file and says how the mouth stands in every picture: (open, wide) per frame.
Only the sound is needed, so it works with any voice and any language."""
import subprocess, numpy as np
from scipy import ndimage as nd, signal
def hear(path, fps=24, rate=16000):
    raw = subprocess.run(['ffmpeg','-v','error','-i',path,'-ac','1','-ar',str(rate),'-f','f32le','-'],capture_output=True,check=True).stdout
    x = np.frombuffer(raw,np.float32); hop = rate//200
    f,t,S = signal.stft(x,rate,nperseg=512,noverlap=512-hop,boundary='zeros'); S = abs(S)**2
    band = lambda a,b: S[(f>=a)&(f<b)].sum(0)+1e-12
    voice = band(350,3500); low = band(90,350); hiss = band(4000,7500)
    ref = np.percentile(voice,93); dB = 10*np.log10(voice/ref)
    op = np.clip((dB+27)/25,0,1)**1.35                          # loud vowel: open; m, p, b: shut
    first = band(600,1100)/(band(250,600)+band(600,1100))        # aa has its strength higher up than ee, oo
    op *= .50+.62*np.clip((first-.12)/.5,0,1)
    op = np.where(hiss>voice*1.4,np.minimum(op,.16),op)          # s, ch: teeth nearly together
    front = band(1900,3200)/(band(700,1500)+band(1900,3200))
    wd = np.clip((front-.22)*3.2,-1,1)                           # ee, ey wide; oo, oh round
    on = np.clip((dB+30)/10,0,1); wd = nd.gaussian_filter1d(wd*on,14)/(.35+.65*nd.gaussian_filter1d(on,14))
    # talk is small: most sounds need a half open mouth, only a stressed aa opens it wide
    op = .78*op/(.32+op)*1.32*(.62+.38*nd.gaussian_filter1d(np.clip((dB+14)/12,0,1),16))
    # lips have weight: they start before the sound, gather speed, and sink back more slowly than they open
    def weight(u, rise, fall):
        y = v = 0.; o = np.empty_like(u)
        for i,g in enumerate(u):
            w = 1/(rise if g>y else fall); v += (w*w*(g-y)-2*w*v)*.005; y += v*.005; o[i] = y
        return o
    # m, p, b really shut the mouth, but softly on both sides
    dip = (dB<-19)&(nd.maximum_filter1d(dB,41)>-9); shut = nd.gaussian_filter1d(nd.maximum_filter1d(dip.astype(float),5),5)
    op = weight(op,.020,.030); op = op*(1-.88*np.clip(np.interp(np.arange(len(op))-6,np.arange(len(op)),shut)*1.25,0,1)); op = nd.gaussian_filter1d(op,4)
    n = int(np.ceil(len(x)/rate*fps)); T = (np.arange(n)+.5)/fps+.075     # makes up for that weight and leads a little
    k = np.clip((T*200).astype(int),0,len(op)-1); o = op[k]
    loud = nd.gaussian_filter1d(np.clip((dB+22)/20,0,1),30)[k]
    return np.clip(o,0,1), wd[k], loud
if __name__=='__main__':
    import sys
    for a,b,c in zip(*hear(sys.argv[1])): print(f'{a:.2f} {b:+.2f} '+'#'*int(a*40))
