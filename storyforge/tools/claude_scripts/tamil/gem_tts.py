import os, json, base64, time, io, urllib.request, numpy as np, soundfile as sf
KEY=os.environ['GK']; URL='https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash-lite-tts:generateContent'
V={'Narrator':('Charon','a deep, calm, mysterious Tamil storyteller narrating a thriller, natural spoken Tamil'),
   'Malli':('Leda','a curious, brave 9-year-old Tamil village girl, natural and expressive'),
   'Bala':('Puck','a chubby, easily scared, funny 10-year-old Tamil boy, playful and quick'),
   'Grandma':('Gacrux','an old Tamil grandmother, slow, warm but worried, hiding a secret'),
   'Murugan':('Fenrir','a loud, bossy but forgetful Tamil village headman, comic'),
   'Kaakai':('Algenib','a dry, sarcastic, gravelly talking crow, deadpan'),
   'Tree':('Enceladus','an ancient eerie tree, very slow, breathy, haunting whisper')}
def tts(sp,text,extra=''):
    voice,style=V[sp]
    body={'contents':[{'role':'user','parts':[{'text':text,'speech_metadata':{'style':style+(', '+extra if extra else '')}}]}],
          'generationConfig':{'responseModalities':['AUDIO'],'speechConfig':{'voiceConfig':{'voice':voice}}}}
    for k in range(10):
        try:
            req=urllib.request.Request(URL,data=json.dumps(body).encode(),headers={'x-goog-api-key':KEY,'Content-Type':'application/json'})
            d=json.load(urllib.request.urlopen(req,timeout=120))
            raw=base64.b64decode(d['candidates'][0]['content']['parts'][0]['inlineData']['data'])
            if raw[:4]==b'RIFF': a,sr=sf.read(io.BytesIO(raw))
            else: a=np.frombuffer(raw,np.int16)/32768.0; sr=24000
            return a.astype(np.float32),sr
        except Exception as e:
            err=e.read().decode()[:300] if hasattr(e,'read') else repr(e); print('retry',k,err[:80].replace(chr(10),' ')); time.sleep(35 if '429' in err or 'quota' in err else 8)
    raise RuntimeError('tts failed')
if __name__=='__main__':
    L=[('Narrator','அறுபது வருஷத்துக்கு முன்னாடி, வானத்துல இருந்து ஏதோ ஒண்ணு இந்த ஊருக்குள்ள விழுந்துச்சு.'),
       ('Malli','ஒரு விதை... ஆனா சூடா இருக்கு! உள்ள இதயம் துடிக்கிற மாதிரி.'),
       ('Kaakai','அதை அங்கேயே வச்சிடு பாப்பா. சில விஷயங்களை புதைச்சு வச்சதுக்கு காரணம் இருக்கு.'),
       ('Bala','மல்லி! அது என்ன ஸ்வீட்டா? மின்னுது! மின்னுற ஸ்வீட்டா?'),
       ('Grandma','பொழுது சாஞ்சதுக்கு அப்புறம் எதையும் நடக்கூடாது. சத்தியம் பண்ணு மல்லி.'),
       ('Murugan','என் ஊர் மைதானத்துல மரம் நட்டது யாரு? நான் தான் ஊர் தலைவர்!'),
       ('Tree','மல்லி... திருப்பிக் குடு.')]
    out=[]
    for sp,tx in L:
        a,sr=tts(sp,tx); print(sp,round(len(a)/sr,2)); out+=[a/ (np.abs(a).max()+1e-9)*0.9,np.zeros(int(0.6*sr),np.float32)]
    sf.write('/tmp/gem_sample.wav',np.concatenate(out),sr)

def tts_old(sp,text,model='gemini-2.5-flash-preview-tts'):
    voice,style=V[sp]
    url=f'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent'
    body={'contents':[{'parts':[{'text':f'Read the following Tamil text aloud as {style}. Only speak the Tamil text:\n{text}'}]}],
          'generationConfig':{'responseModalities':['AUDIO'],'speechConfig':{'voiceConfig':{'prebuiltVoiceConfig':{'voiceName':voice}}}}}
    for k in range(6):
        try:
            req=urllib.request.Request(url,data=json.dumps(body).encode(),headers={'x-goog-api-key':KEY,'Content-Type':'application/json'})
            d=json.load(urllib.request.urlopen(req,timeout=180))
            cand=d['candidates'][0]
            if 'content' not in cand:
                # a blocked/failed answer still uses a request: never retry the same text blindly
                raise RuntimeError('NOAUDIO '+str(cand.get('finishReason')))
            raw=base64.b64decode(cand['content']['parts'][0]['inlineData']['data'])
            if raw[:4]==b'RIFF': a,sr=sf.read(io.BytesIO(raw))
            else: a=np.frombuffer(raw,np.int16)/32768.0; sr=24000
            return a.astype(np.float32),sr
        except RuntimeError:
            raise
        except Exception as e:
            err=e.read().decode()[:600] if hasattr(e,'read') else repr(e)
            if 'per day' in err: raise RuntimeError('DAILY '+model)
            if '"code": 403' in err or '"code": 400' in err: raise RuntimeError('REFUSED '+err[:200])
            print('retry',k,err[:80].replace(chr(10),' ')); time.sleep(35 if '429' in err else 8)
    raise RuntimeError('tts failed')
def transcribe(wav_path,model='gemini-flash-lite-latest'):
    b=base64.b64encode(open(wav_path,'rb').read()).decode()
    url=f'https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent'
    body={'contents':[{'parts':[{'inline_data':{'mime_type':'audio/wav','data':b}},{'text':'Transcribe this Tamil speech exactly in Tamil script, word by word as pronounced. Output only the transcript.'}]}]}
    req=urllib.request.Request(url,data=json.dumps(body).encode(),headers={'x-goog-api-key':KEY,'Content-Type':'application/json'})
    d=json.load(urllib.request.urlopen(req,timeout=120)); return d['candidates'][0]['content']['parts'][0]['text'].strip()
