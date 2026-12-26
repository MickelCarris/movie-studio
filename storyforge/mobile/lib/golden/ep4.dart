// Golden Seed Episode 4 "The Tree World": the new characters (saved once,
// same look and voice in every shot and every later episode).
import 'art.dart';
import 'cast.dart';
import 'cx.dart';
import 'ep2.dart' show ep2Characters;
import 'episode.dart';
import 'scenes.dart';

List<GoldenCharacter> ep4Characters() => [
      GoldenCharacter(
          name: "Malli's Voice", kind: 'voice', enVoice: 'af_sky', enSpeed: 0.9, taVoice: 'Leda',
          taStyle: 'a frightened 9-year-old Tamil girl calling softly from far away, echoing', builtIn: true),
      ...ep2Characters().where((c) => c.name == 'Young Grandma'),
      GoldenCharacter(
          name: 'Valli',
          look: const CharLook(
            body: 'grandma',
            hair: C3(0.07, 0.05, 0.05),
            skin: C3(0.62, 0.42, 0.30),
            skinD: C3(0.49, 0.32, 0.22),
            top: C3(0.16, 0.52, 0.32),
            bottom: C3(0.13, 0.45, 0.28),
            sleeve: C3(0.18, 0.56, 0.35),
            accent: C3(0.85, 0.62, 0.15),
            accent2: C3(0.9, 0.7, 0.2),
            side: (C3(0.18, 0.56, 0.35), C3(0.13, 0.45, 0.28)),
            bindi: true,
            flower: true,
            earrings: true,
          ),
          expr: 'angry',
          enVoice: 'af_bella',
          taVoice: 'Pulcherrima',
          taStyle: 'a sharp, bossy but loving Tamil village wife, comic, quick tongue',
          builtIn: true),
      GoldenCharacter(
          name: 'Kandasamy',
          look: const CharLook(
            body: 'murugan',
            hair: C3(0.30, 0.29, 0.28),
            skin: C3(0.70, 0.50, 0.36),
            skinD: C3(0.55, 0.37, 0.26),
            top: C3(0.50, 0.10, 0.14),
            bottom: C3(0.97, 0.96, 0.92),
            sleeve: C3(0.98, 0.98, 0.96),
            accent: C3(0.88, 0.70, 0.22),
            glassCol: C3(0.80, 0.62, 0.20),
            side: (C3(0.50, 0.10, 0.14), C3(0.97, 0.96, 0.92)),
            hairStyle: 'full',
            glasses: true,
            moustache: true,
            bindi: true,
          ),
          expr: 'smug',
          enVoice: 'am_santa',
          enSpeed: 0.97,
          taVoice: 'Sadachbia',
          taStyle: 'a greedy but funny old Tamil moneylender, nasal and fussy',
          builtIn: true),
    ];

// ---------------- Episode 4 shot lists (directed shot by shot) ----------------

CastBook ep4Cast([CastBook? base]) {
  final b = base ?? CastBook.builtIn();
  final all = [...b.all];
  for (final c in ep4Characters()) {
    if (b.byName(c.name) == null) all.add(c);
  }
  return CastBook(all);
}

Map<String, Object> _amb(String a, String b, String fx, double g, [Map<String, num> args = const {}]) =>
    {'type': 'amb', 'shot': a, 'to': b, 'fx': fx, 'g': g, 'args': args};
Map<String, Object> _at(String s, Object dt, String fx, double g, {Object? d, Map<String, num> args = const {}}) =>
    {'type': 'at', 'shot': s, 'dt': dt, 'fx': fx, 'g': g, 'args': args, if (d != null) 'd': d};
Map<String, Object> _every(String s, double step, String fx, double g,
        {int skip = 1, double off = 0, double frac = 1, Map<String, num> args = const {}}) =>
    {'type': 'every', 'shot': s, 'step': step, 'fx': fx, 'g': g, 'skip': skip, 'off': off, 'frac': frac, 'args': args};

