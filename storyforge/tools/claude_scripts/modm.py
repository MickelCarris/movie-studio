import sys,os,json,re,numpy as np,soundfile as sf,librosa
sys.path.insert(0,'/home/claude/ep1'); sys.path.insert(0,'/home/claude/tamil'); import shots1,shots2,script_ta
def ltr(t): return len(re.sub(r'[\s\W]','',t))
def stats(p,txt):
    a,sr=sf.read(p); a=np.asarray(a,np.float32)
    if a.ndim>1:a=a.mean(1)
    a,_=librosa.effects.trim(a,top_db=35)
    f,_,_=librosa.pyin(a,fmin=60,fmax=600,sr=sr,frame_length=2048); f=f[~np.isnan(f)]
    st=12*np.log2(f/np.median(f))
    return np.percentile(st,90)-np.percentile(st,10), ltr(txt)/(len(a)/sr), np.median(f)
def ep1(sp):
    out=[]
    for mod in (shots1,shots2):
        for sid,k,d,s,line,ex in mod.SHOTS:
            if line and s==sp and os.path.exists(f'/home/claude/tamil/vo_ta/{sid}.wav'): out.append((f'/home/claude/tamil/vo_ta/{sid}.wav',script_ta.TA[sid]))
    return out
TA=json.load(open('ta4.json')); L=json.load(open('/home/claude/ep4/lines_en.json'))
def ep4(sp,d='vo_ta48'): return [(f'{d}/{l["id"]}.wav',TA[l['id']]) for l in L if l['sp']==sp and isinstance(TA.get(l['id']),str)]
def med(items):
    s=np.array([stats(p,t) for p,t in items]); return np.round(np.median(s,0),1)
if __name__=='__main__':
    for sp in sys.argv[1:]:
        print(sp,'ep1',med(ep1(sp)[:8]),'ep4',med(ep4(sp,os.environ.get('D','vo_ta48'))))
