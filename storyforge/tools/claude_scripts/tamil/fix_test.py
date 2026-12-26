import numpy as np, soundfile as sf, gem_tts as G
G.V['BalaA']=('Sadachbia','a lively, chubby 10-year-old Tamil boy with a young childlike voice, easily scared and funny')
G.V['BalaB']=('Laomedeia','a 10-year-old Tamil boy (child voice, like a cartoon dub of a little boy), playful, easily scared and funny')
G.V['BalaC']=('Achird','a friendly young Tamil boy with a high childlike voice, excited and a bit scared')
for sp,tx in [('Grandma','பொழுது சாஞ்சதுக்கு அப்புறம் எதையும் நடக் கூடாது. சத்தியம் பண்ணு மல்லி.'),
              ('BalaA','மல்லி! அது என்ன ஸ்வீட்டா? மின்னுது! மின்னுற ஸ்வீட்டா?'),
              ('BalaB','மல்லி! அது என்ன ஸ்வீட்டா? மின்னுது! மின்னுற ஸ்வீட்டா?'),
              ('BalaC','மல்லி! அது என்ன ஸ்வீட்டா? மின்னுது! மின்னுற ஸ்வீட்டா?')]:
    a,sr=G.tts_old(sp,tx); sf.write(f'/tmp/fx_{sp}.wav',a,sr); print(sp,round(len(a)/sr,2),flush=True)
print('T:',G.transcribe('/tmp/fx_Grandma.wav'))
