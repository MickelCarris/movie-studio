# Builds the Episode 4 shot lists in ep4.dart from lines_en.json. Talking shots are
# matched to their line by the start of the text, so new or removed lines never
# leave a shot with the wrong id.
import json, re, sys
L = json.load(open('/home/claude/ep4/lines_en.json'))
def find(prefix):
    m = [l for l in L if l['text'].startswith(prefix)]
    assert len(m) == 1, (prefix, m)
    return m[0]
def ex_str(e):
    return ', '.join(f"'{k}': {v}" for k, v in e.items())
def T(prefix, kind, **e):
    l = find(prefix); t = l['text'].replace("'", "\\'"); sp = l['sp'].replace("'", "\\'")
    return f"  Shot('{l['id']}', '{kind}', speaker: '{sp}', line: '{t}'" + (f", ex: {{{ex_str(e)}}}" if e else "") + "),"
def TI(id, kind, **e):
    l = [x for x in L if x['id'] == id][0]; t = l['text'].replace("'", "\\'"); sp = l['sp'].replace("'", "\\'")
    return f"  Shot('{id}', '{kind}', speaker: '{sp}', line: '{t}'" + (f", ex: {{{ex_str(e)}}}" if e else "") + "),"
def S(id, kind, dur, **e):
    return f"  Shot('{id}', '{kind}', dur: {dur}" + (f", ex: {{{ex_str(e)}}}" if e else "") + "),"
