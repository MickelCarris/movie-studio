import sys, numpy as np, soundfile as sf, warnings; warnings.filterwarnings('ignore')
from TTS.utils.synthesizer import Synthesizer
B='/home/claude/tamil/dl/ta/'
_s=None
def syn():
    global _s
    if _s is None: _s=Synthesizer(tts_checkpoint=B+'fastpitch/best_model.pth',tts_config_path=B+'fastpitch/config.json',vocoder_checkpoint=B+'hifigan/best_model.pth',vocoder_config=B+'hifigan/config.json',use_cuda=False)
    return _s
def speak(text,spk):
    s=syn(); w=s.tts(text,speaker_name=spk); return np.array(w,dtype=np.float32), s.output_sample_rate
if __name__=='__main__':
    import time; t=time.time()
    a,sr=speak('ஒரு விதை... சூடா இருக்கு. இதயம் துடிக்கிற மாதிரி!','female'); sf.write('/tmp/ta_f.wav',a,sr)
    b,sr=speak('அறுபது வருஷத்துக்கு முன்னாடி, நட்சத்திரங்கள்ல இருந்து ஏதோ ஒண்ணு இந்த ஊருக்குள்ள விழுந்துச்சு.','male'); sf.write('/tmp/ta_m.wav',b,sr)
    print(sr,len(a)/sr,len(b)/sr,time.time()-t)
