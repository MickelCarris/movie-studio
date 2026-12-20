"""Makes the Episode 1 voice lines (English, Kokoro) for the Golden Seed app's
test film, into storyforge/mobile/assets/golden/ep1/vo1 and vo2.

Run by the APK build (GitHub Actions), so no audio file is ever stored in the
repository. Same model, same voices and speeds as the approved Episode 1, so
the lines come out identical.

usage: python3 make_test_voices.py <kokoro-v1.0.onnx> <voices-v1.0.bin> <assets/golden/ep1>
"""
import importlib.util, os, sys
import numpy as np, soundfile as sf
from kokoro_onnx import Kokoro

here = os.path.dirname(os.path.abspath(__file__))

def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(here, name + '.py'))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m

def main(model, voices, out):
    k = Kokoro(model, voices)
    for part, mod in (('vo1', 'shots1'), ('vo2', 'shots2')):
        sh = load(mod)
        say = getattr(sh, 'say', lambda s: s.replace('Malli', 'Mully').replace('Murugan', 'Moorugan'))
        d = os.path.join(out, part); os.makedirs(d, exist_ok=True)
        n = 0
        for sid, kind, dur, sp, line, ex in sh.SHOTS:
            if not line:
                continue
            voice, speed = sh.VOICE[sp]
            a, sr = k.create(say(line), voice=voice, speed=speed, lang='en-gb' if voice.startswith('b') else 'en-us')
            sf.write(os.path.join(d, sid + '.wav'), np.asarray(a, dtype=np.float32), sr, subtype='PCM_16')
            n += 1
        print(part, n, 'lines')

if __name__ == '__main__':
    main(*sys.argv[1:4])