q = lambda s: f"'{s}'"
p1 = [
"  // SCENE 1 - Murugan's room, morning",
S('a01', 'chart_cu', 2.6),
S('a02', 'wake', 2.8, who=q('Murugan'), place=q('murugan_room')),
T('Good morning, madam', 'cu', bg=q('murugan_room'), expr=q('smile'), turn=0.45),
T('Your wife', 'room_two', act=q('stand')),
S('a03', 'chart_cu', 1.8),
T('"This is your wife', 'cu', bg=q('murugan_room'), expr=q('surprised'), look='[0.6, -0.4]'),
T('Good morning, sir ladle', 'room_two', act=q('salute')),
"  // SCENE 2 - the square",
S('a04', 'crow_wall', 2.4),
T('Has anyone seen Malli', 'cu', bg=q('square'), wall=1),
T('Malli? Never heard', 'cu', bg=q('square'), expr=q('smile'), turn=-0.4),
T('I saw the golden leaves', 'cu', bg=q('square'), wall=1),
S('a05', 'pocket', 2.2),
T('I feel like I lost', 'cu', bg=q('square'), expr=q('worried'), look='[0, 0.5]'),
T('Not a snack', 'pocket'),
T('Brilliant. Our only hope', 'cu', bg=q('square'), wall=1, smug=1),
T('I am saving this murukku', 'pocket', save=1),
T("I don't remember any Malli", 'cu', bg=q('square'), expr=q('smile'), turn=0.4),
"  // SCENE 3 - Kandasamy's shop",
S('a06', 'shop_two', 1.8, kexpr=q('smug'), shake=0, enter=1),
T('Kandasamy boy', 'shop_two', kexpr=q('surprised')),
T('Boy? Madam', 'cu', bg=q('shop'), expr=q('surprised'), turn=-0.45),
T('Sixty years ago', 'shop_two', kexpr=q('worried')),
T('The tree takes whatever', 'cu', bg=q('shop'), expr=q('angry'), turn=0.45),
S('a06b', 'cu', 1.2, who=q('Kaakai'), bg=q('shop'), wall=1),
T('A girl who looks exactly', 'cu', bg=q('shop'), wall=1),
T('Like me?', 'cu', bg=q('shop'), expr=q('surprised'), turn=0.45),
"  // SCENE 4 - the Golden Tree",
S('a07', 'walk', 3.0, place=q('square'), who=q('Bala'), tree=430),
T('Hello? Is', 'knock', knock=1),
T('Password', 'tree_cu'),
T('Vadai?', 'knock', leaves=4),
T('Keep guessing', 'cu', bg=q('square'), smug=1),
"  // SCENE 5 - Kandasamy and the leaves",
T('Even trees should', 'cu', bg=q('square'), expr=q('smug')),
S('a08', 'leaf_on', 3.0, who=q('Kandasamy'), place=q('square'), after=q('confused')),
T('One... two...', 'cu', bg=q('square'), expr=q('confused'), scratch=1),
"  // SCENE 6 - the password",
T('What is the password', 'cu', bg=q('square'), expr=q('angry'), turn=0.45),
T('I forgot', 'cu', bg=q('square'), expr=q('blank'), turn=-0.4),
S('a09', 'door_open', 2.6),
T('Finally. His memory', 'cu', bg=q('square'), smug=1),
S('a10', 'tumble_in', 4.4, who="['Bala', 'Kaakai', 'Murugan', 'Young Grandma']"),
T("Don't come in", 'door_open', tail=2.5),
]
p2 = [
"  // SCENE 7 - inside the Tree World",
S('b01', 'establish', 3.2, place=q('tree_world'), who="['Murugan', 'Young Grandma', 'Bala', 'Kaakai']", expr=q('surprised')),
T('So this is where', 'cu', bg=q('tree_world'), expr=q('surprised')),
T('My blue umbrella', 'cu', bg=q('tree_world'), expr=q('surprised')),
T('This is heaven', 'snack_hug'),
T('The snacks are forgotten', 'snack_hug', pull=1),
"  // SCENE 8 - Malli and the copy",
S('b02', 'echo_game', 2.0),
TI('p2_05', 'echo_game'),
TI('p2_06', 'echo_game', copy=1),
T("Why don't you ever blink", 'cu', bg=q('tree_world'), expr=q('worried'), turn=0.45),
S('b03', 'echo_game', 2.0, turn=1),
"  // SCENE 9 - pop: Valli's name (Murugan inside, Valli outside at the tree)",
S('b04', 'bubble_pop', 2.6, label=q('Valli'), who=q('Malli'), popAt=1.5),
T('Valli... my darling', 'cu', bg=q('tree_world'), expr=q('smile')),
S('b05', 'valli_tree', 1.8, act=q('drop')),
T('He remembers me', 'valli_tree', act=q('stand')),
S('b06', 'leaf_on', 2.6, who=q('Murugan'), place=q('tree_world'), after=q('blank')),
T('Valli? Who is Valli', 'cu', bg=q('tree_world'), expr=q('confused')),
T('Wait till you come out', 'valli_tree', act=q('raise')),
"  // SCENE 10 - Murugan's own bubble",
S('b07', 'bubble_pop', 2.4, label="'₹400'", who=q('Murugan'), popAt=1.3),
T('I remember everything', 'cu', bg=q('tree_world'), expr=q('surprised')),
T('Oh no! Oh no no no', 'faint'),
"  // SCENE 11 - the deal",
S('b09', 'receipt_cu', 3.2),
T('This is not a receipt', 'cu', bg=q('tree_world'), expr=q('worried')),
T("For my mother's memories", 'cu', bg=q('tree_world'), expr=q('worried')),
T('Then this was never', 'cu', bg=q('tree_world')),
T('And from the memories', 'cu', bg=q('tree_world'), expr=q('worried'), turn=0.4),
"  // SCENE 12 - the rescue",
T('The door is closing', 'cu', bg=q('tree_world'), expr=q('surprised')),
T('Bala. Drop the snacks', 'snack_hug'),
T('Never.', 'cu', bg=q('tree_world'), expr=q('smug'), turn=-0.4),
S('b10', 'flash', 2.4),
T('Malli! I remember you', 'cu', bg=q('tree_world'), expr=q('surprised')),
S('b11', 'run_out', 5.0),
T('Bala, wait!', 'door_close'),
S('b11b', 'door_close', 1.6, shut=1),
"  // SCENE 13 - the celebration (in the square, under the tree)",
T('Malli is back', 'celebrate'),
S('b12', 'leaf_on', 2.4, who=q('Murugan'), place=q('square_eve'), after=q('confused')),
T('Wait. Who is Malli', 'cu', bg=q('square_eve'), expr=q('confused')),
S('b13', 'cu', 1.4, who=q('Valli'), bg=q('square_eve'), expr=q('angry'), turn=-0.4),
T('Murugan! You said', 'cu', bg=q('square_eve'), expr=q('angry'), turn=-0.45),
T('Murugan? Who is', 'cu', bg=q('square_eve'), expr=q('confused'), turn=0.4),
T('Some people lose', 'cu', bg=q('square_eve'), wall=1, smug=1),
"  // SCENE 14 - the murukku",
S('b14', 'establish', 2.2, place=q('malli_night'), who='<String>[]'),
T('I saved this murukku', 'snack_offer'),
S('b15', 'snack_offer', 2.0, take=1),
T('What is this', 'snack_offer', holding=1),
S('b16', 'snack_offer', 1.4, holding=1, freeze=1),
S('b17', 'no_shadow', 2.6),
S('b18', 'snack_offer', 2.2, holding=1, freeze=1, gold=1),
"  // SCENE 15 - the real Malli",
S('b19', 'trapped', 3.2),
T('That is not our Malli', 'cu', bg=q('malli_night')),
T('Then who have I', 'cu', bg=q('malli_night'), expr=q('surprised'), tail=2.0),
]

used = {re.search(r"Shot\('([^']+)'", x).group(1) for x in p1 + p2 if x and x.startswith('  Shot(')}
missing = [l['id'] for l in L if l['id'] not in used]
assert not missing, ('lines without a shot', missing)
path = '/home/claude/rel/storyforge/mobile/lib/golden/ep4.dart'
src = open(path).read()
a = src.index('const _e4p1 = <Shot>['); b = src.index('final _e4s1')
src = src[:a] + 'const _e4p1 = <Shot>[\n' + '\n'.join(p1) + '\n];\n\nconst _e4p2 = <Shot>[\n' + '\n'.join(p2) + '\n];\n\n' + src[b:]
open(path, 'w').write(src)
print('ok', len(p1), len(p2))
