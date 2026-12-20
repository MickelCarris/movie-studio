# Golden Seed voices on Kaggle CPU (no GPU hours): Kokoro, the same model,
# voices and settings as the approved Episode 1, so lines come out identical.
EMBEDDED_JOB_B64 = ''
import base64, json, os, subprocess, sys, time, hashlib, urllib.request
t0 = time.time()
job = json.loads(base64.b64decode(EMBEDDED_JOB_B64).decode('utf-8'))
out = '/kaggle/working'
subprocess.run([sys.executable, '-m', 'pip', 'install', '-q', 'kokoro-onnx==0.6.1', 'soundfile'], check=True)
base = 'https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0'
files = {'kokoro-v1.0.onnx': '7d5df8ecf7d4b1878015a32686053fd0eebe2bc377234608764cc0ef3636a6c5',
         'voices-v1.0.bin': 'bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d'}
os.makedirs('/tmp/kokoro', exist_ok=True)
for name, sha in files.items():
    p = '/tmp/kokoro/' + name
    for attempt in range(3):
        try:
            urllib.request.urlretrieve(base + '/' + name, p)
            h = hashlib.sha256(open(p, 'rb').read()).hexdigest()
            if h == sha: break
            raise RuntimeError('model file changed: ' + name)
        except Exception as e:
            if attempt == 2: raise
            time.sleep(5)
print('setup %.0fs' % (time.time() - t0), flush=True)
import numpy as np, soundfile as sf
from kokoro_onnx import Kokoro
k = Kokoro('/tmp/kokoro/kokoro-v1.0.onnx', '/tmp/kokoro/voices-v1.0.bin')
os.makedirs(out + '/voices', exist_ok=True)
done = []
for ln in job['lines']:
    voice = ln['voice']
    lang = ln.get('lang') or ('en-gb' if voice.startswith('b') else 'en-us')
    a, sr = k.create(ln['text'], voice=voice, speed=float(ln.get('speed', 1.0)), lang=lang)
    sf.write(out + '/voices/' + ln['id'] + '.wav', np.asarray(a, dtype=np.float32), sr, subtype='PCM_16')
    pcm, _ = sf.read(out + '/voices/' + ln['id'] + '.wav', dtype='int16')
    print('line', ln['id'], '%.3f' % (len(pcm) / sr), hashlib.sha256(pcm.tobytes()).hexdigest()[:16], flush=True)
    done.append(ln['id'])
json.dump({'done': done, 'seconds': round(time.time() - t0, 1)}, open(out + '/voices_done.json', 'w'))
print('made %d lines in %.0fs' % (len(done), time.time() - t0), flush=True)
