import sys, json, base64, urllib.request, re, numpy as np, soundfile as sf, time, difflib
sys.path.insert(0,'/home/claude/ep1'); sys.path.insert(0,'/home/claude/tamil')
import shots1, shots2, script_ta, gem_tts as G
from collections import defaultdict
by=defaultdict(list)
for mod in (shots1,shots2):
    for sid,k,d,sp,line,ex in mod.SHOTS:
        if line: by[sp].append(sid)
def ask(wav,lines,model='gemini-flash-latest'):
    b=base64.b64encode(open(wav,'rb').read()).decode()
    q='This audio contains these Tamil lines spoken in order, with pauses between them:\n'+'\n'.join(f'{i+1}. {l}' for i,l in enumerate(lines))+\
      '\nReturn ONLY JSON: a list of objects {"i":line_number,"start":seconds,"end":seconds} giving where each line starts and ends in the audio, with millisecond precision. Lines do not overlap.'
    body={'contents':[{'parts':[{'inline_data':{'mime_type':'audio/wav','data':b}},{'text':q}]}],'generationConfig':{'responseMimeType':'application/json'}}
    url=f'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent'
    req=urllib.request.Request(url,data=json.dumps(body).encode(),headers={'x-goog-api-key':G.KEY,'Content-Type':'application/json'})
    d=json.load(urllib.request.urlopen(req,timeout=180)); t=d['candidates'][0]['content']['parts'][0]['text']
    return json.loads(t)
def snap(a,sr,t,win=0.35):
    hop=int(0.01*sr); i0=max(0,int((t-win)*sr)); i1=min(len(a),int((t+win)*sr))
    e=[np.sqrt((a[i:i+hop]**2).mean()) for i in range(i0,i1-hop,hop)]
    return (i0+int(np.argmin(e))*hop+hop//2)/sr if e else t
for sp in (sys.argv[1].split(',') if len(sys.argv)>1 else by):
    sids=by[sp]; lines=[script_ta.TA[s] for s in sids]; wav=f'vo_ta/_{sp}.wav'; a,sr=sf.read(wav)
    if len(sids)==1: continue
    res=sorted(ask(wav,lines),key=lambda r:r['i'])
    starts=[r['start'] for r in res]; ends=[r['end'] for r in res]
    cuts=[snap(a,sr,(ends[k]+starts[k+1])/2) for k in range(len(sids)-1)]
    edges=[0]+[int(c*sr) for c in cuts]+[len(a)]
    for k,sid in enumerate(sids):
        s=a[edges[k]:edges[k+1]]; nz=np.where(np.abs(s)>np.abs(s).max()*0.02)[0]
        s=s[max(0,nz[0]-int(0.05*sr)):nz[-1]+int(0.1*sr)]; sf.write(f'vo_ta/{sid}.wav',s,sr)
    print(sp,'ok',[round(c,2) for c in cuts],flush=True)
