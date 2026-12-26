# Bring Ep4 Tamil delivery to Episode 1 modulation: speech speed, pitch movement, pauses.
import sys,json,subprocess,tempfile,os,re,numpy as np,soundfile as sf,librosa,pyworld as pw
P={ # speech stretch, pitch-range scale, target pause fraction
 'Malli':(1.2,1.5,0.22),"Malli's Voice":(1.2,1.5,0.22),
 'Bala':(1.32,1.0,0.20),'Kaakai':(1.26,0.5,0.19),'Murugan':(1.0,1.45,None)}
L=json.load(open('/home/claude/ep4/lines_en.json'))
only=sys.argv[1:] or None
for l in L:
    sp=l['sp']
    if sp not in P or (only and l['id'] not in only): continue
    st,rk,pf=P[sp]
    a,sr=sf.read(f'vo_ta48_v1/{l["id"]}.wav'); a=np.asarray(a,np.float64); a=a.mean(1) if a.ndim>1 else a
    f0,t=pw.harvest(a,sr,f0_floor=50,f0_ceil=700,frame_period=5.0); spc=pw.cheaptrick(a,f0,t,sr); ap=pw.d4c(a,f0,t,sr)
    v=f0>0
    if v.sum()>10 and rk!=1.0:
        lf=np.log(f0[v]); m=np.median(lf); f0[v]=np.exp(m+rk*(lf-m))
    y=pw.synthesize(f0,spc,ap,sr,5.0) if rk!=1.0 else a.copy()
    y=y[:len(a)]
    if st!=1.0:
        d=tempfile.mkdtemp(); sf.write(d+'/i.wav',y.astype(np.float32),sr)
        subprocess.run(['ffmpeg','-v','error','-y','-i',d+'/i.wav','-af',f'rubberband=tempo={1/st:.4f}:formant=preserved:pitchq=quality:transients=smooth:window=standard',d+'/o.wav'],check=True)
        y,_=sf.read(d+'/o.wav'); y=np.asarray(y,np.float64)
    y=y/max(1e-9,np.abs(y).max())*np.abs(a).max()
    if pf:
        iv=librosa.effects.split(y.astype(np.float32),top_db=32,frame_length=1024,hop_length=256)
        gaps=[(iv[k][1],iv[k+1][0]) for k in range(len(iv)-1) if (iv[k+1][0]-iv[k][1])>0.06*sr]
        speech=sum(e-s for s,e in iv); cur=(iv[-1][1]-iv[0][0])-speech
        need=pf*speech/(1-pf)-cur
        if gaps and need>0:
            add=min(need/len(gaps),0.45*sr); out=[];p=0
            for s,e in gaps:
                mid=(s+e)//2; out+= [y[p:mid],np.zeros(int(add))]; p=mid
            out.append(y[p:]); y=np.concatenate(out)
    sf.write(f'vo_ta48/{l["id"]}.wav',y.astype(np.float32),sr)
    print(l['id'],sp,round(len(a)/sr,2),'->',round(len(y)/sr,2),flush=True)
