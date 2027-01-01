"""A script in, a 3D film out. Nothing in here belongs to one story.

    python3 film3d.py script.txt outfolder [--voices folder] [--size 960x540] [--samples 8] [--plan] [--part 1/2]

The script is written the way the Golden Seed app reads it (TITLE, CHARACTERS, SCENE, [action], Name (feeling): line).
Voices: 001.wav, 002.wav ... in the order of the spoken lines. A line without a voice is timed and lip-moved from its text.
What cannot be shown yet is never passed over in silence: it is written to outfolder/report.txt."""
import sys, os, re, math, json, time, subprocess, argparse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
FPS = 24
HERE = os.path.dirname(os.path.abspath(__file__))

# ------------------------------------------------------------------ reading
def read_script(text):
    f = dict(title='Film', cast={}, scenes=[]); people = False
    for raw in text.split('\n'):
        l = raw.strip().strip('*').strip()
        if not l: continue
        m = re.match(r'(?i)^title\s*[:\-]\s*(.+)', l)
        if m: f['title'] = m[1]; continue
        if re.match(r'(?i)^characters', l): people = True; continue
        m = re.match(r'(?i)^scene\s*\d*\s*[-:.–—]?\s*(.*)$', l)
        if m: people = False; f['scenes'].append(dict(place=m[1], items=[])); continue
        if people and l.startswith('-'):
            p = re.split(r'\s[-–—]\s|:', l[1:].strip(), maxsplit=1); f['cast'][p[0].strip()] = p[1].strip() if len(p) > 1 else ''; continue
        if not f['scenes']: f['scenes'].append(dict(place='', items=[]))
        it = f['scenes'][-1]['items']
        if l[0] in '[(': it.append(dict(do=l.strip('[]() '))); continue
        m = re.match(r"^([^:()]{1,34}?)\s*(?:\(([^)]*)\))?\s*:\s*(.+)$", l)
        if m: it.append(dict(who=m[1].strip(), how=(m[2] or '').lower(), say=m[3].strip()))
        else: it.append(dict(do=l))
    return f

FEEL = [('angry', r'angr|furious|shout|scold|cross|fierce|fight|கோப'), ('scared', r'scare|afraid|fright|fear|trembl|terrif|பய'), ('sad', r'\bsad|cry|tear|weep|sob|sorr|lonel|அழு|சோக'),
        ('surprised', r'surpris|shock|amaz|gasp|wonder|stun|அதிர்'), ('happy', r'happ|laugh|smil|joy|excit|cheer|giggl|proud|delight|சிரி|மகிழ்'), ('whisper', r'whisper|quiet|soft|secret'), ('tired', r'tired|sleep|yawn|weak')]
def feeling(*texts, default='calm'):
    for t in texts:
        for k, r in FEEL:
            if t and re.search(r, t.lower()): return k
    return default

# in the order they are tried; each gives (what, seconds)
DOES = [('back', r'\bsteps? back|\bback\w* away|\brecoil|\bflinch', 1.8), ('jump', r'\bjump|\bleap|\bhop|குதி', 2.3), ('run_away', r'\brun\w* (away|off|out)|\bflee|\bescap', 2.4), ('run_in', r'\brun|\brush|\bchas|\bdash|\bhurr|ஓடி', 3.4),
        ('walk_away', r'\b(walk|go|goe|leave)\w* (away|off|out|home)|\bleaves\b', 3.2), ('walk_in', r'\bwalk|\bcome|\benter|\bstep|\barriv|\bapproach|நட|வரு', 3.8),
        ('wave', r'\bwav\w+|கை அசை', 2.6), ('look', r'\blooks? (around|about|left|right|for)|\bsearch|\bpeer', 3.0), ('shake', r'\bshak\w+ (her|his|the|their) head', 1.9), ('nod', r'\bnod', 1.7),
        ('point', r'\bpoint', 2.2), ('laugh', r'\blaugh|\bgiggl|சிரி', 2.4), ('cry', r'\bcr(y|ies)|\bweep|\bsob|\btear', 3.0),
        ('turn', r'\bturns? (around|round|back)', 2.2), ('feel', r'\bstand|\bsmil|\blook|\bstar\w+|\bthink|\blisten|\bwait|\bstop|\bsee|\bwatch|\bfrown|\bsurpris|\bgasp|\bfright|\bangr|\bsad|நில்|பார்', 2.0)]
