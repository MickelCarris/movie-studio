// Golden Seed Stories, Episode 2 "The Deal": shot lists and sound plans,
// directed shot by shot (like Episode 1). New characters: Young Grandma
// (Grandma at 9: looks just like Malli, red ribbons, faded green clothes)
// and Amma (Young Grandma's mother).
import 'art.dart';
import 'cast.dart';
import 'cx.dart';
import 'episode.dart';
import 'scenes.dart';

/// Episode 2's extra characters (added to the cast for this episode).
List<GoldenCharacter> ep2Characters() => [
      GoldenCharacter(
          name: 'Young Grandma',
          look: const CharLook(
            body: 'malli',
            top: C3(0.62, 0.72, 0.45),
            bottom: C3(0.5, 0.62, 0.38),
            sleeve: C3(0.5, 0.62, 0.38),
            accent: C3(0.65, 0.2, 0.15),
            accent2: C3(0.85, 0.15, 0.15),
            side: (C3(0.58, 0.68, 0.42), C3(0.5, 0.62, 0.38)),
            bindi: true,
          ),
          expr: 'surprised',
          enVoice: 'af_nicole',
          enSpeed: 1.0,
          taVoice: 'Kore',
          taStyle: 'a brave 9-year-old Tamil girl from long ago, soft and sad',
          builtIn: true),
      GoldenCharacter(
          name: 'Amma',
          look: const CharLook(
            body: 'grandma',
            hair: C3(0.08, 0.06, 0.06),
            top: C3(0.15, 0.3, 0.55),
            bottom: C3(0.15, 0.3, 0.55),
            sleeve: C3(0.2, 0.38, 0.62),
            accent: C3(0.2, 0.38, 0.62),
            accent2: C3(0.85, 0.65, 0.2),
            side: (C3(0.2, 0.38, 0.62), C3(0.15, 0.3, 0.55)),
            bindi: true,
            earrings: true,
          ),
          expr: 'smile',
          enVoice: 'af_heart',
          taVoice: 'Aoede',
          taStyle: 'a warm young mother',
          builtIn: true),
    ];

CastBook ep2Cast([CastBook? base]) {
  final b = base ?? CastBook.builtIn();
  final all = [...b.all];
  for (final c in ep2Characters()) {
    if (b.byName(c.name) == null) all.add(c);
  }
  return CastBook(all);
}

const _mg = 'MURUGAN';

