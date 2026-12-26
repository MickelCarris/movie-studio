import sys, numpy as np, soundfile as sf, json
sys.path.insert(0,'/home/claude/ep1'); sys.path.insert(0,'/home/claude/tamil')
import shots1, shots2, script_ta, gem_tts as G
G.V['Bala']=('Achird','a friendly young Tamil boy with a high childlike voice, excited and a bit scared')
MODEL=sys.argv[1] if len(sys.argv)>1 else 'gemini-3.1-flash-tts-preview'
only=sys.argv[2].split(',') if len(sys.argv)>2 else None
from collections import defaultdict
by=defaultdict(list)
for mod in (shots1,shots2):
    for sid,k,d,sp,line,ex in mod.SHOTS:
        if line: by[sp].append(sid)
import os; os.makedirs('vo_ta',exist_ok=True)
def split(a,sr,n):
    hop=int(0.02*sr); e=np.array([np.sqrt((a[i:i+hop]**2).mean()) for i in range(0,len(a)-hop,hop)])
    th=max(e.max()*0.03,1e-4); sil=e<th; runs=[]; i=0
    while i<len(sil):
        if sil[i]:
            j=i
            while j<len(sil) and sil[j]: j+=1
            if i>0 and j<len(sil): runs.append((j-i,i,j))
            i=j
        else: i+=1
    runs=sorted(runs,reverse=True)[:n-1]; cuts=sorted(((i+j)//2)*hop for _,i,j in runs)
    edges=[0]+cuts+[len(a)]; return [a[edges[k]:edges[k+1]] for k in range(n)], sorted(r[0]*0.02 for r in runs)
for sp,sids in by.items():
    if only and sp not in only: continue
    lines=[script_ta.TA[s] for s in sids]
    text='\n\n'.join(lines)
    voice,style=G.V[sp]
    if len(lines)>1:
        G.V['_b']=(voice,style+f'. There are {len(lines)} separate lines; leave a long silent pause of two seconds between each line')
    else: G.V['_b']=(voice,style)
    a,sr=G.tts_old('_b',text,model=MODEL)
    sf.write(f'vo_ta/_{sp}.wav',a,sr)
    segs,gaps=split(a,sr,len(lines))
    exp=np.array([len(l) for l in lines],float); got=np.array([len(s)/sr for s in segs])
    ratio=got/ (exp/exp.sum()*got.sum())
    print(sp,'gaps',[round(g,2) for g in gaps],'ratio',np.round(ratio,2),flush=True)
    for sid,s in zip(sids,segs):
        nz=np.where(np.abs(s)>np.abs(s).max()*0.02)[0]; s=s[max(0,nz[0]-int(0.05*sr)):nz[-1]+int(0.1*sr)] if len(nz) else s
        sf.write(f'vo_ta/{sid}.wav',s,sr)
