import json
P=json.load(open('plan.json')); X=P['segs']; FPS=30
S=json.load(open('split.json')); L=json.load(open('lines.json'))
cnt={}; text=[]
for l in L:
    sp=l['sp']; cnt[sp]=cnt.get(sp,0)+1; text.append(S[sp]['paras'][cnt[sp]-1])
text[6]='ஹம்? '+text[6]; text[8]='ஹம்? '+text[8]
mi=[l['i'] for l in L if l['sp']=='murugan']; print('murugan idx',mi)
text[mi[3]]='அப்பா! '+text[mi[3]]
t=0; subs=[]
for p in P['pieces']:
    n=p['b']-p['a'] if p['type']=='copy' else p['n']
    if p['type']=='str':
        s=X[p['line']]; st=t/FPS+max(0,s['t']-p['a']/FPS)
        subs.append([st-0.05, min(st+s['ta']+0.3, (t+n)/FPS-0.03), text[p['line']], p['line']])
    t+=n
for k in range(len(subs)-1):
    subs[k][1]=min(subs[k][1], subs[k+1][0]-0.03)
json.dump(subs,open('subs.json','w'),ensure_ascii=False,indent=0)
print(len(subs), subs[6][2], subs[mi[3]][2])
