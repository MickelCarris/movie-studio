import base64, json, os, sys, urllib.request, subprocess, time
KEY=os.environ['GK']; S=json.load(open('split.json'))
models=sys.argv[1].split(',')
names=sys.argv[2:] or list(S)
out=json.load(open('align2.json')) if os.path.exists('align2.json') else {}
for n in names:
    if n in out: continue
    subprocess.run(['ffmpeg','-v','error','-y','-i',f'v2/_{n}.wav','-ac','1','-ar','16000','-b:a','64k',f'/tmp/{n}.mp3'])
    a=base64.b64encode(open(f'/tmp/{n}.mp3','rb').read()).decode()
    paras=S[n]['paras']
    prompt=('This audio is one voice actor reading these Tamil lines in order, with pauses between lines:\n'+
      '\n'.join(f'{i+1}. {p}' for i,p in enumerate(paras))+
      '\n\nFor EVERY line give the exact time (seconds, two decimals, from the start of the audio) where the actor starts and finishes saying it. '
      'Then transcribe exactly what was actually spoken for that line in Tamil script, and say if it differs from the given text (missing/extra/wrong words, mispronounced English words, or anything spoken that is not a line, like reading instructions aloud). '
      'Also rate how natural and expressive the delivery is from 1 to 5. '
      'Return JSON only: {"lines":[{"n":1,"start":s,"end":s,"heard":"...","ok":true,"problem":"","natural":4}],"extra_speech":"anything spoken that is not one of the lines, with times"}')
    body={'contents':[{'role':'user','parts':[{'inlineData':{'mimeType':'audio/mp3','data':a}},{'text':prompt}]}],
          'generationConfig':{'responseMimeType':'application/json','temperature':0}}
    for m in models:
        req=urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent',data=json.dumps(body).encode(),headers={'Content-Type':'application/json','x-goog-api-key':KEY})
        try:
            with urllib.request.urlopen(req,timeout=300) as r: d=json.load(r)
            t=''.join(p.get('text','') for p in d['candidates'][0]['content']['parts'])
            r=json.loads(t); r=r if isinstance(r,dict) else {'lines':r}; out[n]=r; out[n]['model']=m; break
        except Exception as e:
            print(n,m,'ERR',str(e)[:120]); time.sleep(20)
    json.dump(out,open('align2.json','w'),ensure_ascii=False,indent=1)
    if n in out:
        print('==',n,out[n]['model'],'extra:',out[n].get('extra_speech'))
        for l in out[n]['lines']: print(f" {l['n']:2d} {l['start']:6.2f}-{l['end']:6.2f} ok={l['ok']} nat={l.get('natural')} {l['problem']}")