def doing(t):
    for k, r, s in DOES:
        if re.search(r, t.lower()): return k, s
    return None, 0

def models():
    return {f[:-8] for f in os.listdir(os.path.join(HERE, 'models')) if f.endswith('_rig.npz')}

def plan(f, voices=None):
    """Turns the script into shots; returns them and the honest list of what is missing."""
    have = models(); miss = []; shots = []; n = 0
    key = lambda w: re.sub(r'[^a-z0-9]', '', w.lower())
    for si, sc in enumerate(f['scenes']):
        names = list(f['cast']) + [i['who'] for i in sc['items'] if 'who' in i]; here = []
        for i in sc['items']:
            for w in dict.fromkeys(names):
                seen = i.get('who') == w or ('do' in i and re.search(r'\b' + re.escape(w) + r'\b', i['do']))
                if seen and w not in here: here.append(w)
        body = [w for w in here if key(w) in have]
        for w in here:
            if key(w) not in have: miss.append(f'Scene {si+1}: {w} has no 3D body yet (only the voice is heard). Pictures are needed: front, side, walking, happy.')
        if not re.search(r'(?i)village|street|house|home|road|outside|yard|square|கிராம|தெரு|வீடு', sc['place'] or 'village'): miss.append(f"Scene {si+1}: the place \"{sc['place']}\" is not built yet; the village street stands in for it.")
        p = sc['place'].lower(); sky = 'night' if re.search(r'night|moon|dark|இரவு', p) else 'evening' if re.search(r'even|sunset|dusk|மாலை', p) else 'morning' if re.search(r'morn|dawn|sunrise|காலை', p) else 'day'
        last = {}
        for i in sc['items']:
            s = dict(scene=si, sky=sky, here=body)
            if 'do' in i:
                who = [w for w in body if re.search(r'\b' + re.escape(w) + r'\b', i['do'])] or (body if len(body) == 1 and re.search(r'(?i)\b(she|he|they)\b', i['do']) else [])
                k, sec = doing(i['do'])
                if not who or not k: miss.append(f"Scene {si+1}: [{i['do']}] cannot be shown in 3D yet" + ('' if who else ' (nobody in it has a 3D body)')); 
                if not who: continue
                s.update(who=who, do=k or 'feel', sec=sec or 2.0, mood=feeling(i['do']), text=i['do'])
                for w in who: last[w] = s['mood']
            else:
                n += 1; v = os.path.join(voices, f'{n:03d}.wav') if voices else ''
                v = v if v and os.path.exists(v) else None
                syl = len(re.findall(r'[aeiouy]+|[\u0b85-\u0bb9]', i['say'].lower())); sec = length(v) if v else max(.9, syl * .175 + .12 * len(re.findall(r'[,.!?…]', i['say'])))
                mood = feeling(i['how'], default=None) or feeling(i['say'], default=None) or last.get(i['who'], 'calm')
                s.update(who=[i['who']] if i['who'] in body else [], voice=v, say=i['say'], sec=sec + .55, mood=mood, name=i['who'], line=n, whisper='whisper' in i['how'])
                if not v: miss.append(f"Line {n} ({i['who']}): no voice file {n:03d}.wav; lips move from the text, without sound.")
                if not body: miss.append(f'Scene {si+1}: nobody with a 3D body is there; the empty street is shown.')
            shots.append(s)
    t = 0
    for s in shots: s['frames'] = round(s['sec'] * FPS); s['start'] = t; t += s['frames']
    return shots, list(dict.fromkeys(miss))

def length(p): return float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', p], capture_output=True, text=True).stdout)

def lips_from_text(say, n):
    """No sound: every vowel opens the mouth, m b p close it, o u are round, e i wide."""
    seq = re.findall(r'[aeiou]+|[mbp]|[,.!?…]+|[\u0b80-\u0bff]', say.lower()) or ['a']; o = np.zeros(n); w = np.zeros(n); t = np.linspace(2, max(3, n - 8), len(seq))
    for q, c in zip(t, seq):
        k = np.exp(-((np.arange(n) - q) / 1.7) ** 2)
        if c[0] in 'mbp': o *= 1 - .8 * k
        elif c[0] in ',.!?…': o *= 1 - .9 * k
        else: o = np.maximum(o, k * (.62 if c[0] == 'a' else .40)); w += k * (-.7 if c[0] in 'ou' else .6 if c[0] in 'ei' else 0)
    return o, np.clip(w, -1, 1), np.clip(o * 1.5, 0, 1)

