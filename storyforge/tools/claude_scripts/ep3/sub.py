import json,numpy as np,soundfile as sf,subprocess,sys,librosa
from scipy.signal import fftconvolve
L=json.load(open('lines.json')); K=json.load(open('tamil_video_k.json'))
mix,sr=sf.read('ta24.wav')
i=int(sys.argv[1]); l=L[i]; k0=K[i]['k']; t0=K[i]['t']
best=None
for k in np.arange(k0-0.12,k0+0.121,0.01):
    subprocess.run(['ffmpeg','-v','error','-y','-i',l['f'],'-ar','24000','-ac','1','-af',f'atempo={k:.3f}','/tmp/r.wav'])
    r,_=sf.read('/tmp/r.wav')
    a=int((t0-0.6)*sr); w=mix[a:a+len(r)+int(1.2*sr)]
    c=fftconvolve(w,r[::-1],'valid'); j=int(np.argmax(np.abs(c)))
    seg=w[j:j+len(r)]; g=np.dot(seg,r)/np.dot(r,r); res=seg-g*r
    red=10*np.log10(np.sum(seg**2)/np.sum(res**2))
    if best is None or red>best[0]: best=(red,k,(a+j)/sr,g)
print(i,l['sp'],'best reduction %.1f dB k=%.2f t=%.2f g=%.2f'%best)
