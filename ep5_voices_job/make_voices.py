# Golden Seed Episode 6: 55 Tamil voice lines with Gemini TTS.
# The Gemini key comes from GK / GEMINI_API_KEY, or from a network secret saved on the cloud environment
# (host generativelanguage.googleapis.com, header x-goog-api-key). Never paste a key in chat. Run: python3 ep5_tamil_voices.py
# Result: ep5_voices.zip (00.wav ... 62.wav)
import os, io, re, json, time, base64, urllib.request, urllib.error, zipfile, wave
import numpy as np
L = [["bala", "காக்கை? நான் இன்னும் உயிரோட தான் இருக்கேனா?", "terrified whisper in the dark"], ["kaakai", "ரெண்டு கை, ரெண்டு கால், ஒரு காலி மண்டை. எல்லாம் சரியா இருக்கு.", "dry, deadpan joke"], ["girl", "என் பேர திருப்பிக் குடு.", "cold whisper in the dark"], ["bala", "உன் பேரு எனக்குத் தெரியாது!", "scared, voice breaking"], ["girl", "அப்போ... ஞாபகம் வர்ற வரைக்கும் இங்கயே இரு.", "sweet, soft, chilling"], ["grandma", "முழிச்சிட்டியா கண்ணு! மூணு நாள் காய்ச்சல். சாப்பிடு கண்ணு.", "very warm, loving, a little too perfect"], ["bala", "அந்த மரம்! மல்லிய இழுத்துட்டுப் போயிடுச்சு!", "panicking, just woken from a nightmare"], ["grandma", "எந்த மரம்?", "calm, smiling, blank"], ["malli", "தூங்குமூஞ்சி! வா, விளையாடலாம்!", "bright, playful, teasing"], ["malli", "ஏன்டா அழுற?", "surprised, gentle"], ["bala", "ஒரு பயங்கரமான கனவு கண்டேன்.", "relieved, crying softly"], ["grandma", "எல்லாம் முடிஞ்சு போச்சு. சாப்பிடு கண்ணு.", "warm, soothing"], ["bala", "காக்கை! ஏதாவது கிண்டல் பண்ணு!", "happy, excited"], ["malli", "காக்கா எப்படிடா பேசும்?", "laughing, teasing"], ["bala", "என் காக்கா வாயே மூடாது.", "quiet, uneasy"], ["murugan", "என்ன ஒரு அழகான காலை!", "cheerful, hearty, like an announcement"], ["bala", "மாமா, அந்த தங்க மரம் எங்க?", "curious, a little worried"], ["murugan", "புகார் ஏத்துக்கிட்டேன். அடுத்த வாரம் வாங்க.", "calm and official, cheerful"], ["bala", "நான் புகாரே குடுக்கலயே.", "confused"], ["bala", "மாமா... உங்க வீட்டுக்குள்ள என்ன இருக்கு?", "suspicious, careful"], ["bala", "அவர் வீட்டுக்குள்ள நான் போனதே இல்ல.", "whisper to himself, realising something"], ["bala", "உள்ள வீடே இல்ல. வெறும் கதவு மட்டும் தான்.", "shocked, breathless"], ["malli", "பாலா! நான் ஒரு புதுப் பாட்டு கத்துக்கிட்டேன்!", "happy, proud, running up"], ["bala", "இது பாட்டியோட தாலாட்டு. யார் சொல்லிக் குடுத்தா?", "worried, slow"], ["malli", "அந்தச் சின்னப் பொண்ணு. தெனமும் ராத்திரி பாடுவா.", "casual, innocent"], ["bala", "எந்தச் சின்னப் பொண்ணு?", "afraid, quiet"], ["malli", "அவளுக்கு அவ பேரே மறந்து போச்சாம். உன்கிட்ட கேக்கறேன்னு சொன்னேன்.", "innocent, cheerful, not knowing it is creepy"], ["bala", "பத்து... முப்பது... நாப்பத்தி ஒண்ணு. இத யார் கீறினது?", "frightened whisper, counting"], ["bala", "இது என் கையெழுத்து.", "stunned, almost no voice"], ["bala", "எனக்கு நானே ஒரு குறிப்பு எழுதியிருக்கேன். உனக்குத் தெரியாதத அவங்ககிட்ட கேளு.", "whisper, reading slowly"], ["grandma", "சாப்பிடு கண்ணு.", "warm, sweet, exactly the same as always"], ["bala", "பாட்டி... நீங்க சின்னப் பொண்ணா இருந்தப்போ, உங்க பேரு என்ன?", "scared but brave, testing her"], ["bala", "உங்களுக்குத் தெரியாது. ஏன்னா எனக்கே தெரியாது.", "heartbroken, tearful"], ["bala", "இரு. இன்னொரு வரிசை இருக்கு. இது என் கையெழுத்து இல்ல.", "sudden shock, fast"], ["bala", "இங்க இன்னொருத்தரும் நிஜம்.", "hopeful trembling whisper"], ["bala", "மல்லி! எனக்குத் தெரியாத ஒண்ணு சொல்லு!", "out of breath, desperate"], ["malli", "என்னது?", "confused"], ["bala", "ஏதாவது சொல்லு! ப்ளீஸ்!", "begging, crying"], ["malli", "உன் மாம்பழத்த நான் தான் சாப்பிட்டேன். போன வருஷம். காக்கை திருடிடுச்சுன்னு பொய் சொன்னேன்.", "guilty, small voice, confessing"], ["bala", "நீ நிஜம்!", "crying and laughing with joy"], ["malli", "ஒரு மாம்பழத்துக்கா அழுற?", "baffled, funny"], ["bala", "ஒரு வாரம் அவன்கிட்ட பேசாம இருந்தேன்டி!", "comic outrage through tears"], ["malli", "பாலா... நான் வீட்டுக்கு வந்ததே ஏன் ஞாபகம் இல்ல?", "laughter dying into fear"], ["bala", "ஏன்னா நீ வரவே இல்ல. இது நம்ம ஊரே இல்ல.", "very sad, gentle"], ["malli", "மாமா... இப்போ நடு ராத்திரி.", "terrified whisper"], ["tree", "உன் ஞாபகத்த வெச்சு தான் இந்தக் காலைய கட்டினேன். ஏன் என்ன விட்டுட்டு போயிட்டே இருக்க?", "deep, slow, wounded and threatening"], ["bala", "ஏன்னா என் ஃப்ரெண்ட்ஸ் அடுத்து என்ன சொல்லுவாங்கன்னு உனக்குத் தெரியாது!", "brave, angry shout"], ["bala", "ஓடு!", "screaming"], ["malli", "சூரியன்! பாலா, வெளிய வந்துட்டோம்!", "overjoyed, breathless"], ["bala", "காக்கை! ஜெயிச்சுட்டோம்! உயிரோட இருக்கோம்!", "overjoyed shout"], ["bala", "இத நீ முன்னாடியே சொன்ன.", "smile fading, slow"], ["bala", "காக்கை. புதுசா ஏதாவது சொல்லு.", "quiet dread"], ["malli", "பாலா... ஏன் அவன் பேச மாட்டேங்கிறான்?", "frightened, small"], ["bala", "நாப்பத்தி ரெண்டு.", "empty, hopeless whisper"], ["girl", "என் பேரு ஞாபகம் வந்துச்சா?", "sweet, soft, very close, chilling"]]
KEY = os.environ.get('GK') or os.environ.get('GEMINI_API_KEY')
print('Using the key from the environment' if KEY else 'No key variable: relying on the network secret')
VOICE = {
 'malli':  ('Leda',      'a brave 9-year-old Tamil village girl, natural child voice, real emotion'),
 'copy':   ('Leda',      'a 9-year-old girl who sounds sweet but slightly wrong: too calm, too smooth, always smiling, eerie'),
 'bala':   ('Achird',    'a chubby, funny, friendly 10-year-old Tamil boy with a high childlike voice, easily scared'),
 'grandma':('Gacrux',    'an old Tamil grandmother, slow and warm, but hiding a dark secret'),
 'murugan':('Fenrir',    'a loud, comic, forgetful Tamil village headman of 50'),
 'kaakai': ('Algenib',   'a dry, sarcastic, gravelly old crow, deadpan'),
 'tree':   ('Algieba',   'an ancient evil tree speaking slowly in a deep, eerie, terrifying voice, every word clear, not whispering'),
 'girl':   ('Achernar',  'a small lonely girl speaking from the dark, soft, flat, cold, almost whispering')}