# ------------------------------------------------------------------ acting
def act_all(shots):
    """The movements of everybody in every shot, before anything is drawn."""
    from malli3d import Act, gait, follow, lerp, st
    from talk import hear
    S = lambda a, b, t: float(st(a, b, t)); bell = lambda t, a, w: math.exp(-((t - a) / w) ** 2)
    rs = np.random.RandomState(7); pos = {}; scene = None; prev = None
    for si, s in enumerate(shots):
        if s['scene'] != scene:
            scene = s['scene']; pos = {}; m = len(s['here'])
            for i, w in enumerate(s['here']):
                x = (i - (m - 1) / 2) * .86; pos[w] = dict(x=x, y=-.15 + .10 * abs(i - (m - 1) / 2), turn=0. if m == 1 else (.62 if x < 0 else -.62 if x > 0 else 0.), seed=rs.rand() * 9, in_=True)
            # who comes in later is not standing there before
            for w in s['here']:
                for u in shots[si:]:
                    if u['scene'] != scene: break
                    if w in u['who']: pos[w]['in_'] = u.get('do') not in ('walk_in', 'run_in'); break
        n = s['frames']; T = n / FPS; s['acts'] = {}
        talk = None
        if 'say' in s: 
            o, w_, l = hear(s['voice']) if s['voice'] else lips_from_text(s['say'], n); pad = 5
            talk = [np.pad(q, (pad, max(0, n)))[:n] for q in (o, w_, l)]
        for w in s['here']:
            p = pos[w]; mine = w in s['who']; do = s.get('do') if mine else None; mood = s['mood'] if mine else 'calm'; acts = []; ph = p['seed']; x, y = p['x'], p['y']; turn0 = p['turn']; seen = p['in_'] or do in ('walk_in', 'run_in')
            blinks = np.cumsum(1.4 + 2.6 * rs.rand(30)) - rs.rand() * 1.5; go = do in ('walk_in', 'run_in', 'walk_away', 'run_away'); run = do in ('run_in', 'run_away'); away = go and do.endswith('away')
            if go:
                top = 1.90 if run else .62; side = -1 if x <= 0 else 1; slow = .85 if run else .7; ts = np.arange(n * 4) / FPS / 4
                v = top * (1 - S_arr(st, T - .55 - slow, T - .55, ts)) if not away else top * st(.25, .95, ts); D = np.cumsum(v) / FPS / 4
                head = (1.15 if side < 0 else -1.15) if not away else (1.5 if x > 0 else -1.5); 
                if not away: x0, y0 = x - math.sin(head) * D[-1], y + math.cos(head) * D[-1]
                else: x0, y0 = x, y
            for f in range(n):
                t = f / FPS; a = Act(t=t); br = math.sin(t * 2.1 + p['seed'])
                if go:
                    vv = float(v[f * 4]); r = 0.
                    for _ in range(10): r = min(1, max(0, r - (lerp(1.07, 1.95, r) * lerp(.56, .98, r) - vv) / 1.6))
                    a = gait(a, ph, r, lerp(.56, .98, r), min(1, vv / .60)); ph += lerp(1.07, 1.95, r) * min(1, .35 + vv / .6 * .65 if vv < .6 else 1) / FPS
                    d = float(D[f * 4]); a.x, a.y = x0 + math.sin(head) * d, y0 - math.cos(head) * d; a.turn = lerp(turn0, head, S(0, .6, t)) if away else lerp(head, turn0, S(T - 1.35, T - .5, t)); quiet = 1 - min(1, vv / .6)
                else:
                    a.x, a.y, a.turn = x, y, turn0; quiet = 1.
                    a.arm = {1: (.02, .05, -.16, 0.), -1: (.03, .06, -.18, 0.)}
                a.lift += .0015 * br * quiet; a.sway += .014 * math.sin(t * 1.3 + p['seed']) * quiet; a.tilt += .018 * math.sin(t * .9 + p['seed']) * quiet; a.shake += .03 * math.sin(t * .7 + 2 * p['seed']) * quiet
                e = S(0, .3, t); a.blink = max([0.] + [bell(t, b, .055) for b in blinks]); op = wd = l = 0.
                if talk and mine: op, wd, l = (float(q[f]) for q in talk)
                sm = 0.
                if mood == 'angry': a.frown = .95 * e; a.brow -= .2 * e; sm = -.7; a.lean += .05 * e; a.nod += .05 * l * math.sin(t * 7.5)
                elif mood == 'happy': a.brow += (.35 + .3 * l) * e; sm = .7; a.nod += .03 * l * math.sin(t * 8)
                elif mood == 'sad': a.brow += .6 * e; sm = -.9; a.nod += .13 * e; a.blink = max(a.blink, .22 * e); a.lift -= .006 * e; a.lean += .04 * e
                elif mood == 'scared': a.brow += .95 * e; sm = -.5; a.lean -= .05 * e; a.x += .0015 * math.sin(t * 47) * e; a.tilt += .04 * e
                elif mood == 'surprised': a.brow += 1.0 * S(0, .12, t); sm = 0.; a.lean -= .05 * bell(t, .3, .4); op = max(op, .30 * bell(t, .35, .35)) if not talk else op
                elif mood == 'whisper': a.lean += .09 * e; a.tilt += .05 * e; op *= .6; a.brow += .2 * e
                elif mood == 'tired': a.blink = max(a.blink, .38 * e); a.nod += .10 * e; a.lift -= .006 * e
                else: a.nod += .025 * l * math.sin(t * 7); sm = .12; a.brow += .25 * l
                arm = lambda k, want, g: a.arm.__setitem__(k, tuple(lerp(np.array(a.arm[k]), np.array(want), g)))
                def ask(g, k=1): arm(k, (-.24, .22, -1.08, -.46), g); a.roll[k] = .80 * g; a.open[k] = .72 * g
                if talk and mine:       # hands speak too
                    g = S(.25, .7, t) * (1 - S(T - .55, T - .1, t)); beat = .5 + .5 * math.sin(t * 5.2); k = 1 if a.turn <= 0 else -1
                    if '?' in s['say'] or mood in ('surprised',): ask(g * (.88 + .12 * beat), k)
                    elif mood == 'angry': arm(k, (-.62, .10, -1.05 - .22 * beat, -.1), g); a.open[k] = .5 * g
                    elif mood == 'happy' and T > 1.6: ask(g * (.7 + .3 * beat), k)
                    elif mood == 'scared': [arm(q, (-.55, .02, -1.95, .35), g) for q in (1, -1)]
                    elif mood == 'sad': pass
                    elif T > 1.8: arm(k, (-.22, .12, -.75 - .20 * beat, -.25), g); a.roll[k] = .4 * g; a.open[k] = .4 * g
                if do == 'wave':
                    up = S(.15, .65, t) * (1 - S(T - .55, T - .05, t)); wv = math.sin((t - .6) * 10.5) * S(.5, .75, t); arm(1, (-.25, .55, -2.34 + .17 * wv, -1.3), up); a.roll[1] = -.25 * up; a.open[1] = .95 * up; a.wrist[1] = .26 * wv * up; sm = max(sm, .8); a.brow += .4 * up; a.tilt += .07 * up
                elif do == 'point': g = S(.15, .55, t) * (1 - S(T - .5, T, t)); arm(1, (-1.10, .25, -.18, 0), g); a.open[1] = .8 * g; a.shake += .25 * g
                elif do == 'look': a.shake += .62 * math.sin(2 * math.pi * t / T) * S(0, .3, t); a.nod -= .04; a.brow += .4; a.twist += .16 * math.sin(2 * math.pi * (t - .12) / T) * S(.1, .4, t)
                elif do == 'shake': a.shake += .30 * math.sin(t * 9.5) * S(.1, .3, t) * (1 - S(T - .5, T - .1, t))
                elif do == 'nod': a.nod += .15 * (1 - math.cos(t * 9.)) * S(.05, .2, t) * (1 - S(T - .6, T - .2, t))
                elif do == 'laugh': q = S(.1, .4, t) * (1 - S(T - .4, T, t)); op = q * (.30 + .28 * abs(math.sin(t * 9))); wd = .4 * q; sm = .75 + .25 * q; a.lift += .008 * abs(math.sin(t * 9)) * q; a.nod -= .10 * q; a.blink = max(a.blink, .30 * q); a.brow += .3 * q
                elif do == 'cry': q = S(0, .5, t); a.brow += .5 * q; sm = -1.; a.nod += .16 * q; a.blink = max(a.blink, .45 * q); a.lift += .005 * math.sin(t * 13) * q; [arm(k_, (-.70, .0, -2.15, .40), q) for k_ in (1, -1)]; op = .10 * q
                elif do == 'back': q = S(.1, .5, t); a.y += .16 * q; a.lean -= .10 * bell(t, .4, .3); a.foot[1] = (.0, .05 * bell(t, .25, .1), 0.); a.foot[-1] = (.0, .05 * bell(t, .45, .1), 0.); [arm(k_, (-.55, .25, -1.7, 0), bell(t, .5, .5)) for k_ in (1, -1)]; a.brow += .6 * q
                elif do == 'turn': q = S(.2, 1.2, t); a.turn += math.pi * q * (1 if x <= 0 else -1); a.shake += .35 * bell(t, .45, .25) * (1 if x <= 0 else -1); [a.foot.__setitem__(k_, (0., .035 * abs(math.sin((t - .2) * 9 + (k_ > 0) * math.pi / 2)) * (0 < t - .2 < 1.), 0.)) for k_ in (1, -1)]
                elif do == 'jump':
                    J, AIR = .62, .40; H = 9.8 * AIR * AIR / 8; L = J + AIR; u = (t - J) / AIR; air = 4 * u * (1 - u) if 0 < u < 1 else 0.; dip = S(J - .42, J - .12, t) * (1 - S(J - .10, J + .02, t)); land = bell(t, L + .075, .075) * (t > L - .02); push = S(J - .10, J, t) * (1 - S(J + .02, J + .16, t)); fly = S(J - .10, J + .08, t) * (1 - S(L - .06, L + .22, t))
                    a.lift += -.105 * dip + H * air - .085 * land + .030 * push; a.lean += .20 * dip - .05 * fly + .12 * land; a.nod += -.16 * dip - .05 * fly; sm = max(sm, .8) if mood != 'scared' else sm; op = max(op, .55 * fly); a.brow += .45 * fly
                    for k_ in (1, -1): arm(k_, (.55, .14, -.35, 0), dip); arm(k_, (-1.05, .42, -1.75, -.30), fly); a.foot[k_] = (-.05 * air, H * air + air * (.05 if k_ > 0 else .085) + .045 * push * (1 - air), -.75 * max(push, S(0, .25, u) * (1 - S(.72, 1, u)) if 0 < u < 1 else 0))
                if go and quiet < 1: a.nod += 0.
                if not mine and s['who'] and len(s['here']) > 1:   # the others listen
                    o_ = pos.get(s['who'][0]); a.shake += .10 * (1 if o_ and o_['x'] > x else -1); a.nod += .05 * bell(t, T * .7, .15)
                a.talk = (.90 * op, wd, sm * (e if p.get('sm') is None else 1)); a.seen = seen; a.am = getattr(a, 'am', 1.); acts.append(a)
            blend = p.get('last')       # no jump between two shots: start from how he stood
            if blend is not None and not go and si and shots[si - 1]['scene'] == scene:
                for f in range(min(8, n)):
                    q = S(-.02, 8 / FPS, f / FPS); a = acts[f]
                    for k_ in (1, -1): a.arm[k_] = tuple(lerp(np.array(blend.arm[k_]), np.array(a.arm[k_]), q)); a.roll[k_] = lerp(blend.roll[k_], a.roll[k_], q); a.open[k_] = lerp(blend.open[k_], a.open[k_], q)
                    for k_ in ('brow', 'frown', 'nod', 'shake', 'tilt', 'lean', 'sway', 'twist'): setattr(a, k_, lerp(getattr(blend, k_), getattr(a, k_), q))
            follow(acts); s['acts'][w] = acts; p['last'] = acts[-1]; p['x'], p['y'], p['turn'] = acts[-1].x, acts[-1].y, acts[-1].turn if do != 'turn' else acts[-1].turn; p['seed'] = ph if go else p['seed'] + T * .01
            p['in_'] = seen and not away
    return shots
