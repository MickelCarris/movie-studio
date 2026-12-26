import base64, json, os, sys, urllib.request
KEY=os.environ['GK']; model=sys.argv[1]
a=base64.b64encode(open('/tmp/ep3_small.mp4','rb').read()).decode()
prompt=('This is a Tamil cartoon episode with burned-in Tamil subtitles. Check it carefully and report only real problems, with times in seconds: '
 '(1) a voice speaking while a different character is shown talking on screen, (2) a subtitle that does not match what is being spoken, '
 '(3) any English text visible on screen (signs, captions, books) other than the channel logo and end screen, (4) a character whose mouth keeps moving long after the voice stopped or stays shut while speaking, '
 '(5) jumps, frozen frames, glitches, or awkward pauses. Return JSON only: {"problems":[{"time":s,"what":"..."}],"overall":"..."}')
body={'contents':[{'role':'user','parts':[{'inlineData':{'mimeType':'video/mp4','data':a}},{'text':prompt}]}],'generationConfig':{'responseMimeType':'application/json','temperature':0}}
req=urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent',data=json.dumps(body).encode(),headers={'Content-Type':'application/json','x-goog-api-key':KEY})
try:
    with urllib.request.urlopen(req,timeout=500) as r: d=json.load(r)
except urllib.error.HTTPError as e: print(e.code,e.read().decode()[:300]); sys.exit(1)
print(''.join(p.get('text','') for p in d['candidates'][0]['content']['parts']))
