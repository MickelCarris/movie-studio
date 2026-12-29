# Golden Seed Episode 5: all 63 Tamil voice lines with Gemini TTS.
# The Gemini key comes from GK / GEMINI_API_KEY, or from a network secret saved on the cloud environment
# (host generativelanguage.googleapis.com, header x-goog-api-key). Never paste a key in chat. Run: python3 ep5_tamil_voices.py
# Result: ep5_voices.zip (00.wav ... 62.wav)
import os, io, re, json, time, base64, urllib.request, urllib.error, zipfile, wave
import numpy as np
L = [["copy", "பாலா... தூங்கிட்டியா?", "sweet, soft, almost singing, eerie"], ["bala", "ஆமா. நாளைக்கு வா.", "half asleep, mumbling"], ["copy", "என் நிழல பாத்தியா?", "sweet, slow, eerie"], ["bala", "கட்டிலுக்கு அடியில பாரு...", "deeply asleep, mumbling, trailing off"], ["bala", "நி... நிழலா?", "suddenly awake, terrified whisper"], ["kaakai", "கதவ மட்டும் தொறக்காத.", "low urgent whisper"], ["bala", "நான் மூச்சே விடல!", "terrified whisper"], ["copy", "பரவால்ல. நானே தேடிக்கிறேன்.", "smiling, calm, chilling"], ["murugan", "காணோம்! என் நிழல காணோம்!", "loud comic panic"], ["bala", "கடைசியா எங்க வெச்சீங்க மாமா?", "innocent, helpful"], ["murugan", "கால்ல தான்டா ஒட்டி இருந்துச்சு! உடனே தலைவர் கிட்ட புகார் குடுக்கணும்!", "loud, angry, panicking"], ["kaakai", "தலைவர் நீங்கதான்.", "flat, deadpan"], ["murugan", "அப்போ புகார் ஏத்துக்கிட்டேன். அடுத்த வாரம் வாங்க.", "suddenly calm and official"], ["bala", "மாமா... உங்க கை...", "laugh dying into fear"], ["murugan", "பாலா... என் கை சருகு மாதிரி சத்தம் போடுதுடா.", "very small frightened voice"], ["copy", "என்ன எல்லாரும் வெயில்ல நிக்கிறீங்க?", "too cheerful"], ["bala", "மல்லி... உன் நிழலுக்கு மீசை இருக்கு.", "slow, disbelieving"], ["copy", "வளர்ற வயசு.", "innocent, short, deadpan"], ["kaakai", "மரத்துல ஒரு புது இல முளைச்சிருக்கு. அதுல முருகன் முகம் இருக்கு. விடியறதுக்குள்ள நிழல் திரும்பி வரணும்.", "serious, low"], ["bala", "வரலனா?", "scared"], ["kaakai", "புது தலைவர் தேடணும்.", "dry, dark humour"], ["bala", "பாட்டி! நீங்க மறுபடியும் பாட்டி ஆயிட்டீங்க!", "shocked"], ["grandma", "நேத்து ராத்திரி மரம் என் வயச திருப்பிக் குடுத்துடுச்சு.", "tired, heavy"], ["bala", "அது நல்ல விஷயம் தானே?", "hopeful"], ["grandma", "மரம் எதையும் சும்மா குடுக்காது பாலா. கடன் தீர்ந்தா தான் குடுக்கும்.", "slow, ominous"], ["kaakai", "என்ன கடன்?", "suspicious"], ["grandma", "வந்திருக்குறது மல்லி இல்ல. மரம் செஞ்ச நகல். நிழல் இருந்தா தான் அவளால இங்க வாழ முடியும்.", "avoiding the question, uneasy"], ["bala", "அவள எப்படி நிறுத்துறது?", "determined but scared"], ["grandma", "இத மரத்துக்கு முன்னால ஏத்து. திருடின நிழல், சொந்தக்காரன தேடி ஓடிடும்.", "low, serious"], ["grandma", "ஆனா ஒண்ணு. விளக்க என் பக்கம் மட்டும் திருப்பாத.", "very low, a warning"], ["bala", "ஏன் பாட்டி?", "puzzled"], ["grandma", "கண்ணு கூசும்.", "too quick, hiding something"], ["kaakai", "கூசுறது கண்ணா... இல்ல உண்மையா?", "quiet, suspicious"], ["malli", "பாலா! யாராவது இருக்கீங்களா?", "shouting, desperate"], ["murugan", "புகார்... ஏத்துக்கிட்டேன்...", "sleepy ghostly whisper"], ["malli", "ஒண்ணு... அஞ்சு... நூறு... இத யார் கீறினது?", "frightened whisper, counting"], ["malli", "இது... என் பாட்டி பாடுற தாலாட்டு.", "shocked whisper"], ["girl", "நீ புதுசா?", "calm, flat, very close, eerie small girl"], ["malli", "யாரு நீ? எத்தன நாளா இங்க இருக்க?", "shaking with fear"], ["girl", "நாள் இல்ல. வருஷம்.", "calm, empty"], ["malli", "உன் பேரு என்ன?", "soft, scared"], ["girl", "அத தான் அவ எடுத்துக்கிட்டா.", "sad and cold"], ["tree", "பேசினது போதும்.", "very deep, slow, angry"], ["bala", "மல்லி... முறுக்கு! சூடா இருக்கு!", "calling out, voice shaking"], ["kaakai", "முறுக்கு வெச்சு பேய் புடிக்கிற முதல் ஆள் நீதான்.", "dry, sarcastic"], ["copy", "எனக்கா?", "soft, right at his ear"], ["bala", "ஆ! முன்னாடி வரவே மாட்டியா நீ?!", "screams, then annoyed"], ["copy", "நான் கெட்டவ இல்ல பாலா. எனக்கும் ஒரு வீடு வேணும். அவ்வளவுதான்.", "truly sad, lonely"], ["murugan", "பாலா... சீக்கிரம்... மீசை வரைக்கும் வந்துடுச்சு...", "stiff lips, struggling to speak"], ["bala", "மன்னிச்சிடு.", "tearful whisper"], ["murugan", "வந்துட்டியா செல்லம்! இனிமே சொல்லாம எங்கயும் போகாத!", "overjoyed, like greeting a lost puppy"], ["malli", "பாலா!", "screaming for help"], ["bala", "மல்லி! கைய விடாத!", "shouting, straining"], ["malli", "பாலா, பாட்டிய நம்பாத! அவங்க...", "desperate shout, cut off"], ["tree", "இவ என்னோடவ.", "deep, terrifying, slow"], ["bala", "மல்லி!", "heartbroken scream"], ["bala", "பாட்டிய நம்பாதன்னு... ஏன் சொன்னா?", "barely a voice, stunned"], ["copy", "அக்கா... நீ மட்டும் எப்படி தப்பிச்ச?", "gentle, fading away, smiling"], ["grandma", "பாலா. விளக்க கீழ வை.", "quiet, dangerous"], ["kaakai", "பாலா. திருப்பு.", "firm, low"], ["bala", "பாட்டி... உங்க நிழல்... ஒரு சின்னப் பொண்ணு.", "horrified whisper"], ["tree", "அறுபது வருஷமா... யாருமே கவனிக்கல.", "deep, slow, almost laughing"], ["girl", "என் பேர... திருப்பிக் குடு.", "whisper in the dark, cold"]]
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
