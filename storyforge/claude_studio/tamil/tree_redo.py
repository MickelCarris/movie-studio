import numpy as np, soundfile as sf, gem_tts as G
G.V['TreeC']=('Algieba','an ancient magical tree speaking slowly in a deep, calm, eerie voice, every word clear and easy to understand, not whispering')
for sid,tx in [('s38','மல்லி...'),('p26','மல்லி... திருப்பிக் குடு.')]:
    a,sr=G.tts_old('TreeC',tx,model='gemini-2.5-flash-preview-tts'); sf.write(f'vo_ta/{sid}.wav',a,sr); print(sid,round(len(a)/sr,2),G.transcribe(f'vo_ta/{sid}.wav'),flush=True)