const _e4p1 = <Shot>[
  // SCENE 1 - Murugan's room, morning
  Shot('a01', 'chart_cu', dur: 2.6),
  Shot('a02', 'wake', dur: 2.8, ex: {'who': 'Murugan', 'place': 'murugan_room'}),
  Shot('p1_01', 'cu', speaker: 'Murugan', line: 'Good morning, madam. Lovely house. Who are you?', ex: {'bg': 'murugan_room', 'expr': 'smile', 'turn': 0.45}),
  Shot('p1_02', 'room_two', speaker: 'Valli', line: 'Your wife. For twenty-two years. Read the chart.', ex: {'act': 'stand'}),
  Shot('a03', 'chart_cu', dur: 1.8),
  Shot('p1_03', 'cu', speaker: 'Murugan', line: '"This is your wife. This is the ladle. Ladle equals pain."', ex: {'bg': 'murugan_room', 'expr': 'surprised', 'look': [0.6, -0.4]}),
  Shot('p1_04', 'room_two', speaker: 'Murugan', line: 'Good morning, sir ladle.', ex: {'act': 'salute'}),
  // SCENE 2 - the square
  Shot('a04', 'crow_wall', dur: 2.4),
  Shot('p1_05', 'cu', speaker: 'Kaakai', line: 'Has anyone seen Malli? Small girl. Braids. Too brave for her own good.', ex: {'bg': 'square', 'wall': 1}),
  Shot('p1_06', 'cu', speaker: 'Murugan', line: 'Malli? Never heard of her. Is she a new vegetable?', ex: {'bg': 'square', 'expr': 'smile', 'turn': -0.4}),
  Shot('p1_07', 'cu', speaker: 'Kaakai', line: 'I saw the golden leaves take her last night. Malli is trapped inside the tree.', ex: {'bg': 'square', 'wall': 1}),
  Shot('a05', 'pocket', dur: 2.2),
  Shot('p1_08', 'cu', speaker: 'Bala', line: 'I feel like I lost something important.', ex: {'bg': 'square', 'expr': 'worried', 'look': [0, 0.5]}),
  Shot('p1_09', 'pocket', speaker: 'Bala', line: 'Not a snack. Then it\'s not important.'),
  Shot('p1_10', 'cu', speaker: 'Kaakai', line: 'Brilliant. Our only hope measures life in snacks.', ex: {'bg': 'square', 'wall': 1, 'smug': 1}),
  Shot('p1_11', 'pocket', speaker: 'Bala', line: 'I am saving this murukku. For... someone. I don\'t know who.', ex: {'save': 1}),
  Shot('p1_12', 'cu', speaker: 'Bala', line: 'I don\'t remember any Malli. But a talking crow is never wrong. Let\'s go.', ex: {'bg': 'square', 'expr': 'smile', 'turn': 0.4}),
  // SCENE 3 - Kandasamy's shop
  Shot('a06', 'shop_two', dur: 1.8, ex: {'kexpr': 'smug', 'shake': 0, 'enter': 1}),
  Shot('p1_13', 'shop_two', speaker: 'Young Grandma', line: 'Kandasamy boy! You still owe me ten rupees change!', ex: {'kexpr': 'surprised'}),
  Shot('p1_14', 'cu', speaker: 'Kandasamy', line: 'Boy? Madam, I am sixty years old!', ex: {'bg': 'shop', 'expr': 'surprised', 'turn': -0.45}),
  Shot('p1_15', 'shop_two', speaker: 'Young Grandma', line: 'Sixty years ago you were eight and you cheated me. Pay up.', ex: {'kexpr': 'worried'}),
  Shot('p1_16', 'cu', speaker: 'Young Grandma', line: 'The tree takes whatever we forget. My receipt went in there too.', ex: {'bg': 'shop', 'expr': 'angry', 'turn': 0.45}),
  Shot('a06b', 'cu', dur: 1.2, ex: {'who': 'Kaakai', 'bg': 'shop', 'wall': 1}),
  Shot('p1_17', 'cu', speaker: 'Kaakai', line: 'A girl who looks exactly like you is missing.', ex: {'bg': 'shop', 'wall': 1}),
  Shot('p1_18', 'cu', speaker: 'Young Grandma', line: 'Like me? Then the tree took her. Take me there, now!', ex: {'bg': 'shop', 'expr': 'surprised', 'turn': 0.45}),
  // SCENE 4 - the Golden Tree
  Shot('a07', 'walk', dur: 3.0, ex: {'place': 'square', 'who': 'Bala', 'tree': 430}),
  Shot('p1_19', 'knock', speaker: 'Bala', line: 'Hello? Is... Malli at home? Whoever she is?', ex: {'knock': 1}),
  Shot('p1_20', 'tree_cu', speaker: 'Tree', line: 'Password.'),
  Shot('p1_21', 'knock', speaker: 'Bala', line: 'Vadai? Payasam? Sambar? Double vadai?', ex: {'leaves': 4}),
  Shot('p1_22', 'cu', speaker: 'Kaakai', line: 'Keep guessing. Soon you will be a bush.', ex: {'bg': 'square', 'smug': 1}),
  // SCENE 5 - Kandasamy and the leaves
  Shot('p1_23', 'cu', speaker: 'Kandasamy', line: 'Even trees should pay interest. One leaf, two leaf...', ex: {'bg': 'square', 'expr': 'smug'}),
  Shot('a08', 'leaf_on', dur: 3.0, ex: {'who': 'Kandasamy', 'place': 'square', 'after': 'confused'}),
  Shot('p1_24', 'cu', speaker: 'Kandasamy', line: 'One... two... what comes after two? A spoon?', ex: {'bg': 'square', 'expr': 'confused', 'scratch': 1}),
  // SCENE 6 - the password
  Shot('p1_25', 'cu', speaker: 'Valli', line: 'What is the password for our cupboard? Tell me now.', ex: {'bg': 'square', 'expr': 'angry', 'turn': 0.45}),
  Shot('p1_26', 'cu', speaker: 'Murugan', line: 'I forgot.', ex: {'bg': 'square', 'expr': 'blank', 'turn': -0.4}),
  Shot('a09', 'door_open', dur: 2.6),
  Shot('p1_27', 'cu', speaker: 'Kaakai', line: 'Finally. His memory loss is useful to the nation.', ex: {'bg': 'square', 'smug': 1}),
  Shot('a10', 'tumble_in', dur: 4.4, ex: {'who': ['Bala', 'Kaakai', 'Murugan', 'Young Grandma']}),
  Shot('p1_28', 'door_open', speaker: 'Malli\'s Voice', line: 'Don\'t come in... she is not me.', ex: {'tail': 2.5}),
];

