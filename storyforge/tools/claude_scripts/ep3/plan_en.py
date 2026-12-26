import json
L=json.load(open('lines.json')); D=json.load(open('vo3_dur.json'))
SC=[c/30 for c in json.load(open('shotcuts.json'))['cuts']]
FPS=30; END=8696/30; fr=lambda t: round(t*FPS)
segs=[]
for i,l in enumerate(L):
    f=l['f_old'].replace('vo/','vo3/'); ta=D[f]
    t=l['en_s']; e=l['en_e']
    nxt=L[i+1]['en_s'] if i+1<len(L) else END
    s1=min([c for c in SC if c>t+0.6*(e-t)]+[END]); s0=max([c for c in SC if c<=t+min(0.5,0.4*(e-t))]+[0])
    t2=max(t,s0); e2=min(e+0.05,s1-1/FPS,nxt-0.05)
    segs.append(dict(i=i,sp=l['sp'],f=f,ta=ta,t=t2,end=e2,en_s=t,en_e=e,s0=s0))
pieces=[]; cur=0
for s in segs:
    a=max(fr(s['s0']),fr(s['t']-0.04)); b=fr(s['end']); a=max(a,cur)
    if a>cur: pieces.append(dict(type='copy',a=cur,b=a))
    n=max(round((s['ta']+0.15)*FPS), b-a)
    pieces.append(dict(type='str',a=a,b=b,n=n,line=s['i'])); cur=b
pieces.append(dict(type='copy',a=cur,b=8696))
tot=sum(p['b']-p['a'] if p['type']=='copy' else p['n'] for p in pieces)
print(len(pieces),'new length %.1f'%(tot/FPS))
for p in pieces:
    if p['type']=='copy' and (p['a']<787<p['b'] or p['a']<1124<=p['b']-1 or p['a']<8096<p['b']): print('special inside',p)
json.dump(dict(segs=segs,pieces=pieces),open('plan_en.json','w'),indent=0)