def S_arr(st, a, b, t): return st(a, b, t)

# ------------------------------------------------------------------ camera
def camera(s, k, f, aim, cam):
    """Wide for movement, near for speech; the side changes from shot to shot, the line between two people is kept."""
    n = s['frames']; q = f / max(1, n - 1); who = [w for w in s['who'] if w in s['acts']] or s['here']
    if not who: aim(cam, (.4, -4.6, 1.0), (0, 1, .9), 35, 6); return (0, 0, 1.)
    A = [s['acts'][w][f] for w in who]; x = sum(a.x for a in A) / len(A); y = min(a.y for a in A); do = s.get('do')
    if 'say' in s:
        near = s['mood'] in ('sad', 'scared', 'whisper', 'angry') or k % 3 == 2; lens = (112 if near else 82) + 3 * q; side = (-1) ** k * .26 if len(s['here']) == 1 else (-.55 if x > 0 else .55); a = A[0]
        aim(cam, (a.x + side + a.turn * .35, a.y - 3.25, 1.03), (a.x + (0 if near else .05 * side), a.y, .985 if near else .895), lens, 3.2, (a.x, a.y - .14, 1.05)); return (a.x, a.y, 1.)
    if do in ('walk_in', 'run_in', 'walk_away', 'run_away', 'jump', 'turn', 'back'):
        e = s['acts'][who[0]][-1 if not do.endswith('away') else 0]; cx = .72 * x + .28 * e.x; aim(cam, (.35 + .30 * cx, -4.75, .92), (cx, 0, .68), 52, 4, (x, y - .1, 1.)); return (x, y, 1.)
    m = max(1, len(s['here'])); xs = [s['acts'][w][f].x for w in (s['here'] if m > 1 else who)]; cx = sum(xs) / len(xs)
    aim(cam, (cx + (-1) ** k * .30, -3.7, .98), (cx, 0, .84 if m == 1 else .80), (66 if m == 1 else 50) + 3 * q, 3.6, (x, y - .1, 1.)); return (x, y, 1.)

