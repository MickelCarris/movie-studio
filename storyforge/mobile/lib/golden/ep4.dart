// Golden Seed Episode 4 "The Tree World": the new characters (saved once,
// same look and voice in every shot and every later episode).
import 'art.dart';
import 'cast.dart';
import 'cx.dart';
import 'ep2.dart' show ep2Characters;
import 'episode.dart';
import 'scenes.dart';

List<GoldenCharacter> ep4Characters() => [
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
  Shot('p1_01', 'cu', speaker: 'Murugan', line: 'Good morning, madam. Lovely house. Who are you?', ex: {'bg': 'murugan_room', 'expr': 'smile'}),
  Shot('p1_02', 'room_two', speaker: 'Valli', line: 'Your wife. For twenty-two years. Read the chart.', ex: {'act': 'stand'}),
  Shot('a03', 'chart_cu', dur: 1.8),
  Shot('p1_03', 'cu', speaker: 'Murugan', line: '"This is your wife. This is the ladle. Ladle equals pain."', ex: {'bg': 'murugan_room', 'expr': 'surprised', 'look': [0.6, -0.4]}),
  Shot('p1_04', 'room_two', speaker: 'Murugan', line: 'Good morning, sir ladle.', ex: {'act': 'salute'}),
  // SCENE 2 - the square
  Shot('a04', 'crow_wall', dur: 2.4),
  Shot('p1_05', 'cu', speaker: 'Kaakai', line: 'Has anyone seen Malli? Small girl. Braids. Too brave for her own good.', ex: {'bg': 'square', 'wall': 1}),
  Shot('p1_06', 'cu', speaker: 'Murugan', line: 'Malli? Never heard of her. Is she a new vegetable?', ex: {'bg': 'square', 'expr': 'smile'}),
  Shot('p1_07', 'cu', speaker: 'Bala', line: 'I feel like I lost something important.', ex: {'bg': 'square', 'expr': 'worried'}),
  Shot('p1_08', 'cu', speaker: 'Bala', line: 'Not a snack. Then it\'s not important.', ex: {'bg': 'square', 'expr': 'smile'}),
  Shot('p1_09', 'cu', speaker: 'Kaakai', line: 'Brilliant. Our only hope measures life in snacks.', ex: {'bg': 'square', 'wall': 1, 'smug': 1}),
  Shot('p1_10', 'cu', speaker: 'Bala', line: 'I am saving this one. For... someone. I don\'t know who.', ex: {'bg': 'square', 'expr': 'worried'}),
  // SCENE 3 - Kandasamy's shop
  Shot('a05', 'shop_two', dur: 1.8, ex: {'kexpr': 'smug', 'shake': 0}),
  Shot('p1_11', 'shop_two', speaker: 'Young Grandma', line: 'Kandasamy boy! You still owe me ten rupees change!', ex: {'kexpr': 'surprised'}),
  Shot('p1_12', 'cu', speaker: 'Kandasamy', line: 'Boy? Madam, I am sixty years old!', ex: {'bg': 'shop', 'expr': 'surprised'}),
  Shot('p1_13', 'shop_two', speaker: 'Young Grandma', line: 'Sixty years ago you were eight and you cheated me. Pay up.', ex: {'kexpr': 'worried'}),
  Shot('p1_14', 'cu', speaker: 'Young Grandma', line: 'And my receipt went into the tree. Remember that.', ex: {'bg': 'shop', 'expr': 'angry'}),
  // SCENE 4 - the Golden Tree
  Shot('a06', 'walk', dur: 3.0, ex: {'place': 'square', 'who': 'Bala', 'tree': 430}),
  Shot('p1_15', 'knock', speaker: 'Bala', line: 'Hello? Is Malli at home?', ex: {'knock': 1}),
  Shot('p1_16', 'tree_cu', speaker: 'Tree', line: 'Password.'),
  Shot('p1_17', 'knock', speaker: 'Bala', line: 'Vada? Payasam? Sambar? Double vada?', ex: {'leaves': 4}),
  Shot('p1_18', 'cu', speaker: 'Kaakai', line: 'Keep guessing. Soon you will be a bush.', ex: {'bg': 'square', 'smug': 1}),
  // SCENE 5 - Kandasamy and the leaves
  Shot('p1_19', 'cu', speaker: 'Kandasamy', line: 'Even trees should pay interest. One leaf, two leaf...', ex: {'bg': 'square', 'expr': 'smug'}),
  Shot('a07', 'leaf_on', dur: 3.0, ex: {'who': 'Kandasamy', 'place': 'square', 'after': 'dazed'}),
  Shot('p1_20', 'cu', speaker: 'Kandasamy', line: 'One... two... what comes after two? A spoon?', ex: {'bg': 'square', 'expr': 'dazed'}),
  // SCENE 6 - the password
  Shot('p1_21', 'cu', speaker: 'Valli', line: 'What is the password for our cupboard? Tell me now.', ex: {'bg': 'square', 'expr': 'angry'}),
  Shot('p1_22', 'cu', speaker: 'Murugan', line: 'I forgot.', ex: {'bg': 'square', 'expr': 'blank'}),
  Shot('a08', 'door_open', dur: 2.6),
  Shot('p1_23', 'cu', speaker: 'Kaakai', line: 'Finally. His memory loss is useful to the nation.', ex: {'bg': 'square', 'smug': 1}),
  Shot('a09', 'tumble_in', dur: 3.0, ex: {'who': ['Bala', 'Kaakai', 'Murugan', 'Young Grandma']}),
  Shot('p1_24', 'tree_cu', speaker: 'Tree', line: 'Don\'t come in... she is not me.', ex: {'tail': 2.5}),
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
  Shot('p2_07', 'cu', speaker: 'Malli', line: 'Why don\'t you ever blink?', ex: {'bg': 'tree_world', 'expr': 'worried'}),
  Shot('b03', 'echo_game', dur: 2.0, ex: {'turn': 1}),
  // SCENE 9 - pop: Valli's name
  Shot('b04', 'bubble_pop', dur: 2.6, ex: {'label': 'Valli', 'who': 'Malli', 'popAt': 1.5}),
  Shot('p2_08', 'room_two', speaker: 'Murugan', line: 'Valli... my darling!', ex: {'act': 'stand', 'mexpr': 'smile', 'vexpr': 'smile'}),
  Shot('b05', 'room_two', dur: 1.8, ex: {'act': 'drop'}),
  Shot('b06', 'leaf_on', dur: 2.6, ex: {'who': 'Murugan', 'place': 'murugan_room', 'after': 'blank'}),
  Shot('p2_09', 'cu', speaker: 'Murugan', line: 'Madam, who are you?', ex: {'bg': 'murugan_room', 'expr': 'blank'}),
  Shot('b07', 'room_two', dur: 1.6, ex: {'act': 'raise'}),
  // SCENE 10 - Murugan's own bubble
  Shot('b08', 'bubble_pop', dur: 2.4, ex: {'label': '₹400', 'who': 'Murugan', 'popAt': 1.3}),
  Shot('p2_10', 'cu', speaker: 'Murugan', line: 'I remember everything! I owe Kandasamy four hundred rupees!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('b09', 'faint', dur: 2.4),
  // SCENE 11 - the deal
  Shot('b10', 'receipt_cu', dur: 3.2),
  Shot('p2_11', 'cu', speaker: 'Young Grandma', line: 'This is not a receipt. It is my deal with the tree.', ex: {'bg': 'tree_world', 'expr': 'worried'}),
  Shot('p2_12', 'cu', speaker: 'Young Grandma', line: 'For my mother\'s memories, I give the child who looks like me.', ex: {'bg': 'tree_world', 'expr': 'worried'}),
  Shot('p2_13', 'cu', speaker: 'Kaakai', line: 'Then this was never an accident.', ex: {'bg': 'tree_world'}),
  // SCENE 12 - the rescue
  Shot('p2_14', 'cu', speaker: 'Young Grandma', line: 'The door is closing! Everyone out, now!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('p2_15', 'snack_hug', speaker: 'Kaakai', line: 'Bala. Drop the snacks.'),
  Shot('p2_16', 'cu', speaker: 'Bala', line: 'Never.', ex: {'bg': 'tree_world', 'expr': 'smug'}),
  Shot('b11', 'flash', dur: 2.4),
  Shot('p2_17', 'cu', speaker: 'Bala', line: 'Malli! Hold my hand! Run!', ex: {'bg': 'tree_world', 'expr': 'surprised'}),
  Shot('b12', 'run_out', dur: 2.4),
  // SCENE 13 - the celebration
  Shot('p2_18', 'celebrate', speaker: 'Murugan', line: 'Malli is back! Everyone, celebrate!'),
  Shot('b13', 'leaf_on', dur: 2.4, ex: {'who': 'Murugan', 'place': 'square_eve', 'after': 'blank'}),
  Shot('p2_19', 'cu', speaker: 'Murugan', line: 'Wait. Who is Malli?', ex: {'bg': 'square_eve', 'expr': 'blank'}),
  Shot('b14', 'cu', dur: 1.4, ex: {'who': 'Valli', 'bg': 'square_eve', 'expr': 'angry'}),
  Shot('p2_20', 'cu', speaker: 'Kandasamy', line: 'Murugan! You said it yourself. Four hundred rupees!', ex: {'bg': 'square_eve', 'expr': 'angry'}),
  Shot('p2_21', 'cu', speaker: 'Murugan', line: 'Murugan? Who is Murugan?', ex: {'bg': 'square_eve', 'expr': 'blank'}),
  Shot('p2_22', 'cu', speaker: 'Kaakai', line: 'Some people lose memories. He loses debts. Very convenient.', ex: {'bg': 'square_eve', 'wall': 1, 'smug': 1}),
  // SCENE 14 - the snack
  Shot('b15', 'establish', dur: 2.2, ex: {'place': 'malli_night', 'who': <String>[]}),
  Shot('p2_23', 'snack_offer', speaker: 'Bala', line: 'I saved this for you all day. Your favourite!'),
  Shot('p2_24', 'snack_offer', speaker: 'Malli', line: 'What is this?'),
  Shot('b16', 'snack_offer', dur: 1.4, ex: {'freeze': 1}),
  Shot('b17', 'no_shadow', dur: 2.6),
  Shot('b18', 'snack_offer', dur: 2.2, ex: {'freeze': 1, 'gold': 1}),
  // SCENE 15 - the real Malli
  Shot('b19', 'trapped', dur: 3.2),
  Shot('p2_25', 'cu', speaker: 'Kaakai', line: 'That is not our Malli.', ex: {'bg': 'malli_night'}),
  Shot('p2_26', 'cu', speaker: 'Bala', line: 'Then who have I been sharing snacks with all day?', ex: {'bg': 'malli_night', 'expr': 'surprised', 'tail': 2.0}),
];

final _e4s1 = <Map<String, Object>>[
  _amb('a01', 'p1_04', 'birds', 0.5),
  _amb('a04', 'p1_10', 'birds', 0.6), _amb('a04', 'p1_10', 'wind', 0.4, {'amt': 0.06}),
  _amb('a05', 'p1_14', 'birds', 0.25),
  _amb('a06', 'p1_24', 'birds', 0.5), _amb('a06', 'p1_24', 'chimes', 0.2),
  _at('a01', 0, 'chimes', 0.3, d: 2.0),
  _at('p1_04', 0.2, 'click', 0.5),
  _at('a04', 0.2, 'flap', 0.8, d: 1.2, args: {'beats': 5}), _at('a04', 1.4, 'thud', 0.4),
  _every('a05', 0.45, 'step', 0.6, frac: 0.5, args: {'soft': 0.6}),
  _every('a06', 0.42, 'step', 0.6, frac: 0.95, args: {'soft': 0.6}),
  for (final b in const [0.2, 0.65, 1.1]) _at('p1_15', b, 'thud', 0.7),
  for (final b in const [0.7, 1.1, 1.5, 1.9]) _at('p1_17', b, 'rustle', 0.4, d: 0.4),
  _at('a07', 1.6, 'chimes', 0.6, d: 1.4),
  _at('a08', 0, 'riser', 0.6, d: 2.4), _at('a08', 0.4, 'shimmer', 0.6, d: 2.2),
  _at('a09', 0.2, 'whoosh', 0.8, d: 1.2), _at('a09', 1.0, 'whoosh', 0.6, d: 1.0), _at('a09', 2.4, 'hit', 0.5),
];

final _e4s2 = <Map<String, Object>>[
  _amb('b01', 'b04', 'drone', 0.25), _amb('b01', 'b04', 'chimes', 0.25),
  _amb('b08', 'b12', 'drone', 0.25), _amb('b08', 'b12', 'chimes', 0.2),
  _amb('p2_18', 'p2_22', 'crickets', 0.4),
  _amb('b15', 'p2_26', 'crickets', 0.6), _amb('b15', 'p2_26', 'crackle', 0.25),
  _at('b04', 1.5, 'glass', 0.5), _at('b04', 1.5, 'sparkle', 0.6, d: 1.0),
  _at('b05', 0.85, 'click', 0.6), _at('b05', 1.1, 'thud', 0.4),
  _at('b06', 1.6, 'chimes', 0.5, d: 1.2),
  _at('b08', 1.3, 'glass', 0.5), _at('b08', 1.3, 'sparkle', 0.6, d: 1.0),
  _at('b09', 0.9, 'thud', 0.8), _at('b09', 1.2, 'rustle', 0.6, d: 0.8),
  _at('b10', 1.2, 'shimmer', 0.6, d: 2.0),
  _at('b11', 0.9, 'hit', 0.8), _at('b11', 0.9, 'riser', 0.5, d: 1.2),
  _every('b12', 0.25, 'step', 0.6, frac: 0.95),
  _at('b13', 1.6, 'chimes', 0.5, d: 1.2),
  _at('b16', 0.1, 'hit', 0.4), _at('b17', 0, 'drone', 0.5, d: 2.6), _at('b18', 0.5, 'shimmer', 0.6, d: 1.6),
  _at('b19', 0, 'pulse', 0.5, d: 3.2),
];

Episode ep4Part1([CastBook? cast]) => Episode('The Golden Seed - Episode 4 - Part 1', _e4p1, _e4s1, cast: ep4Cast(cast));
Episode ep4Part2([CastBook? cast]) => Episode('The Golden Seed - Episode 4 - Part 2', _e4p2, _e4s2, cast: ep4Cast(cast));