const _p1 = <Shot>[
  // SCENE 1 - Midnight. The square, the golden tree glowing, fog.
  Shot('e01', 'walk', dur: 4.6, ex: {'place': 'square_eve', 'who': 'Grandma', 'lamp': 1, 'tree': 450}),
  Shot('e02', 'lamp_cu', dur: 3.0),
  Shot('e03', 'cu', speaker: 'Grandma', line: 'Sixty years... and you came back.', ex: {'bg': 'square_eve', 'expr': 'worried'}),
  Shot('e04', 'tree_cu', speaker: 'Tree', line: 'You promised.', ex: {'eve': 1}),
  Shot('e05', 'cu', speaker: 'Grandma', line: 'Not her. Please. Not my Malli.', ex: {'bg': 'square_eve', 'expr': 'worried', 'tear': 1}),
  Shot('e06', 'tree_eye', dur: 5.2),
  // SCENE 2 - Morning. Malli's bedroom.
  Shot('e07', 'wake', dur: 3.6, ex: {'who': 'Malli', 'place': 'bedroom_day'}),
  Shot('e08', 'window_peek', dur: 2.6, ex: {'who': 'Bala', 'munch': 1, 'place': 'bedroom_day'}),
  Shot('e09', 'window_peek', speaker: 'Bala', line: 'Malli! I remembered my favourite snack! Banana chips! I wrote it on my hand.', ex: {'who': 'Bala', 'place': 'bedroom_day', 'showhand': 1}),
  Shot('e09b', 'palm_cu', dur: 2.4, ex: {'who': 'Bala', 'text': 'BANANNA', 'place': 'bedroom_day'}),
  Shot('e10', 'cu', speaker: 'Malli', line: 'Bala... that says "bananna".', ex: {'bg': 'bedroom_day', 'expr': 'smile'}),
  Shot('e11', 'window_peek', speaker: 'Bala', line: 'The leaves can take my memory. Not my spelling.', ex: {'who': 'Bala', 'place': 'bedroom_day'}),
  Shot('e12', 'mat_empty', dur: 3.4),
  Shot('e13', 'cu', speaker: 'Malli', line: 'Grandma never leaves before sunrise.', ex: {'bg': 'bedroom_day', 'expr': 'worried'}),
  // SCENE 3 - Morning. The square, golden leaves drifting down.
  Shot('e14', 'square_leaves', dur: 3.4),
  Shot('e15', 'walk', dur: 3.6, ex: {'place': 'square', 'who': 'Murugan'}),
  Shot('e16', 'cu', speaker: 'Murugan', line: 'I wrote my name on my shirt. Now I can never forget. Very smart.', ex: {'bg': 'square', 'expr': 'smile', 'shirt': _mg}),
  Shot('e17', 'cu', dur: 2.2, ex: {'who': 'Murugan', 'bg': 'square', 'expr': 'worried', 'shirt': _mg, 'look': [0, 0.9]}),
  Shot('e18', 'cu', speaker: 'Murugan', line: 'Who wrote on my shirt?', ex: {'bg': 'square', 'expr': 'angry', 'shirt': _mg}),
  Shot('e18b', 'cu', speaker: 'Bala', line: 'You did, sir. It says Murugan.', ex: {'bg': 'square', 'expr': 'smile'}),
  Shot('e18c', 'cu', speaker: 'Murugan', line: 'Murugan? What a lovely name. I will keep it.', ex: {'bg': 'square', 'expr': 'smile', 'shirt': _mg}),
  Shot('e19', 'crow_wall', dur: 2.8),
  Shot('e19b', 'cu', speaker: 'Kaakai', line: 'This village is doomed.', ex: {'bg': 'square', 'wall': 1}),
  Shot('e20', 'cu', speaker: 'Kaakai', line: 'Every night the leaves collect what people forget. Then the lights go up. To them.', ex: {'bg': 'square', 'wall': 1}),
  Shot('e21', 'cu', speaker: 'Malli', line: 'To who?', ex: {'bg': 'square', 'expr': 'surprised'}),
  Shot('e22', 'cu', speaker: 'Kaakai', line: 'The star-gardeners. Every sixty years they come back for their harvest.', ex: {'bg': 'square', 'wall': 1}),
  Shot('e23', 'cu', speaker: 'Bala', line: 'Harvest of what? Mangoes?', ex: {'bg': 'square', 'expr': 'smile'}),
  Shot('e24', 'cu', speaker: 'Kaakai', line: 'Memories. And one child.', ex: {'bg': 'square', 'wall': 1}),
  Shot('e25', 'cu', dur: 2.4, ex: {'who': 'Bala', 'bg': 'square', 'expr': 'worried'}),
  Shot('e25b', 'cu', speaker: 'Bala', line: 'I am writing a note on my hand. So they never take me.', ex: {'bg': 'square', 'expr': 'worried'}),
  Shot('e25c', 'palm_cu', dur: 2.6, ex: {'who': 'Bala', 'text': 'DONT GET HARVESTD', 'place': 'square'}),
  Shot('e25d', 'cu', speaker: 'Kaakai', line: 'Spell it right this time.', ex: {'bg': 'square', 'wall': 1}),
  // SCENE 4 - Day. Grandma's kitchen.
  Shot('e26', 'kitchen_stir', dur: 3.4, ex: {'day': 1, 'calm': 1}),
  Shot('e27', 'cu', speaker: 'Malli', line: 'Grandma, where were you last night?', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('e28', 'cu', speaker: 'Grandma', line: 'Sleeping, child. Where else?', ex: {'bg': 'kitchen_day', 'expr': 'smile'}),
  Shot('e29', 'sandals_cu', dur: 2.8, ex: {'who': 'Grandma'}),
  Shot('e30', 'cu', speaker: 'Malli', line: "Then why is the tree's dust on your sandals?", ex: {'bg': 'kitchen_day', 'expr': 'surprised'}),
  Shot('e31', 'pot_cu', dur: 2.6),
  Shot('e32', 'cu', speaker: 'Grandma', line: 'Some doors should stay closed, Malli.', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('e33', 'trunk_open', dur: 3.2),
  Shot('e34', 'musicbox_cu', dur: 2.4, ex: {'state': 'closed'}),
  Shot('e34b', 'cu', speaker: 'Malli', line: "Grandma... the tree's eye is carved on this box.", ex: {'bg': 'kitchen_day', 'expr': 'surprised'}),
  Shot('e34c', 'cu', speaker: 'Grandma', line: "I don't remember carving that. But my hands do.", ex: {'bg': 'kitchen_day', 'expr': 'worried', 'look': [0, 0.9]}),
  Shot('e35', 'musicbox_cu', dur: 3.2, ex: {'state': 'turn'}),
  Shot('e36', 'cu', dur: 3.0, ex: {'who': 'Grandma', 'bg': 'kitchen_day', 'expr': 'surprised', 'tear': 1}),
  Shot('e37', 'cu', speaker: 'Grandma', line: "That song... my mother's song.", ex: {'bg': 'kitchen_day', 'expr': 'worried', 'tear': 1}),
  Shot('e38', 'cu', speaker: 'Malli', line: 'Grandma, who is the girl in the photo?', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('e39', 'photo_full', dur: 3.0),
  Shot('e40', 'cu', speaker: 'Grandma', line: 'The girl in the photo... is me.', ex: {'bg': 'kitchen_day', 'expr': 'surprised', 'tail': 2.5}),
];

const _p2 = <Shot>[
  // SCENE 5 - Sixty years ago. The forest edge at sunset (old-photo look).
  Shot('f01', 'forest_walk', dur: 3.4, ex: {'who': 'Young Grandma', 'run': 1, 'old': 1}),
  Shot('f02', 'establish', speaker: 'Narrator', line: 'Sixty years ago, another little girl found another golden seed.', ex: {'place': 'forest', 'who': ['Young Grandma'], 'old': 1}),
  Shot('f03', 'forest_kneel', dur: 3.0, ex: {'who': 'Young Grandma', 'old': 1}),
  Shot('f04', 'crow_land', dur: 2.6, ex: {'young': 1, 'old': 1}),
  Shot('f05', 'cu', speaker: 'Kaakai', line: 'Put it back, little girl.', ex: {'bg': 'forest', 'young': 1, 'old': 1}),
  Shot('f06', 'cu', speaker: 'Young Grandma', line: "Crows can't talk!", ex: {'bg': 'forest', 'expr': 'surprised', 'old': 1}),
  Shot('f07', 'cu', speaker: 'Kaakai', line: 'Why does every girl in this family say that?', ex: {'bg': 'forest', 'young': 1, 'old': 1}),
  // SCENE 6 - Sixty years ago. Night, a small golden tree in a courtyard.
  Shot('f07b', 'two_shot', speaker: 'Narrator', line: 'Every night, her mother sang her to sleep with the same little song.', ex: {'who': ['Amma', 'Young Grandma'], 'hold': 1, 'place': 'lane', 'expr': 'smile', 'expr2': 'smile', 'old': 1}),
  Shot('f07c', 'cu', speaker: 'Amma', line: 'Sleep, my little star. Amma is right here.', ex: {'bg': 'lane', 'expr': 'smile', 'old': 1}),
  Shot('f08', 'leaf_on', dur: 3.6, ex: {'who': 'Amma', 'place': 'lane', 'after': 'blank', 'old': 1}),
  Shot('f09', 'cu', dur: 2.4, ex: {'who': 'Amma', 'bg': 'lane', 'expr': 'blank', 'old': 1}),
  Shot('f10', 'cu', speaker: 'Young Grandma', line: "Amma, it's me. Don't you know me?", ex: {'bg': 'lane', 'expr': 'worried', 'tear': 1, 'old': 1}),
  Shot('f10b', 'cu', speaker: 'Amma', line: 'Who are you, child? Go home. Your mother must be worried.', ex: {'bg': 'lane', 'expr': 'blank', 'old': 1}),
  Shot('f10c', 'cu', dur: 2.8, ex: {'who': 'Young Grandma', 'bg': 'lane', 'expr': 'worried', 'tear': 1, 'look': [0, 0.9], 'old': 1}),
  Shot('f10d', 'musicbox_cu', dur: 3.0, ex: {'state': 'play', 'old': 1}),
  Shot('f10e', 'cu', speaker: 'Amma', line: "What a sad little song. I've never heard it before.", ex: {'bg': 'lane', 'expr': 'blank', 'old': 1}),
  Shot('f11', 'kneel_tree', dur: 3.2, ex: {'who': 'Young Grandma', 'old': 1}),
  Shot('f12', 'cu', speaker: 'Young Grandma', line: "Give my mother's memories back. Please!", ex: {'bg': 'lane', 'expr': 'worried', 'tear': 1, 'old': 1}),
  Shot('f13', 'tree_cu', speaker: 'Tree', line: 'One memory for another. In sixty years, I will take a child of your blood.', ex: {'eve': 1, 'old': 1}),
  Shot('f14', 'cu', speaker: 'Young Grandma', line: 'Yes! Anything!', ex: {'bg': 'lane', 'expr': 'surprised', 'old': 1}),
  Shot('f15', 'kneel_tree', dur: 2.6, ex: {'who': 'Young Grandma', 'light': 1, 'old': 1}),
  Shot('f16', 'cu', dur: 3.0, ex: {'who': 'Amma', 'bg': 'lane', 'expr': 'smile', 'eyeglow': 1, 'old': 1}),
  Shot('f16b', 'cu', speaker: 'Amma', line: 'My little star! Why are you crying?', ex: {'bg': 'lane', 'expr': 'smile', 'old': 1}),
  Shot('f16c', 'two_shot', dur: 3.2, ex: {'who': ['Amma', 'Young Grandma'], 'hold': 1, 'place': 'lane', 'expr': 'smile', 'expr2': 'smile', 'old': 1}),
  Shot('f17', 'cu', speaker: 'Young Grandma', line: 'And tree... make me forget I ever said yes.', ex: {'bg': 'lane', 'expr': 'worried', 'old': 1}),
  Shot('f18', 'leaf_on', dur: 3.6, ex: {'who': 'Young Grandma', 'place': 'lane', 'after': 'blank', 'old': 1}),
  // SCENE 7 - Day. Grandma's kitchen, the music box still playing.
  Shot('f19', 'musicbox_cu', dur: 3.2, ex: {'state': 'stop'}),
  Shot('f20', 'cu', speaker: 'Grandma', line: 'I traded you, Malli. Before you were even born.', ex: {'bg': 'kitchen_day', 'expr': 'worried', 'tear': 1}),
  Shot('f21', 'cu', speaker: 'Malli', line: "A child of your blood... that's me.", ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('f22', 'cu', speaker: 'Grandma', line: 'I asked it to take that memory, so I would never be afraid. And now I remember everything.', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('f23', 'two_shot', dur: 3.2, ex: {'who': ['Grandma', 'Malli'], 'hold': 1, 'place': 'kitchen_day'}),
  Shot('f24', 'cu', speaker: 'Grandma', line: "I won't let it take you. Not while I breathe.", ex: {'bg': 'kitchen_day', 'expr': 'angry'}),
  // SCENE 8 - Evening. The square, purple sky, the tree glowing.
  Shot('f25', 'establish', dur: 3.6, ex: {'place': 'square_eve', 'who': ['Malli', 'Bala', 'Kaakai'], 'tree': 430, 'expr': 'worried'}),
  Shot('f26', 'cu', speaker: 'Bala', line: 'Plan. We cut it down. With... my pencil sharpener.', ex: {'bg': 'square_eve', 'expr': 'smile'}),
  Shot('f27', 'cu', speaker: 'Kaakai', line: 'Brilliant. The aliens are shaking.', ex: {'bg': 'square_eve', 'wall': 1}),
  Shot('f28', 'cu', speaker: 'Malli', line: 'If the seed started this, maybe the seed can end it.', ex: {'bg': 'square_eve', 'expr': 'smile'}),
  Shot('f29', 'walk', dur: 2.8, ex: {'place': 'square_eve', 'who': 'Murugan', 'run': 1}),
  Shot('f30', 'cu', speaker: 'Murugan', line: "I don't know my name. But I remember one thing! The harvest is on full moon night.", ex: {'bg': 'square_eve', 'expr': 'surprised', 'shirt': _mg}),
  Shot('f31', 'calendar_cu', dur: 3.0),
  Shot('f32', 'cu', speaker: 'Murugan', line: 'Which is... tomorrow.', ex: {'bg': 'square_eve', 'expr': 'worried', 'shirt': _mg}),
  Shot('f32b', 'cu', speaker: 'Bala', line: "Then I'm eating all my snacks tonight. Just in case.", ex: {'bg': 'square_eve', 'expr': 'worried'}),
  Shot('f32c', 'cu', speaker: 'Kaakai', line: 'Finally. A plan that works.', ex: {'bg': 'square_eve', 'wall': 1}),
  // SCENE 9 - Night. The square, full of rising golden lights.
  Shot('f33', 'lights_rise', dur: 3.6),
  Shot('f34', 'sky_eye', dur: 4.2),
  Shot('f35', 'fruit_cu', dur: 3.4),
  Shot('f36', 'walk', dur: 3.2, ex: {'place': 'square_eve', 'who': 'Malli', 'tree': 480}),
  Shot('f37', 'reflection_cu', dur: 4.2, ex: {'who': 'Malli'}),
  Shot('f38', 'tree_cu', speaker: 'Tree', line: 'Tomorrow, Malli.', ex: {'eve': 1}),
  Shot('f39', 'reflection_cu', dur: 3.6, ex: {'who': 'Malli', 'wink': 1}),
];

Map<String, Object> _amb(String a, String b, String fx, double g, [Map<String, num> args = const {}]) =>
    {'type': 'amb', 'shot': a, 'to': b, 'fx': fx, 'g': g, 'args': args};
Map<String, Object> _at(String s, Object dt, String fx, double g, {Object? d, Map<String, num> args = const {}}) =>
    {'type': 'at', 'shot': s, 'dt': dt, 'fx': fx, 'g': g, 'args': args, if (d != null) 'd': d};
Map<String, Object> _every(String s, double step, String fx, double g,
        {int skip = 1, double off = 0, double frac = 1, Map<String, num> args = const {}}) =>
    {'type': 'every', 'shot': s, 'step': step, 'fx': fx, 'g': g, 'skip': skip, 'off': off, 'frac': frac, 'args': args};
Map<String, Object> _cue(String a, String b, List<(String, double, Map<String, num>)> layers) => {
      'type': 'cue',
      'shot': a,
      'to': b,
      'layers': [for (final (fx, g, args) in layers) {'fx': fx, 'g': g, 'args': args}],
    };
Map<String, Object> _hit(String s, Object dt, double g) => {'type': 'hit', 'shot': s, 'dt': dt, 'g': g};
Map<String, Object> _riser(String s, Object dt, double d, double g) =>
    {'type': 'riser', 'shot': s, 'dt': dt, 'd': d, 'g': g};

final _s1 = <Map<String, Object>>[
  // ambience
  _amb('e01', 'e06', 'crickets', 0.8), _amb('e01', 'e06', 'wind', 0.6, {'amt': 0.08}),
  _amb('e07', 'e13', 'birds', 0.8),
  _amb('e14', 'e25', 'birds', 0.6), _amb('e14', 'e25', 'wind', 0.5, {'amt': 0.07}), _amb('e14', 'e25', 'chimes', 0.2),
  _amb('e26', 'e40', 'crackle', 0.45), _amb('e26', 'e40', 'birds', 0.2),
  // scene 1
  _every('e01', 0.55, 'step', 0.5, frac: 0.95, args: {'soft': 0.5}), _every('e01', 1.1, 'click', 0.35, frac: 0.95, off: 0.1),
  _at('e02', 0, 'chimes', 0.8, d: 3.0), _at('e02', 0, 'hum', 0.4, d: 3.0, args: {'f': 46}),
  _at('e04', 0, 'hum', 0.7, d: 'd', args: {'f': 42}),
  _at('e06', 0.6, 'creak', 1.0, d: 1.6), _at('e06', 0.8, 'rumble', 0.9, d: 3.0),
  // scene 2
  _at('e08', 0.1, 'whoosh', 0.3, d: 0.5), for (final b in const [1.0, 1.6, 2.2]) _at('e08', b, 'crunch', 0.6),
  _at('e09b', 0.1, 'whoosh', 0.25, d: 0.4),
  _at('e12', 0, 'sparkle', 0.5, d: 2.4), _at('e12', 0, 'shimmer', 0.4, d: 3.4),
  // scene 3
  _at('e14', 0, 'rustle', 0.9, d: 3.4),
  _every('e15', 0.42, 'step', 0.6, frac: 0.95, args: {'soft': 0.6}),
  _at('e19', 0, 'flap', 0.9, d: 'd*0.55', args: {'beats': 6}), _at('e19', 'd*0.55', 'thud', 0.5),
  // scene 4
  _at('e25c', 0.1, 'whoosh', 0.25, d: 0.4),
  _at('e29', 0.2, 'sparkle', 0.7, d: 2.0),
  _at('e31', 0, 'bubbles', 0.9, d: 2.6), _at('e31', 0.3, 'click', 0.5),
  _at('e33', 0.4, 'creak', 1.0, d: 1.6), _at('e33', 0.5, 'shimmer', 0.3, d: 2.2),
  _at('e35', 0.2, 'click', 0.6), _at('e35', 0.6, 'click', 0.6), _at('e35', 1.0, 'click', 0.6),
  // score
  _cue('e01', 'e06', [('drone', 0.9, {}), ('glass', 0.7, {}), ('pulse', 0.4, {'bpm': 60})]),
  _riser('e06', 1.8, 1.8, 0.6), _hit('e06', 1.8, 0.9),
  _cue('e12', 'e13', [('drone', 0.6, {'f': 32.7}), ('glass', 0.5, {})]),
  _cue('e19', 'e25', [('cluster', 0.5, {'root': 130.8}), ('drone', 0.6, {})]),
  _hit('e24', 'lead+0.1', 0.7),
  _cue('e35', 'e40', [('musicbox', 1.0, {}), ('drone', 0.5, {'f': 32.7})]),
  _riser('e40', 'lead+0.2', 2.2, 0.6), _hit('e40', 'lead+1.6', 1.0),
];

final _s2 = <Map<String, Object>>[
  _amb('f01', 'f07', 'birds', 0.6), _amb('f01', 'f07', 'wind', 0.5, {'amt': 0.08}),
  _amb('f07b', 'f18', 'crickets', 0.8), _amb('f07b', 'f18', 'wind', 0.5, {'amt': 0.06}),
  _amb('f19', 'f24', 'crackle', 0.4),
  _amb('f25', 'f32', 'crickets', 0.6), _amb('f25', 'f32', 'chimes', 0.2),
  _amb('f33', 'f39', 'crickets', 0.7), _amb('f33', 'f39', 'wind', 0.6, {'amt': 0.1}),
  // scene 5
  _every('f01', 0.21, 'step', 0.6, frac: 0.95, args: {'soft': 0.7}), _every('f01', 0.21, 'jingle', 0.4, skip: 2, frac: 0.95),
  _at('f03', 0.2, 'jingle', 0.5), _at('f03', 1.0, 'scrape', 0.9, d: 1.4), _at('f03', 1.6, 'shimmer', 0.5, d: 1.4),
  _at('f04', 0, 'flap', 0.9, d: 'd*0.6', args: {'beats': 6}), _at('f04', 'd*0.6', 'thud', 0.5),
  // scene 6
  _at('f08', 1.9, 'sparkle', 0.7, d: 1.2), _at('f08', 2.0, 'hum', 0.4, d: 1.4, args: {'f': 60}),
  _at('f11', 0, 'shimmer', 0.4, d: 3.2),
  _at('f13', 0, 'hum', 0.7, d: 'd', args: {'f': 42}),
  _at('f15', 0, 'shimmer', 0.7, d: 2.6), _at('f15', 0.3, 'sparkle', 0.6, d: 2.0),
  _at('f16', 0.3, 'sparkle', 0.6, d: 2.0),
  _at('f18', 1.9, 'sparkle', 0.7, d: 1.2), _at('f18', 2.0, 'rumble', 0.5, d: 1.4),
  // scene 8
  _every('f29', 0.21, 'step', 0.7, frac: 0.95, args: {'soft': 0.7}),
  _at('f31', 0.4, 'shimmer', 0.4, d: 1.6),
  // scene 9
  _at('f33', 0, 'sparkle', 0.7, d: 3.0), _at('f33', 0, 'shimmer', 0.6, d: 3.6),
  _at('f34', 0, 'rumble', 0.8, d: 4.2),
  _at('f35', 0, 'hum', 0.6, d: 3.4, args: {'f': 50}), _at('f35', 0.4, 'shimmer', 0.5, d: 2.8),
  _every('f36', 0.42, 'step', 0.5, frac: 0.9, args: {'soft': 0.5}), _every('f36', 0.42, 'jingle', 0.35, skip: 2, frac: 0.9),
  _at('f37', 0, 'hum', 0.5, d: 4.2, args: {'f': 44}), _at('f39', 1.8, 'sparkle', 0.6, d: 1.2),
  // score
  _cue('f01', 'f07', [('glass', 0.7, {}), ('drone', 0.5, {'f': 32.7})]),
  _cue('f07b', 'f07c', [('musicbox', 0.8, {}), ('glass', 0.3, {})]),
  _cue('f08', 'f10c', [('drone', 0.9, {}), ('cluster', 0.5, {'root': 123.5}), ('glass', 0.5, {})]),
  _cue('f10d', 'f10e', [('musicbox', 0.6, {}), ('drone', 0.5, {'f': 32.7})]),
  _cue('f11', 'f16', [('drone', 0.9, {}), ('cluster', 0.5, {'root': 123.5}), ('glass', 0.5, {})]),
  _cue('f16b', 'f16c', [('musicbox', 0.7, {}), ('glass', 0.4, {})]),
  _cue('f17', 'f18', [('drone', 0.9, {}), ('glass', 0.5, {})]),
  _riser('f13', 'lead+0.1', 2.0, 0.5), _hit('f13', 'lead+0.1', 0.7), _hit('f18', 2.0, 0.8),
  _cue('f19', 'f24', [('musicbox', 0.6, {}), ('drone', 0.6, {'f': 32.7})]),
  _cue('f25', 'f32', [('drone', 0.6, {}), ('glass', 0.4, {})]),
  _hit('f31', 0.5, 0.6),
  _cue('f33', 'f39', [('drone', 1.0, {}), ('pulse', 0.7, {'bpm': 74}), ('cluster', 0.5, {'root': 110})]),
  _riser('f34', 1.4, 2.5, 0.6), _hit('f34', 1.4, 0.8),
  _riser('f38', 'lead+0.1', 2.2, 0.6), _hit('f39', 1.6, 1.0),
];

Episode ep2Part1([CastBook? cast]) => Episode('The Golden Seed - Episode 2 - Part 1', _p1, _s1, cast: ep2Cast(cast));
Episode ep2Part2([CastBook? cast]) => Episode('The Golden Seed - Episode 2 - Part 2', _p2, _s2, cast: ep2Cast(cast));