MODELS = ['gemini-3.1-flash-tts-preview', 'gemini-2.5-pro-preview-tts', 'gemini-2.5-flash-preview-tts']
dead = set(); OUT = 'ep5_voices'; os.makedirs(OUT, exist_ok=True)
def ask(voice, prompt):
    for m in MODELS:
        if m in dead: continue
        for k in range(4):
            body = {'contents': [{'parts': [{'text': prompt}]}], 'generationConfig': {'responseModalities': ['AUDIO'], 'speechConfig': {'voiceConfig': {'prebuiltVoiceConfig': {'voiceName': voice}}}}}
            try:
                r = urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{m}:generateContent', data=json.dumps(body).encode(), headers={**({'x-goog-api-key': KEY} if KEY else {}), 'Content-Type': 'application/json'})
                d = json.load(urllib.request.urlopen(r, timeout=240)); raw = base64.b64decode(d['candidates'][0]['content']['parts'][0]['inlineData']['data'])
                if raw[:4] == b'RIFF': w = wave.open(io.BytesIO(raw)); return np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32) / 32768, w.getframerate()
                return np.frombuffer(raw, np.int16).astype(np.float32) / 32768, 24000
            except urllib.error.HTTPError as e:
                t = e.read().decode(errors='ignore')
                if e.code in (401, 403) or (e.code == 400 and 'api key' in t.lower()): print(e.code, t[:300]); raise SystemExit('Gemini got no valid key. Check the network secret or the GK variable.')
                if e.code == 404 or 'PerDay' in t or 'per day' in t: print('  ', m, 'not available today, trying the next one'); dead.add(m); break
                time.sleep(35 if e.code == 429 else 8)
            except Exception as e: print('  retry', repr(e)[:80], flush=True); time.sleep(8)
    return None, None
