import numpy as np, librosa, soundfile as sf
from ttsta import speak
VOICE={'Narrator':('male',-1,0.95),'Malli':('female',3,1.05),'Bala':('male',6,1.1),'Grandma':('female',-2,0.9),
       'Murugan':('male',0,1.0),'Kaakai':('male',2,1.0),'Tree':('male',-3,0.85)}
def make(sp,text):
    spk,st,rate=VOICE[sp]; a,sr=speak(text,spk)
    if st: a=librosa.effects.pitch_shift(a,sr=sr,n_steps=st)
    if rate!=1.0: a=librosa.effects.time_stretch(a,rate=rate)
    a=a/ (np.abs(a).max()+1e-9)*0.9
    return a.astype(np.float32),sr
if __name__=='__main__':
    L=[('Narrator','அறுபது வருஷத்துக்கு முன்னாடி, வானத்துல இருந்து ஏதோ ஒண்ணு இந்த ஊருக்குள்ள விழுந்துச்சு.'),
       ('Malli','ஒரு விதை... ஆனா சூடா இருக்கு! உள்ள இதயம் துடிக்கிற மாதிரி.'),
       ('Kaakai','அதை அங்கேயே வச்சிடு பாப்பா. சில விஷயங்களை புதைச்சு வச்சதுக்கு காரணம் இருக்கு.'),
       ('Bala','மல்லி! அது என்ன ஸ்வீட்டா? மின்னுது! மின்னுற ஸ்வீட்டா?'),
       ('Grandma','பொழுது சாஞ்சதுக்கு அப்புறம் எதையும் நடக்கூடாது. சத்தியம் பண்ணு மல்லி.'),
       ('Murugan','என் ஊர் மைதானத்துல மரம் நட்டது யாரு? நான் தான் ஊர் தலைவர்!')]
    out=[]
    for sp,tx in L:
        a,sr=make(sp,tx); out+= [a,np.zeros(int(0.6*sr),np.float32)]
    sf.write('/tmp/ta_sample.wav',np.concatenate(out),sr); print('ok')
