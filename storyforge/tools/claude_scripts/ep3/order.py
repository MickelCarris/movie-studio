import json
d=[x for x in json.load(open('en_tx.json')) if x['speaker']!='SFX']
dur=json.load(open('vo_dur.json'))
key={'Bala':'bala','Kaakai':'kaakai','Malli':'malli','Grandma':'grandma','Murugan':'murugan','Tree':'tree','Kandasamy':'kandasamy','Wife':'wife','Girl':'girl'}
cnt={}; L=[]
for i,x in enumerate(d):
    sp=key[x['speaker']]
    if x['text'].startswith('Malli? Who'): sp='young_grandma'
    cnt[sp]=cnt.get(sp,0)+1
    f=f'vo/{sp}_{cnt[sp]:02d}.wav'
    nxt=d[i+1]['start'] if i+1<len(d) else 271
    L.append(dict(i=i,sp=sp,f=f,en_s=x['start'],en_e=x['end'],en_d=round(x['end']-x['start'],2),slot=round(nxt-x['start'],2),ta=dur[f],text=x['text']))
for l in L: print(f"{l['i']:2d} {l['en_s']:6.1f} {l['sp']:13s} en {l['en_d']:4.1f} slot {l['slot']:5.1f} ta {l['ta']:4.1f} {'OVER '+str(round(l['ta']-l['slot'],1)) if l['ta']>l['slot']-0.3 else ''}")
json.dump(L,open('lines.json','w'),indent=0,ensure_ascii=False)
print(sum(l['ta'] for l in L), sum(l['en_d'] for l in L))