def split(a, sr, texts):
    n = len(texts)
    if n == 1: return [a]
    h = int(.02 * sr); e = np.array([np.sqrt((a[i:i + h] ** 2).mean()) for i in range(0, len(a) - h, h)]); th = max(np.percentile(e, 95) * .05, 1e-4); q = e < th; runs = []; i = 0
    while i < len(q):
        if q[i]:
            j = i
            while j < len(q) and q[j]: j += 1
            if i > 0 and j < len(q) and j - i >= 12: runs.append((i, j))
            i = j
        else: i += 1
    if len(runs) < n - 1: return None
    # choose the pauses that best match the length of every line
    mids = [(x + y) / 2 for x, y in runs]; lens = [y - x for x, y in runs]; T = len(e); ex = np.array([len(t) + 6. for t in texts]); ex = ex / ex.sum() * T; K = len(runs); INF = 1e18
    D = np.full((n, K + 1), INF); B = np.zeros((n, K + 1), int)
    for k in range(K): D[0][k] = ((mids[k] - ex[0]) / ex[0]) ** 2 - lens[k] * .02
    for m in range(1, n - 1):
        for k in range(m, K):
            for p in range(m - 1, k):
                c = D[m - 1][p] + ((mids[k] - mids[p] - ex[m]) / ex[m]) ** 2 - lens[k] * .02
                if c < D[m][k]: D[m][k] = c; B[m][k] = p
    k = int(np.argmin([D[n - 2][k] + ((T - mids[k] - ex[n - 1]) / ex[n - 1]) ** 2 for k in range(K)])); cut = [k]
    for m in range(n - 2, 0, -1): k = B[m][k]; cut.append(k)
    ed = [0] + [int(mids[k] * h) for k in cut[::-1]] + [len(a)]; return [a[ed[i]:ed[i + 1]] for i in range(n)]
def save(i, a, sr):
    nz = np.where(np.abs(a) > np.abs(a).max() * .02)[0]
    if len(nz) == 0: return 0
    a = a[max(0, nz[0] - int(.04 * sr)):nz[-1] + int(.12 * sr)]; a = a / np.abs(a).max() * .9; w = wave.open(f'{OUT}/{i:02d}.wav', 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes((a * 32767).astype(np.int16).tobytes()); w.close(); return len(a) / sr
def make(who, ids):
    v, st = VOICE[who]; notes = '\n'.join(f'Line {k + 1}: {L[i][2]}' for k, i in enumerate(ids)); text = '\n\n'.join(L[i][1] for i in ids)
    p = f'You are voicing one character in a Tamil animated mystery film. Character: {st}. Speak natural, everyday spoken Tamil as in current Tamil movies, acted with real feeling, never like reading.\n' + (f'There are {len(ids)} separate lines. Leave a clear silent pause of two full seconds between lines. ' if len(ids) > 1 else '') + f'How to act each line (do NOT speak these notes):\n{notes}\n\nSpeak ONLY this Tamil text:\n{text}'
    a, sr = ask(v, p)
    if a is None: return False
    parts = split(a, sr, [L[i][1] for i in ids])
    if parts is None:
        if len(ids) == 1: return False
        print('   pauses unclear, splitting the job in two'); h = len(ids) // 2; return make(who, ids[:h]) & make(who, ids[h:])
    for i, s in zip(ids, parts): print(f'   line {i:02d}  {save(i, s, sr):.1f}s')
    return True
for who in VOICE:
    ids = [i for i, l in enumerate(L) if l[0] == who and not os.path.exists(f'{OUT}/{i:02d}.wav')]
    if ids: print(who, len(ids), 'lines'); make(who, ids)
have = [f for f in sorted(os.listdir(OUT)) if f.endswith('.wav')]; miss = [i for i in range(len(L)) if f'{i:02d}.wav' not in have]
with zipfile.ZipFile('ep5_voices.zip', 'w') as z: [z.write(f'{OUT}/{f}', f) for f in have]
print('\nDONE:', len(have), 'of', len(L), 'voices.', 'All ready!' if not miss else f'Missing lines {miss}: today\'s free Gemini limit is used up. Run this again tomorrow.')
