# Golden Seed Episode 7: 47 Tamil voice lines with Gemini TTS.
# The Gemini key comes from GK / GEMINI_API_KEY, or from a network secret saved on the cloud environment
# (host generativelanguage.googleapis.com, header x-goog-api-key). Never paste a key in chat. Run: python3 ep5_tamil_voices.py
# Result: ep5_voices.zip (00.wav ... 62.wav)
import os, io, re, json, time, base64, urllib.request, urllib.error, zipfile, wave
import numpy as np
L = [["bala", "திரும்பிப் பாக்காத மல்லி. ஓடு!", "terrified, breathless, urgent"], ["malli", "பாலா... நேரா தானே ஓடுனோம். திரும்ப இங்கயே எப்படி வந்தோம்?", "out of breath, frightened, confused"], ["girl", "எல்லாரும் திரும்பி இங்க தான் வருவாங்க.", "sweet, soft, chilling"], ["bala", "யாரு... யாரு நீ?", "frightened, stammering a little"], ["girl", "மறந்து போச்சு. என் பேர கண்டுபிடிங்க. வீட்டுக்குப் போகலாம்.", "sad, lonely, quiet"], ["girl", "ஒரே ஒரு வாய்ப்பு. தப்பா சொன்னா... உங்க பேர நான் எடுத்துக்குவேன்.", "cold, slow, creepy"], ["kaakai", "பாட்டி! பாலாவையும் மல்லியையும் மரம் இழுத்துட்டுப் போயிடுச்சு!", "urgent, alarmed, croaky"], ["grandma", "எப்போ?", "sharp, frightened"], ["kaakai", "ஒரு நிமிஷம் ஆச்சு.", "flat, worried"], ["grandma", "வெளிய ஒரு நிமிஷம்னா... உள்ள நாப்பத்தி ரெண்டு நாள்.", "crying, horrified, slow"], ["kaakai", "நாப்பத்தி ரெண்டு நாளா? முறுக்கு கூட இல்லாமயா?", "deadpan, shocked, comic"], ["grandma", "உள்ள ஒரு சின்னப் பொண்ணு இருக்கா. நான் தான் அவள விட்டுட்டு வந்தேன்.", "barely a voice, a terrible confession"], ["malli", "பொண்ணே, உனக்கு என்ன ஞாபகம் இருக்கு?", "gentle, a little afraid"], ["girl", "ஒரு விளக்கு. ஒரு பாட்டு. அப்புறம்... ரொம்ப பேசுற ஒரு காக்கா.", "dreamy, sad, remembering"], ["bala", "என்னது! நம்ம காக்காய்க்கு இவள தெரியுமா?", "shocked"], ["bala", "யோசி மல்லி. யோசி!", "nervous, urgent"], ["girl", "யோசி... யாரு?", "puzzled, quiet"], ["bala", "மல்லி.", "plain, puzzled"], ["girl", "உன் வாய் அசையுது. ஆனா ஒண்ணுமே கேக்கல.", "frightened, small"], ["malli", "பாலா... என் பேரு அவளுக்குக் கேக்கவே இல்ல.", "scared whisper, realising"], ["murugan", "இது ஊரோட பழைய புத்தகம். ஒரு பொண்ணு காணாமப் போயிருக்கா. ஒன்பது வயசு. ரெட்ட ஜடை.", "worried, serious, hushed"], ["kaakai", "அவ பேரு?", "low, serious"], ["murugan", "பேரு இருந்த இடத்துல ஒரு ஓட்ட. எதோ அத தின்னுருக்கு.", "scared, hushed"], ["kaakai", "பாட்டி. நீங்க பாட்டி ஆகுறதுக்கு முன்னாடி... உங்க பேரு என்ன?", "slow, serious"], ["grandma", "தெரியல. அறுபது வருஷம் ஆச்சு... யாருமே என்ன கேக்கல.", "crying, broken"], ["kaakai", "அப்போ மல்லிக்கு அந்தப் பேர வெச்சது யாரு?", "quiet, suspicious"], ["grandma", "நான் தான். யாராவது அந்தப் பேர பத்திரமா வெச்சுக்கணும்னு மட்டும் தோணுச்சு.", "scared whisper, trembling"], ["bala", "மரம் உன் பேர திங்கல. அவளோட பேர தின்னுருந்தா?", "scared whisper, thinking"], ["malli", "ரெண்டும் ஒரே பேரு. பாட்டி அவங்களோட பேரயே எனக்கு வெச்சிருக்காங்க.", "tearful, stunned"], ["tree", "ஜாக்கிரத குழந்தை. ஒரு பேரு. ஒருத்திக்கு மட்டும் தான்.", "deep, slow, threatening"], ["malli", "அப்போ... அத அவளுக்கே குடுத்துடுறேன்.", "sad, brave, quiet"], ["bala", "வேண்டாம்! அப்புறம் நீ யாரு?", "angry, desperate"], ["malli", "நீ என்ன ஞாபகம் வெச்சுக்குவ.", "tearful, trusting, soft"], ["malli", "பொண்ணே. எடுத்துக்கோ. இது எப்பவுமே உன்னோடது தான்.", "crying, loving"], ["girl", "மல்லி. என் பேரு... மல்லி!", "whisper of wonder that grows into joy"], ["bala", "சாதிச்சிட்ட! நீ சாதிச்சிட்ட...", "happy, laughing, then the voice slowly fades into confusion"], ["bala", "உன் பேரு... என்ன?", "scared, empty"], ["malli", "தெரியல.", "crying, tiny voice"], ["grandma", "அது... நான் தான்.", "scared whisper, stunned"], ["young", "என்ன விட்டுட்டு... நீ மட்டும் வயசாயிட்ட.", "calm, sad, reproachful"], ["kaakai", "ஒரு நிமிஷம். நம்ம மல்லி எங்க?", "worried, looking around"], ["young", "நான் இங்க தானே இருக்கேன்.", "sweet, smiling, slightly eerie"], ["kaakai", "நீ இல்ல. மஞ்சள் ரிப்பன். அவ முறுக்க என்கூட பங்கு போட்டுக்குவா!", "upset, almost shouting"], ["grandma", "காக்கை... வேற பொண்ணே இங்க இருந்தது இல்லயே.", "confused, gentle"], ["kaakai", "யாருக்குமே ஞாபகம் இல்ல. எனக்கு மட்டும் தான்.", "scared, very quiet"], ["bala", "உன்ன ஞாபகம் வெச்சுக்குவேன். ஞாபகம் வெச்சுக்குவேன். ஞாபகம்... யார?", "crying, repeating, then lost"], ["bala", "யாருக்காவது நான் பேசுறது கேட்டா... அவ பேர சொல்லுங்க. ப்ளீஸ்.", "pleading whisper to someone far away"]]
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
 'young':  ('Achernar',  'a 9-year-old girl who was lost for sixty years, soft and calm, a little strange, clear voice'),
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
    for i in ids: print(who, 'line', i); make(who, [i])  # one by one, so that no word can land in another line
have = [f for f in sorted(os.listdir(OUT)) if f.endswith('.wav')]; miss = [i for i in range(len(L)) if f'{i:02d}.wav' not in have]
with zipfile.ZipFile('ep5_voices.zip', 'w') as z: [z.write(f'{OUT}/{f}', f) for f in have]
print('\nDONE:', len(have), 'of', len(L), 'voices.', 'All ready!' if not miss else f'Missing lines {miss}: today\'s free Gemini limit is used up. Run this again tomorrow.')