SKY = dict(day=((1.0, 0, -.75), 3.2, 1.35, (1., .93, .82), 30, (1, 1, 1, 1)), morning=((1.15, 0, -.95), 2.8, 1.25, (1., .85, .66), 30, (1, .95, .88, 1)), evening=((1.28, 0, -.95), 3.0, .85, (1., .62, .34), 32, (1, .72, .55, 1)), night=((.80, 0, -.60), 1.7, .55, (.42, .60, 1.), 17, (.13, .24, .55, 1)))

def draw(shots, out, w, h, samples, part, only=None, step=1):
    import bpy, village
    from film import setup, aim, fill
    from malli3d import Malli
    sc, cam = setup(w, h, samples); gpu(sc); village.build(); village.light(); lamp = fill(cam); lamp.data.size = 1.6; lamp.location = (-.7, .55, .6)
    key = lambda q: re.sub(r'[^a-z0-9]', '', q.lower()); body = {}
    for s in shots:
        for q in s['here']:
            if q not in body: body[q] = Malli(key(q))
    todo = [(i, s, f) for i, s in enumerate(shots) for f in range(s['frames']) if f % step == 0]; a, b = part; todo = todo[len(todo) * (a - 1) // b:len(todo) * a // b]
    if only: todo = [x for x in todo if x[1]['start'] + x[2] in only]
    os.makedirs(out + '/frames', exist_ok=True); sky = None
    for i, s, f in todo:
        p = f"{out}/frames/{s['start'] + f:06d}.png"
        if os.path.exists(p) and os.path.getsize(p) > 1000: continue
        t0 = time.time()
        if sky != s['sky']:
            sky = s['sky']; rot, e, wo, col, le, tint = SKY[sky]
            for q in bpy.data.objects:
                if q.type == 'LIGHT' and q.data.type == 'SUN': q.data.energy = e; q.data.angle = .12; q.rotation_euler = rot; q.data.color = col
            sc.world.node_tree.nodes['Background'].inputs[1].default_value = wo; sc.world.node_tree.nodes['tint'].inputs[2].default_value = tint; [m.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].__setattr__('default_value', .06 if sky == 'night' else .8) for m in bpy.data.materials if m.name.startswith('underroof')]; lamp.data.color = (.80, .88, 1.) if sky == 'night' else (1., .93, .84)
        for q, g in body.items():
            on = q in s['acts'] and s['acts'][q][f].seen; g.ob.hide_render = not on
            if on: g.pose(s['acts'][q][f])
        camera(s, i, f, aim, cam); lamp.data.energy = SKY[sky][4] * (cam.data.dof.focus_distance / 3.3) ** 1.2
        sc.render.filepath = p + '.tmp.png'; bpy.ops.render.render(write_still=True); os.replace(p + '.tmp.png', p); print('FRAME', s['start'] + f, round(time.time() - t0, 1), flush=True)

