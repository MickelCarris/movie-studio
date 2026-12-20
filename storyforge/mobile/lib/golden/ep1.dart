// Golden Seed Stories, Episode 1 "The Golden Seed" (Part 1 and Part 2): the
// approved shot lists and sound plans, used as the app's test film.
import 'episode.dart';
import 'scenes.dart';

const _p1 = <Shot>[
  Shot('s01', 'well_cu', dur: 3.2),
  Shot('s02', 'village_night',
      speaker: 'Narrator',
      line: 'Sixty years ago, something fell from the stars into this village. Tonight, it wakes up again.',
      ex: {'wellGlow': 1}),
  Shot('s03', 'forest_walk', dur: 3.6),
  Shot('s04', 'stone_cu', dur: 2.6),
  Shot('s05', 'forest_kneel', dur: 3.0),
  Shot('s06', 'cu', speaker: 'Malli', line: "A seed... and it's warm. Like it has a heartbeat.", ex: {'bg': 'forest', 'seed': 1}),
  Shot('s07', 'seed_cu', dur: 2.6),
  Shot('s08', 'crow_land', dur: 2.6),
  Shot('s09', 'cu', speaker: 'Kaakai', line: 'Put it back, little girl. Some things are buried for a reason.', ex: {'bg': 'forest'}),
  Shot('s10', 'cu', speaker: 'Malli', line: "Crows can't talk.", ex: {'bg': 'forest', 'seed': 1}),
  Shot('s11', 'cu', speaker: 'Kaakai', line: "And seeds can't glow. Yet here we are.", ex: {'bg': 'forest'}),
  Shot('s12', 'lane_run', dur: 3.0),
  Shot('s13', 'cu', speaker: 'Bala', line: "Malli! Is that a sweet? It's glowing. Is it a glowing sweet?", ex: {'bg': 'lane'}),
  Shot('s14', 'cu', speaker: 'Malli', line: "It's a seed, Bala. I found it under the Eye Stone.", ex: {'bg': 'lane', 'seed': 1}),
  Shot('s15', 'cu', speaker: 'Bala', line: 'The Eye Stone? Nobody touches the Eye Stone. Not even the goats!', ex: {'bg': 'lane', 'expr': 'worried'}),
  Shot('s16', 'pot_cu', dur: 2.6),
  Shot('s17', 'kitchen_stir', dur: 3.2),
  Shot('s18', 'cu', speaker: 'Grandma', line: 'Where did you get that?', ex: {'bg': 'kitchen'}),
  Shot('s19', 'cu', speaker: 'Malli', line: "From the forest, Grandma. Feel it, it's warm.", ex: {'bg': 'kitchen', 'seed': 1}),
  Shot('s20', 'cu', speaker: 'Grandma', line: 'Never plant anything after sunset. Promise me, Malli.', ex: {'bg': 'kitchen'}),
  Shot('s21', 'cu', speaker: 'Grandma', line: 'I have seen one of these before. A long, long time ago.', ex: {'bg': 'kitchen'}),
  Shot('s22', 'cu', speaker: 'Malli', line: 'Where? When?', ex: {'bg': 'kitchen'}),
  Shot('s23', 'photo_cu', dur: 3.6),
  Shot('s24', 'cu', speaker: 'Grandma', line: 'Eat your rice. We will bury it back tomorrow.', ex: {'bg': 'kitchen', 'expr': 'worried'}),
  Shot('s25', 'window_open', dur: 3.6),
  Shot('s26', 'bury', dur: 4.0),
  Shot('s27', 'cu', speaker: 'Malli', line: 'Just one little seed. What could happen?', ex: {'bg': 'bedroom', 'expr': 'smile'}),
  Shot('s28', 'crow_sill', dur: 2.6),
  Shot('s29', 'cu', speaker: 'Kaakai', line: 'Famous last words.', ex: {'bg': 'bedroom'}),
  Shot('s30', 'soil_cu', dur: 3.2, ex: {'phase': 'glow'}),
  Shot('s31', 'village_night', speaker: 'Narrator', line: 'She planted it at midnight. By morning, the whole village would know.'),
  Shot('s32', 'square_tree', dur: 4.0),
  Shot('s33', 'cu', speaker: 'Murugan', line: 'Who planted a tree in my square? I am the headman. Nobody asked me!', ex: {'bg': 'square'}),
  Shot('s34', 'cu', speaker: 'Bala', line: "It grew in one night. Trees can't do that. Can they?", ex: {'bg': 'square', 'expr': 'surprised'}),
  Shot('s35', 'leaf_fall', dur: 3.4),
  Shot('s36', 'cu', speaker: 'Murugan', line: 'Wait... why am I standing here? Who am I?', ex: {'bg': 'square', 'dazed': 1}),
  Shot('s37', 'tree_sway', dur: 3.0),
  Shot('s38', 'tree_cu', speaker: 'Tree', line: 'Malli...', ex: {'tail': 4.5}),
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
  _amb('s01', 's02', 'crickets', 0.8), _amb('s01', 's02', 'wind', 0.5),
  _amb('s03', 's11', 'birds', 0.9), _amb('s03', 's11', 'wind', 0.6, {'amt': 0.08}),
  _amb('s12', 's15', 'crickets', 0.5),
  _amb('s16', 's24', 'crackle', 0.5),
  _amb('s25', 's31', 'crickets', 0.8), _amb('s25', 's31', 'wind', 0.5, {'amt': 0.06}),
  _amb('s32', 's37', 'birds', 0.6), _amb('s32', 's37', 'wind', 0.5, {'amt': 0.07}),
  _at('s01', 0.4, 'drip', 0.8), _at('s01', 1.9, 'drip', 0.6), _at('s01', 0, 'ripple_wash', 1, d: 3.2),
  _at('s01', 0, 'hum', 0.5, d: 3.2, args: {'f': 48}),
  _every('s03', 0.38, 'step', 0.6, args: {'soft': 0.5}), _every('s03', 0.38, 'jingle', 0.5, skip: 2, off: 0.02),
  _at('s04', 0, 'hum', 0.7, d: 2.6, args: {'f': 55}), _at('s04', 0.3, 'shimmer', 0.6, d: 2.2),
  _at('s05', 0.2, 'jingle', 0.5), _at('s05', 1.0, 'scrape', 0.9, d: 1.4), _at('s05', 1.6, 'shimmer', 0.5, d: 1.4),
  _at('s06', 0, 'hum', 0.25, d: 'd', args: {'f': 55}),
  _at('s07', 0, 'shimmer', 0.8, d: 2.6), _at('s07', 0.3, 'sparkle', 0.6, d: 1.6),
  _at('s08', 0, 'flap', 0.9, d: 'd*0.6', args: {'beats': 6}), _at('s08', 'd*0.6', 'thud', 0.5),
  _every('s12', 0.21, 'step', 0.7, args: {'soft': 0.7}), _every('s12', 0.21, 'jingle', 0.4, skip: 2),
  _at('s16', 0, 'bubbles', 0.9, d: 2.6), _at('s16', 0, 'crackle', 0.6, d: 2.6),
  _at('s17', 0, 'bubbles', 0.4, d: 'd'), _at('s17', 1.45, 'whoosh', 0.6, d: 1.0), _at('s17', 1.5, 'shimmer', 0.6, d: 1.6),
  _at('s23', 2.2, 'click', 0.9), _at('s23', 2.42, 'thud', 0.4),
  _at('s25', 0.45, 'click', 0.7), _at('s25', 0.6, 'creak', 0.9, d: 1.1), _at('s25', 1.2, 'whoosh', 0.45, d: 1.6),
  _at('s26', 0, 'shimmer', 0.5, d: 2.0), _at('s26', 1.75, 'scrape', 0.35, d: 0.4),
  for (var k = 0; k < 4; k++) _at('s26', 2.05 + k * 0.45, 'thud', 0.45),
  _at('s26', 2.0, 'sparkle', 0.5, d: 1.2),
  _at('s28', 0, 'flap', 0.9, d: 'd*0.6', args: {'beats': 6}), _at('s28', 'd*0.6', 'thud', 0.5),
  _at('s30', 0, 'rumble', 0.8, d: 3.2), _at('s30', 0, 'hum', 0.6, d: 3.2, args: {'f': 50}), _at('s30', 0.5, 'sparkle', 0.6, d: 2.0),
  _at('s32', 0, 'chimes', 1.0, d: 4.0), _at('s32', 0, 'rumble', 0.4, d: 2.5),
  for (final s in ['s33', 's34', 's36']) _at(s, 0, 'chimes', 0.35, d: 'd'),
  _at('s35', 0, 'whoosh', 0.3, d: 2.0), _at('s35', 1.95, 'sparkle', 0.7, d: 1.2), _at('s35', 2.0, 'hum', 0.4, d: 1.4, args: {'f': 60}),
  _at('s37', 0, 'rustle', 1.0, d: 3.0), _at('s37', 0, 'chimes', 0.6, d: 3.0),
  _at('s38', 0, 'hum', 0.8, d: 'd', args: {'f': 40}), _at('s38', 0, 'wind', 0.8, d: 'd', args: {'amt': 0.12}),
  _at('s38', 1.6, 'rustle', 0.9, d: 'd-1.6'), _at('s38', 'd-1.0', 'rumble', 1.0, d: 1.4),
  for (var k = 0; k < 3; k++) ...[_at('s38', 2.6 + k * 0.85, 'thud', 0.7), _at('s38', 2.85 + k * 0.85, 'thud', 0.45)],
  // eerie score
  _cue('s01', 's02', [('drone', 0.9, {}), ('glass', 0.7, {})]),
  _cue('s04', 's07', [('cluster', 0.5, {'root': 130.8}), ('glass', 0.7, {})]),
  _riser('s17', 1.5, 1.5, 0.5), _hit('s17', 1.5, 0.5),
  _cue('s21', 's23', [('musicbox', 0.9, {}), ('drone', 0.5, {'f': 32.7})]),
  _cue('s25', 's31', [('drone', 0.8, {}), ('glass', 0.6, {}), ('pulse', 0.5, {'bpm': 60})]),
  _hit('s32', 0.1, 0.9), _cue('s32', 's34', [('cluster', 0.6, {'root': 110}), ('drone', 0.7, {})]),
  _cue('s35', 's38', [('drone', 1.0, {}), ('pulse', 0.7, {'bpm': 74}), ('cluster', 0.5, {'root': 123.5})]),
  _riser('s38', 'lead+0.1', 2.2, 0.6), _hit('s38', 'lead+1.6', 1.0),
];