const _e4p2 = <Shot>[
  // SCENE 7 - inside the Tree World
  Shot('b01', 'establish', dur: 3.2, ex: {'place': 'tree_world', 'who': ['Murugan', 'Young Grandma', 'Bala', 'Kaakai'], 'expr': 'surprised'}),
  Shot('p2_01', 'cu', speaker: 'Murugan', line: 'So this is where my slippers go!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('p2_02', 'cu', speaker: 'Young Grandma', line: 'My blue umbrella! I lost it sixty years ago!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('p2_03', 'snack_hug', speaker: 'Bala', line: 'This is heaven. You rescue her. I will guard the snacks.'),
  Shot('p2_04', 'snack_hug', speaker: 'Kaakai', line: 'The snacks are forgotten. Unlike you, sadly.', ex: {'pull': 1}),
  // SCENE 8 - Malli and the copy
  Shot('b02', 'echo_game', dur: 2.0),
  Shot('p2_05', 'echo_game', speaker: 'Malli', line: 'Say what I say!'),
  Shot('p2_06', 'echo_game', speaker: 'Malli', line: 'Say what I say!', ex: {'copy': 1}),
  Shot('p2_07', 'cu', speaker: 'Malli', line: 'Why don\'t you ever blink?', ex: {'bg': 'tree_world', 'expr': 'worried', 'turn': 0.45}),
  Shot('b03', 'echo_game', dur: 2.0, ex: {'turn': 1}),
  // SCENE 9 - pop: Valli's name (Murugan inside, Valli outside at the tree)
  Shot('b04', 'bubble_pop', dur: 2.6, ex: {'label': 'Valli', 'who': 'Malli', 'popAt': 1.5}),
  Shot('p2_08', 'cu', speaker: 'Murugan', line: 'Valli... my darling! I remember you!', ex: {'bg': 'tree_world', 'expr': 'smile'}),
  Shot('b05', 'valli_tree', dur: 1.8, ex: {'act': 'drop'}),
  Shot('p2_09', 'valli_tree', speaker: 'Valli', line: 'He remembers me!', ex: {'act': 'stand'}),
  Shot('b06', 'leaf_on', dur: 2.6, ex: {'who': 'Murugan', 'place': 'tree_world', 'after': 'blank'}),
  Shot('p2_10', 'cu', speaker: 'Murugan', line: 'Valli? Who is Valli?', ex: {'bg': 'tree_world', 'expr': 'confused'}),
  Shot('p2_11', 'valli_tree', speaker: 'Valli', line: 'Wait till you come out.', ex: {'act': 'raise'}),
  // SCENE 10 - Murugan's own bubble
  Shot('b07', 'bubble_pop', dur: 2.4, ex: {'label': '₹400', 'who': 'Murugan', 'popAt': 1.3}),
  Shot('p2_12', 'cu', speaker: 'Murugan', line: 'I remember everything! I owe Kandasamy four hundred rupees!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('p2_13', 'faint', speaker: 'Murugan', line: 'Oh no! Oh no no no!'),
  // SCENE 11 - the deal
  Shot('b09', 'receipt_cu', dur: 3.2),
  Shot('p2_14', 'cu', speaker: 'Young Grandma', line: 'This is not a receipt. It is my deal with the tree.', ex: {'bg': 'tree_world', 'expr': 'worried'}),
  Shot('p2_15', 'cu', speaker: 'Young Grandma', line: 'For my mother\'s memories, I give the child who looks like me.', ex: {'bg': 'tree_world', 'expr': 'worried'}),
  Shot('p2_16', 'cu', speaker: 'Kaakai', line: 'Then this was never an accident.', ex: {'bg': 'tree_world'}),
  Shot('p2_17', 'cu', speaker: 'Young Grandma', line: 'And from the memories it steals, the tree can make a copy.', ex: {'bg': 'tree_world', 'expr': 'worried', 'turn': 0.4}),
  // SCENE 12 - the rescue
  Shot('p2_18', 'cu', speaker: 'Young Grandma', line: 'The door is closing! Everyone out, now!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('p2_19', 'snack_hug', speaker: 'Kaakai', line: 'Bala. Drop the snacks.'),
  Shot('p2_20', 'cu', speaker: 'Bala', line: 'Never.', ex: {'bg': 'tree_world', 'expr': 'smug', 'turn': -0.4}),
  Shot('b10', 'flash', dur: 2.4),
  Shot('p2_21', 'cu', speaker: 'Bala', line: 'Malli! I remember you now! Hold my hand. Come!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('b11', 'run_out', dur: 5.0),
  Shot('p2_22', 'door_close', speaker: 'Malli\'s Voice', line: 'Bala, wait! That is not me!'),
  Shot('b11b', 'door_close', dur: 1.6, ex: {'shut': 1}),
  // SCENE 13 - the celebration (in the square, under the tree)
  Shot('p2_23', 'celebrate', speaker: 'Murugan', line: 'Malli is back! We all remember her! Celebrate!'),
  Shot('b12', 'leaf_on', dur: 2.4, ex: {'who': 'Murugan', 'place': 'square_eve', 'after': 'confused'}),
  Shot('p2_24', 'cu', speaker: 'Murugan', line: 'Wait. Who is Malli?', ex: {'bg': 'square_eve', 'expr': 'confused'}),
  Shot('b13', 'cu', dur: 1.4, ex: {'who': 'Valli', 'bg': 'square_eve', 'expr': 'angry', 'turn': -0.4}),
  Shot('p2_25', 'cu', speaker: 'Kandasamy', line: 'Murugan! You said it yourself. Four hundred rupees!', ex: {'bg': 'square_eve', 'expr': 'angry', 'turn': -0.45}),
  Shot('p2_26', 'cu', speaker: 'Murugan', line: 'Murugan? Who is Murugan?', ex: {'bg': 'square_eve', 'expr': 'confused', 'turn': 0.4}),
  Shot('p2_27', 'cu', speaker: 'Kaakai', line: 'Some people lose memories. He loses debts. Very convenient.', ex: {'bg': 'square_eve', 'wall': 1, 'smug': 1}),
  // SCENE 14 - the murukku
  Shot('b14', 'establish', dur: 2.2, ex: {'place': 'malli_night', 'who': <String>[]}),
  Shot('p2_28', 'snack_offer', speaker: 'Bala', line: 'I saved this murukku for you all day. Your favourite!'),
  Shot('b15', 'snack_offer', dur: 2.0, ex: {'take': 1}),
  Shot('p2_29', 'snack_offer', speaker: 'Malli', line: 'What is this?', ex: {'holding': 1}),
  Shot('b16', 'snack_offer', dur: 1.4, ex: {'holding': 1, 'freeze': 1}),
  Shot('b17', 'no_shadow', dur: 2.6),
  Shot('b18', 'snack_offer', dur: 2.2, ex: {'holding': 1, 'freeze': 1, 'gold': 1}),
  // SCENE 15 - the real Malli
  Shot('b19', 'trapped', dur: 3.2),
  Shot('p2_30', 'cu', speaker: 'Kaakai', line: 'That is not our Malli. They remember the tree\'s copy. Grandma\'s deal still keeps the real one inside.', ex: {'bg': 'malli_night'}),
  Shot('p2_31', 'cu', speaker: 'Bala', line: 'Then who have I been sharing murukku with all day?', ex: {'bg': 'malli_night', 'expr': 'surprised', 'tail': 2.0}),
];

final _e4s1 = <Map<String, Object>>[
  _amb('a01', 'p1_04', 'birds', 0.5),
  _amb('a04', 'p1_12', 'birds', 0.6), _amb('a04', 'p1_12', 'wind', 0.4, {'amt': 0.06}),
  _amb('a06', 'p1_18', 'birds', 0.25),
  _amb('a07', 'p1_28', 'birds', 0.5), _amb('a07', 'p1_28', 'chimes', 0.2),
  _at('a01', 0, 'chimes', 0.3, d: 2.0),
  _at('p1_04', 0.2, 'click', 0.5),
  _at('a04', 0.2, 'flap', 0.8, d: 1.2, args: {'beats': 5}), _at('a04', 1.4, 'thud', 0.4),
  for (final b in const [0.3, 0.5, 0.7, 0.9, 1.1]) _at('a05', b, 'click', 0.25),
  _every('a06', 0.45, 'step', 0.6, frac: 0.8, args: {'soft': 0.6}),
  _at('a06b', 0.1, 'flap', 0.7, d: 0.8, args: {'beats': 3}),
  _every('a07', 0.42, 'step', 0.6, frac: 0.95, args: {'soft': 0.6}),
  for (final b in const [0.2, 0.65, 1.1]) _at('p1_19', b, 'thud', 0.7),
  for (final b in const [0.7, 1.1, 1.5, 1.9]) _at('p1_21', b, 'rustle', 0.4, d: 0.4),
  _at('a08', 1.6, 'chimes', 0.6, d: 1.4),
  _at('a09', 0, 'riser', 0.6, d: 2.4), _at('a09', 0.4, 'shimmer', 0.6, d: 2.2),
  _at('a10', 0.2, 'whoosh', 0.8, d: 1.2), _at('a10', 1.2, 'whoosh', 0.6, d: 1.0), _at('a10', 2.2, 'whoosh', 0.6, d: 1.0), _at('a10', 3.2, 'whoosh', 0.6, d: 1.0),
];

final _e4s2 = <Map<String, Object>>[
  _amb('b01', 'b04', 'drone', 0.25), _amb('b01', 'b04', 'chimes', 0.25),
  _amb('b07', 'b11', 'drone', 0.25), _amb('b07', 'b11', 'chimes', 0.2),
  _amb('b05', 'p2_11', 'birds', 0.4),
  _amb('p2_22', 'p2_26', 'crickets', 0.4),
  _amb('b14', 'p2_30', 'crickets', 0.6), _amb('b14', 'p2_30', 'crackle', 0.25),
  _at('b04', 1.5, 'glass', 0.5), _at('b04', 1.5, 'sparkle', 0.6, d: 1.0),
  _at('b05', 0.65, 'click', 0.6), _at('b05', 0.95, 'thud', 0.4),
  _at('b06', 1.6, 'chimes', 0.5, d: 1.2),
  _at('b07', 1.3, 'glass', 0.5), _at('b07', 1.3, 'sparkle', 0.6, d: 1.0),
  _at('p2_13', 0.9, 'thud', 0.8), _at('p2_13', 1.2, 'rustle', 0.6, d: 0.8),
  _at('b09', 1.2, 'shimmer', 0.6, d: 2.0),
  _at('b10', 0.9, 'hit', 0.8), _at('b10', 0.9, 'riser', 0.5, d: 1.2),
  _every('b11', 0.45, 'step', 0.6, frac: 0.95, args: {'soft': 0.6}),
  _at('b12', 1.6, 'chimes', 0.5, d: 1.2),
  _at('b16', 0.1, 'hit', 0.4), _at('b17', 0, 'drone', 0.5, d: 2.6), _at('b18', 0.5, 'shimmer', 0.6, d: 1.6),
  _at('b19', 0, 'pulse', 0.5, d: 3.2),
];

Episode ep4Part1([CastBook? cast]) => Episode('The Golden Seed - Episode 4 - Part 1', _e4p1, _e4s1, cast: ep4Cast(cast));
Episode ep4Part2([CastBook? cast]) => Episode('The Golden Seed - Episode 4 - Part 2', _e4p2, _e4s2, cast: ep4Cast(cast));