def gpu(sc):
    import bpy
    try:
        pr = bpy.context.preferences.addons['cycles'].preferences
        for k in ('OPTIX', 'CUDA'):
            try: pr.compute_device_type = k; pr.get_devices()
            except Exception: continue
            d = [x for x in pr.devices if x.type == k]
            if d:
                for x in pr.devices: x.use = x.type == k
                sc.cycles.device = 'GPU'; print('GPU', k, [x.name for x in d]); return
    except Exception as e: print('no GPU:', e)

def twice(shots, out):
    for s in shots:
        for f in range(1, s['frames'], 2):
            p, q = (f"{out}/frames/{s['start'] + x:06d}.png" for x in (f - 1, f))
            if os.path.exists(p) and not os.path.exists(q): os.link(p, q)

def join(shots, out, size):
    """Picture, voices and subtitles in one file."""
    total = sum(s['frames'] for s in shots); have = len([f for f in os.listdir(out + '/frames') if f.endswith('.png') and '.tmp' not in f])
    if have < total: print(f'{have} of {total} pictures are there; run again for the rest'); return
    v = [s for s in shots if s.get('voice')]; cmd = ['ffmpeg', '-y', '-v', 'error', '-framerate', str(FPS), '-i', out + '/frames/%06d.png', '-f', 'lavfi', '-t', str(total / FPS), '-i', 'anullsrc=r=48000:cl=stereo']
    for s in v: cmd += ['-i', s['voice']]
    fc = ''.join(f"[{k+2}:a]aresample=48000,adelay={round((s['start'] + 5) / FPS * 1000)}:all=1[v{k}];" for k, s in enumerate(v)); fc += '[1:a]' + ''.join(f'[v{k}]' for k in range(len(v))) + f'amix={len(v)+1}:normalize=0:duration=first,alimiter=limit=.9[a];[0:v]scale=-2:{max(720, size[1])}:flags=lanczos,format=yuv420p[p]'
    subprocess.run(cmd + ['-filter_complex', fc, '-map', '[p]', '-map', '[a]', '-c:v', 'libx264', '-crf', '16', '-preset', 'veryfast', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', out + '/film.mp4'], check=True)
    ts = lambda q: '%02d:%02d:%02d,%03d' % (q // 3600, q // 60 % 60, q % 60, q * 1000 % 1000)
    open(out + '/film.srt', 'w').write('\n'.join(f"{k+1}\n{ts((s['start']+4)/FPS)} --> {ts((s['start']+s['frames']-4)/FPS)}\n{s['say']}\n" for k, s in enumerate(x for x in shots if 'say' in x))); print('FILM', out + '/film.mp4', round(total / FPS, 1), 's')

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('script'); ap.add_argument('out'); ap.add_argument('--voices'); ap.add_argument('--size', default='960x540'); ap.add_argument('--samples', type=int, default=8); ap.add_argument('--plan', action='store_true'); ap.add_argument('--part', default='1/1'); ap.add_argument('--only'); ap.add_argument('--draft', action='store_true', help='small, every second picture: to look at the film before the real one is made'); a = ap.parse_args()
    shots, miss = plan(read_script(open(a.script, encoding='utf8').read()), a.voices); os.makedirs(a.out, exist_ok=True); size = tuple(map(int, a.size.split('x')))
    open(a.out + '/report.txt', 'w').write('\n'.join(miss) or 'Everything in the script can be shown.'); open(a.out + '/shots.json', 'w').write(json.dumps(shots, ensure_ascii=False, indent=1))
    print(len(shots), 'shots,', round(sum(s['frames'] for s in shots) / FPS, 1), 's'); print('\n'.join(miss))
    if a.draft: size, a.samples = (480, 270), 4
    if not a.plan: act_all(shots); draw(shots, a.out, *size, a.samples, tuple(map(int, a.part.split('/'))), a.only and {int(x) for x in a.only.split(',')}, 2 if a.draft else 1); a.draft and twice(shots, a.out); join(shots, a.out, size)
