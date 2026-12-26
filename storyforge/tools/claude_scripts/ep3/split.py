import numpy as np, soundfile as sf, json, re, sys
sheet=open('/mnt/user-data/uploads/8e267d1a-episode3_tamil_voice_sheet.txt',encoding='utf-8').read()
parts=re.split(r'=+ \d+\. (\w+)\.wav\s+\(voice: (\w+)\) =+\n', sheet)
res={}
for name,voice,text in zip(parts[1::3],parts[2::3],parts[3::3]):
    paras=[p.strip() for p in text.strip().split('\n\n')][1:]  # drop instruction
    y,sr=sf.read(f'vo_raw/{name}.wav'); 
    if y.ndim>1: y=y.mean(1)
    hop=int(sr*0.01); fr=np.array([np.sqrt(np.mean(y[i:i+hop]**2)) for i in range(0,len(y)-hop,hop)])
    db=20*np.log10(fr+1e-9); thr=db.max()-45
    voiced=db>thr
    # silences >= min_gap
    segs=[];inside=False
    for i,v in enumerate(voiced):
        if v and not inside: st=i;inside=True;last=i
        elif v: last=i
        if inside and not v and i-last>70: segs.append((st,last));inside=False
    if inside: segs.append((st,last))
    gaps=[(segs[k+1][0]-segs[k][1])/100 for k in range(len(segs)-1)]
    print(name,len(paras),'paras',len(segs),'segs', [round((b-a)/100,2) for a,b in segs], 'gaps',[round(g,1) for g in gaps])
    res[name]={'voice':voice,'paras':paras,'segs':[(a/100,b/100) for a,b in segs],'sr':sr}
json.dump(res,open('split.json','w'),ensure_ascii=False,indent=1)
