import base64,json,os,sys,urllib.request,time
K=os.environ['GK']
for f in sys.argv[2:]:
    b=base64.b64encode(open(f,'rb').read()).decode()
    body={'contents':[{'parts':[{'inline_data':{'mime_type':'audio/wav','data':b}},{'text':'Transcribe this Tamil speech exactly in Tamil script, every sound including interjections. Output only the transcript.'}]}]}
    for m in sys.argv[1].split(','):
        try:
            r=json.load(urllib.request.urlopen(urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent',json.dumps(body).encode(),{'x-goog-api-key':K,'Content-Type':'application/json'}),timeout=120))
            print(f,'|',r['candidates'][0]['content']['parts'][0]['text'].strip()); break
        except Exception as e: print(f,m,'ERR',str(e)[:60]); time.sleep(15)
