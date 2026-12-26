import sys, numpy as np, soundfile as sf, math
sys.path.insert(0,'/home/claude/ep1'); sys.path.insert(0,'/home/claude/tamil')
import shots1, shots2, script_ta
from collections import defaultdict
by=defaultdict(list)
for mod in (shots1,shots2):
    for sid,k,d,sp,line,ex in mod.SHOTS:
        if line: by[sp].append(sid)
def cands(a,sr):
    hop=int(0.02*sr); e=np.array([np.sqrt((a[i:i+hop]**2).mean()) for i in range(0,len(a)-hop,hop)])
    th=max(e.max()*0.03,1e-4); sil=e<th; out=[]; i=0
    while i<len(sil):
        if sil[i]:
            j=i
            while j<len(sil) and sil[j]: j+=1
            if i>0 and j<len(sil) and (j-i)*0.02>=0.25: out.append(((i+j)//2*hop,(j-i)*0.02))
            i=j
        else: i+=1
    return out
def best_split(a,sr,lines):
    C=cands(a,sr); n=len(lines); 
    if n==1: return [a]
    w=np.array([len(l) for l in lines],float); T=len(a)/sr
    # speech time excluding pauses ~ proportional; expected end time of each line
    exp_end=np.cumsum(w)/w.sum()*T
    pos=[c[0]/sr for c in C]; gap=[c[1] for c in C]; m=len(C)
    INF=1e18; dp=np.full((n,m),INF); bk=np.zeros((n,m),int)
    for j in range(m): dp[0][j]=(pos[j]-exp_end[0])**2 - 0.6*gap[j]
    for k in range(1,n-1):
        for j in range(m):
            for i in range(j):
                v=dp[k-1][i]+(pos[j]-exp_end[k])**2-0.6*gap[j]
                if v<dp[k][j]: dp[k][j]=v; bk[k][j]=i
    j=int(np.argmin(dp[n-2])); cuts=[j]
    for k in range(n-2,0,-1): j=bk[k][j]; cuts.append(j)
    cuts=sorted(pos[c] for c in cuts); edges=[0]+[int(c*sr) for c in cuts]+[len(a)]
    return [a[edges[i]:edges[i+1]] for i in range(n)]
for sp,sids in by.items():
    a,sr=sf.read(f'vo_ta/_{sp}.wav'); lines=[script_ta.TA[s] for s in sids]
    segs=best_split(a,sr,lines)
    got=np.array([len(s)/sr for s in segs]); exp=np.array([len(l) for l in lines],float); r=got/(exp/exp.sum()*got.sum())
    print(sp,np.round(r,2))
    for sid,s in zip(sids,segs):
        nz=np.where(np.abs(s)>np.abs(s).max()*0.02)[0]; s=s[max(0,nz[0]-int(0.05*sr)):nz[-1]+int(0.1*sr)]
        sf.write(f'vo_ta/{sid}.wav',s,sr)