const _p2 = <Shot>[
  Shot('p01', 'square_leaves', dur: 3.4),
  Shot('p02', 'cu', speaker: 'Murugan', line: 'Has anyone seen Murugan? Very important man. Big moustache.', ex: {'bg': 'square', 'expr': 'dazed'}),
  Shot('p03', 'cu', speaker: 'Bala', line: "Sir... that's you.", ex: {'bg': 'square', 'expr': 'worried'}),
  Shot('p04', 'cu', speaker: 'Murugan', line: 'Me? Then who is looking for him?', ex: {'bg': 'square', 'expr': 'surprised'}),
  Shot('p05', 'leaf_glasses', dur: 3.2),
  Shot('p06', 'cu', speaker: 'Bala', line: "Malli... what is my favourite snack? I can't remember my favourite snack!", ex: {'bg': 'square', 'expr': 'worried'}),
  Shot('p07', 'cu', speaker: 'Malli', line: 'The leaves are taking memories. Everyone the leaves touch forgets something.', ex: {'bg': 'square', 'expr': 'worried'}),
  Shot('p08', 'crow_wall', dur: 2.8),
  Shot('p09', 'cu', speaker: 'Kaakai', line: 'I said put it back. Nobody ever listens to the crow.', ex: {'bg': 'square', 'wall': 1}),
  Shot('p10', 'photo_up', dur: 3.0),
  Shot('p11', 'photo_full', dur: 3.6),
  Shot('p12', 'cu', speaker: 'Malli', line: 'This girl looks just like me. Same braids... same anklet.', ex: {'bg': 'kitchen_day', 'expr': 'surprised'}),
  Shot('p13', 'anklet_cu', dur: 2.8),
  Shot('p14', 'cu', speaker: 'Malli', line: 'Grandma gave me this anklet. She said she wore it when she was little.', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('p15', 'grandma_door', dur: 3.2),
  Shot('p16', 'cu', speaker: 'Grandma', line: 'You planted it.', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('p17', 'cu', speaker: 'Malli', line: 'Grandma, who is the girl in this photo?', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('p18', 'cu', speaker: 'Grandma', line: "I... I don't know. I can't remember.", ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('p19', 'cu', speaker: 'Grandma', line: 'But I remember this feeling. Fear.', ex: {'bg': 'kitchen_day', 'expr': 'worried'}),
  Shot('p20', 'walk_tree', dur: 4.0),
  Shot('p21', 'cu', speaker: 'Malli', line: 'What do you want from us?', ex: {'bg': 'square_eve', 'expr': 'worried'}),
  Shot('p22', 'lights_rise', dur: 3.4),
  Shot('p23', 'sky_eye', dur: 4.0),
  Shot('p24', 'cu', speaker: 'Bala', line: 'Malli... the sky is looking at us.', ex: {'bg': 'square_eve', 'expr': 'surprised'}),
  Shot('p25', 'cu', speaker: 'Kaakai', line: 'Not at us. At her.', ex: {'bg': 'square_eve', 'wall': 1}),
  Shot('p26', 'tree_cu', speaker: 'Tree', line: 'Malli... give it back.', ex: {'eve': 1}),
  Shot('p27', 'cu', speaker: 'Malli', line: 'Give what back?', ex: {'bg': 'square_eve', 'expr': 'surprised'}),
  Shot('p28', 'tree_eye', dur: 6.5),
];

final _s2 = <Map<String, Object>>[
  _amb('p01', 'p09', 'birds', 0.7), _amb('p01', 'p09', 'wind', 0.6, {'amt': 0.08}), _amb('p01', 'p09', 'chimes', 0.25),
  _amb('p10', 'p19', 'birds', 0.25),
  _amb('p20', 'p28', 'crickets', 0.8), _amb('p20', 'p28', 'wind', 0.6, {'amt': 0.08}),
  _at('p01', 0, 'rustle', 1.0, d: 3.4), _at('p01', 0, 'chimes', 0.6, d: 3.4),
  _at('p05', 0, 'whoosh', 0.35, d: 1.8), _at('p05', 1.8, 'click', 0.5), _at('p05', 1.85, 'sparkle', 0.6, d: 1.0),
  _at('p08', 0, 'flap', 0.9, d: 'd*0.55', args: {'beats': 6}), _at('p08', 'd*0.55', 'thud', 0.5),
  _at('p10', 0.6, 'click', 0.7), _at('p10', 0.7, 'scrape', 0.3, d: 0.3),
  _at('p11', 0, 'shimmer', 0.3, d: 3.6),
  _at('p13', 0.4, 'jingle', 0.8), _at('p13', 1.6, 'jingle', 0.6),
  _at('p15', 0.1, 'creak', 0.8, d: 1.2), _at('p15', 1.4, 'step', 0.6, args: {'soft': 0.6}), _at('p15', 1.6, 'thud', 0.35),
  _at('p15', 2.3, 'step', 0.6, args: {'soft': 0.6}), _at('p15', 2.5, 'thud', 0.35),
  _every('p20', 0.42, 'step', 0.6, frac: 0.9, args: {'soft': 0.5}), _every('p20', 0.42, 'jingle', 0.4, frac: 0.9, skip: 2),
  _at('p22', 0, 'sparkle', 0.7, d: 3.0), _at('p22', 0, 'shimmer', 0.6, d: 3.4),
  _at('p23', 0, 'rumble', 0.8, d: 4.0),
  _at('p26', 0, 'hum', 0.7, d: 'd', args: {'f': 42}),
  _at('p28', 0.6, 'creak', 1.0, d: 1.6), _at('p28', 0.8, 'rumble', 0.9, d: 3.0),
  for (var k = 0; k < 3; k++) ...[_at('p28', 2.8 + k * 0.85, 'thud', 0.7), _at('p28', 3.05 + k * 0.85, 'thud', 0.45)],
  // eerie score
  _cue('p01', 'p01', [('drone', 0.9, {}), ('glass', 0.8, {})]),
  _cue('p05', 'p07', [('cluster', 0.5, {'root': 130.8}), ('glass', 0.5, {})]),
  _cue('p10', 'p14', [('musicbox', 0.9, {}), ('drone', 0.6, {'f': 32.7})]),
  _cue('p15', 'p19', [('drone', 0.9, {}), ('cluster', 0.6, {'root': 123.5}), ('pulse', 0.6, {'bpm': 58})]),
  _cue('p20', 'p25', [('drone', 0.9, {}), ('glass', 0.6, {}), ('pulse', 0.7, {'bpm': 72})]),
  _riser('p23', 1.4, 2.5, 0.6), _hit('p23', 1.4, 0.8),
  _riser('p26', 'lead+0.2', 2.2, 0.6),
  _cue('p26', 'p28', [('drone', 1.0, {}), ('cluster', 0.7, {'root': 110})]),
  _hit('p27', 0, 0.6), _hit('p28', 0.9, 1.0),
];

final ep1Part1 = Episode('The Golden Seed - Episode 1 - Part 1', _p1, _s1);
final ep1Part2 = Episode('The Golden Seed - Episode 1 - Part 2', _p2, _s2);

/// Voice files bundled for the test film (asset folder per part).
const ep1VoiceAssets = {'part1': 'assets/golden/ep1/vo1', 'part2': 'assets/golden/ep1/vo2'};
