import json, numpy as np
K=json.load(open('kt.json')); L=json.load(open('lines.json')); D=json.load(open('vo_dur.json'))
FPS=30; END=round(289.866667*FPS)/FPS
fr=lambda t: round(t*FPS)
SB=json.load(open('subband.json'))['ch']; SC=json.load(open('shotcuts.json'))['cuts']
chg=sorted(set([c/FPS for c in SB]+[c/FPS for c in SC]))
segs=[]
for idx,(k,l) in enumerate(zip(K,L)):
    t=k['t']; ta=l['ta_old']; kk=k['k']; ta2=l['ta']
    nxt=K[idx+1]['t'] if idx+1<len(K) else END
    end=t+ta/kk
    sub_end=min([c for c in chg if c>t+0.6*(end-t)]+[END])
    s0=max([c for c in chg if c<=t+min(0.6,0.4*(end-t))]+[0])
    if t<s0: t=s0
    if end>sub_end-1/FPS: end=sub_end-1/FPS
    kk=ta/(end-t)
    if end>nxt-0.03:
        end=nxt-0.03; kk=ta/(end-t)
    segs.append(dict(i=idx,f=l['f'],f_old=l['f_old'],sp=l['sp'],t=t,end=end,k=ta2/(end-t),k_old=kk,ta=ta2,ta_old=ta,s0=s0,t0=k['t'],end0=k['end']))
# pieces in frames
pieces=[]; cur=0
for s in segs:
    a=max(fr(s['s0']),fr(s['t']-0.04)); b=fr(s['end']+0.02)
    if a<cur: a=cur
    if a>cur: pieces.append(dict(type='copy',a=cur,b=a))
    outn=max(round(s['ta']*FPS+0.15*FPS), b-a)   # natural line + small breath, never faster than original
    pieces.append(dict(type='str',a=a,b=b,n=outn,line=s['i']))
    cur=b
pieces.append(dict(type='copy',a=cur,b=fr(END)))
# card replace 1002..1124 must lie inside a copy piece
for p in pieces:
    if p['type']=='copy' and p['a']<=1002 and p['b']>=1124: print('card inside copy',p)
tot=sum(p['b']-p['a'] if p['type']=='copy' else p['n'] for p in pieces)
print(len(pieces),'pieces; new length %.1f s (was %.1f)'%(tot/FPS,END))
json.dump(dict(segs=segs,pieces=pieces),open('plan.json','w'),indent=0)
for s in segs: 
    pass
