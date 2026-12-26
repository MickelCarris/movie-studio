import base64, json, os, sys, urllib.request
KEY=os.environ['GK']; model=sys.argv[1]; src=sys.argv[2]; out=sys.argv[3]
a=base64.b64encode(open(src,'rb').read()).decode()
prompt=open(sys.argv[4]).read()
body={'contents':[{'role':'user','parts':[{'inlineData':{'mimeType':'audio/mp3','data':a}},{'text':prompt}]}],
      'generationConfig':{'responseMimeType':'application/json','temperature':0}}
req=urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent',data=json.dumps(body).encode(),headers={'Content-Type':'application/json','x-goog-api-key':KEY})
try:
    with urllib.request.urlopen(req,timeout=400) as r: d=json.load(r)
except urllib.error.HTTPError as e: print(e.code, e.read().decode()[:300]); sys.exit(1)
t=''.join(p.get('text','') for p in d['candidates'][0]['content']['parts'])
open(out,'w').write(t); print(t[:6000])
