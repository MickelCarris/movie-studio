// Everything in a script that the app does not have yet: new characters,
// places, things and actions. A new character is made from the words in the
// script (the CHARACTERS list, or what the action lines say about them).
// This works offline by rules; Gemini can make it closer to the description
// (see newcomer_maker.dart). Nothing is used in a film until it is approved.
import 'art.dart';
import 'cast.dart';
import 'creature.dart';
import 'cx.dart';
import 'gestures.dart' show gestureBook;
import 'stage.dart' show stageBook;
import 'planner.dart';
import 'sense.dart' show castOfScript;
import 'director.dart' show Directions;
import 'scenes6.dart' show builtInGestures;

enum NeedKind { character, place, thing, action }

class Need {
  final NeedKind kind;
  final String name; // as the script writes it
  final String about; // the description to make it from
  final bool required; // the film can't be made without it
  final String? similar; // an existing character with almost the same name (a typo?)
  const Need(this.kind, this.name, this.about, {this.required = false, this.similar});
  String get key => '${kind.name}:${name.toLowerCase()}';
}

/// Letters to change to turn [a] into [b] (stops counting above 2).
int _distance(String a, String b) {
  if ((a.length - b.length).abs() > 2) return 3;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = [i];
    for (var j = 1; j <= b.length; j++) {
      final sub = prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final gap = (prev[j] < cur[j - 1] ? prev[j] : cur[j - 1]) + 1;
      cur.add(sub < gap ? sub : gap);
    }
    prev = cur;
  }
  return prev.last;
}

const _notNames = {
  'A', 'An', 'The', 'They', 'He', 'She', 'It', 'We', 'Everyone', 'Everybody', 'Someone', 'Somebody', 'Nobody', 'All',
  'Golden', 'Night', 'Morning', 'Evening', 'Day', 'Suddenly', 'Then', 'Outside', 'Inside', 'I', 'In', 'On', 'At',
  'Tamil', 'English', 'Indian', 'India', 'Slowly', 'Behind', 'Close', 'Meanwhile', 'Two', 'Three', 'One', 'Earth',
  'Tree', 'World', 'No', 'His', 'Her', 'Their',
};

/// Finds what [script] needs that is not in the cast or the libraries.
List<Need> findNeeds(ParsedScript script, CastBook cast, {Set<String> props = const {}, Directions directed = const {}}) {
  cast = castOfScript(script, cast); // look-alikes and voices need no drawing
  final out = <Need>[];
  final declared = {for (final e in script.characters.entries) e.key.toLowerCase(): e};
  final speakers = <String, String>{}; // lower case -> as written
  final actions = <String>[];
  for (final sc in script.scenes) {
    for (final it in sc.items) {
      if (it.speaker == null && musicNote(it.text) != null) continue; // heard, not seen
      it.speaker == null ? actions.add(it.text) : speakers.putIfAbsent(it.speaker!.toLowerCase(), () => it.speaker!);
    }
  }
  bool inActions(String n) =>
      actions.any((a) => RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false).hasMatch(a));
  String told(String n) {
    final d = declared[n.toLowerCase()]?.value.trim() ?? '';
    if (d.isNotEmpty) return d;
    // nothing in the list: what the action lines say about them
    return actions
        .where((a) => RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false).hasMatch(a))
        .take(2)
        .join('. ');
  }

  String? twin(String n) {
    if (n.length < 4 || declared.containsKey(n.toLowerCase())) return null;
    for (final c in cast.all) {
      if (_distance(c.name.toLowerCase(), n.toLowerCase()) <= (n.length > 6 ? 2 : 1)) return c.name;
    }
    return null;
  }

  final seen = <String>{};
  void person(String n, {required bool required}) {
    if (cast.byName(n) != null || !seen.add(n.toLowerCase())) return;
    out.add(Need(NeedKind.character, n, told(n), required: required, similar: twin(n)));
  }

  for (final n in speakers.values) {
    person(n, required: true);
  }
  for (final e in script.characters.entries) {
    if (inActions(e.key)) person(e.key, required: true);
  }
  // A capitalised name inside an action line that nobody has introduced.
  final known = [for (final c in cast.all) c.name, for (final n in out) n.name, 'Golden Tree', 'Golden Seed']
    ..sort((a, b) => b.length.compareTo(a.length)); // "Young Grandma" before "Grandma"
  for (var a in actions) {
    for (final n in known) {
      a = a.replaceAll(RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false), ' ');
    }
    for (final m in RegExp(r"\b[A-Z][a-z]{2,}(?:\s[A-Z][a-z]{2,})?\b").allMatches(a)) {
      final n = m.group(0)!;
      if (n.split(' ').any(_notNames.contains)) continue;
      final rest = a.substring(m.end).trimLeft();
      // the first word of a line is capital anyway: only "Ravi runs in", not "Rain falls"
      final before = a.substring(0, m.start).trim();
      final first = before.isEmpty || RegExp(r'[.!?;:]$').hasMatch(before);
      if (first && !RegExp(r'^(and [A-Z]|(runs|walks|enters|arrives|smiles|laughs|sits|stands|gives|holds|waves|looks|jumps|hides|sleeps|cries|flies)\b)').hasMatch(rest)) {
        continue;
      }
      person(n, required: false);
    }
  }

  // Plan with stand-ins for the new characters, to see which places and
  // actions the app still does not know.
  final trial = CastBook([
    ...cast.all,
    for (final n in out)
      if (n.kind == NeedKind.character) characterFromWords(n.name, n.about, cast)
  ]);
  final plan = planEpisode(script, trial, props: props, directed: directed);
  final places = <String>{};
  for (final h in plan.newPlaces) {
    final n = placeName(h);
    if (n.isNotEmpty && places.add(n)) out.add(Need(NeedKind.place, n, h));
  }
  final done = <String>{};
  for (final a in plan.newActions) {
    final who = [for (final c in trial.all) if (RegExp('\\b${RegExp.escape(c.name)}\\b', caseSensitive: false).hasMatch(a)) c.name];
    final n = who.isEmpty ? thingName(a) : actionName(a, who);
    if (n.isEmpty || builtInGestures.containsKey(n) || gestureBook.containsKey(n) || stageBook.containsKey(n) || props.contains(n) || !done.add(n)) continue;
    out.add(Need(who.isEmpty ? NeedKind.thing : NeedKind.action, n, a));
  }
  return out;
}

String _cut(String s, int max) {
  s = s.trim();
  if (s.length <= max) return s;
  final i = s.lastIndexOf(' ', max);
  return s.substring(0, i > 0 ? i : max).trim();
}

/// "Night. Inside the alien ship, blue light." -> "inside the alien ship".
String placeName(String heading) {
  final times = RegExp(r'^(early |late |next )?(night|midnight|morning|day|evening|afternoon|noon|dawn|dusk|sunset|sunrise|later|same time)$');
  for (final p in heading.toLowerCase().split(RegExp(r'[.,;:–—]| - '))) {
    final s = p.trim().replaceFirst(RegExp(r'^(the|a|an) '), '');
    if (s.isEmpty || times.hasMatch(s)) continue;
    return _cut(s, 38); // drawings are found by name, at most 40 letters
  }
  return '';
}

/// "[A small spaceship lands in the square]" -> "small spaceship".
String thingName(String action) {
  final words = action.toLowerCase().replaceAll(RegExp(r"[^a-z' -]"), ' ').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  const skip = {'a', 'an', 'the', 'some', 'two', 'three', 'many', 'suddenly', 'then', 'one', 'and'};
  const stop = {'in', 'on', 'at', 'over', 'under', 'near', 'beside', 'behind', 'above', 'from', 'into', 'with', 'by', 'to',
    'is', 'are', 'stand', 'fall', 'fly', 'appear', 'of', 'that', 'where', 'slowly', 'suddenly', 'full'};
  if (words.isEmpty || const {'nobody', 'nothing', 'everyone', 'everybody', 'someone', 'behind', 'outside', 'inside', 'they', 'it'}.contains(words.first)) return '';
  while (words.isNotEmpty && skip.contains(words.first)) {
    words.removeAt(0);
  }
  final out = <String>[];
  for (final w in words) {
    if (stop.contains(w) || (out.isNotEmpty && RegExp(r'[^s]s$').hasMatch(w)) || out.length == 3) break;
    out.add(w);
  }
  return out.join(' ');
}

/// "[Bala juggles three mangoes]" -> "juggles".
String actionName(String action, List<String> who) {
  final names = ([...who]..sort((x, y) => y.length.compareTo(x.length))).map(RegExp.escape).join('|');
  // the word straight after who does it: "Bala proudly juggles", "Malli and Bala juggle",
  // but not "Kandasamy's book shakes"
  final m = RegExp("\\b(?:$names)\\b(?!')(?:(?:,| and|, and) (?:$names)\\b)*\\s+(?:[a-z]+ly\\s+)?([a-z]{3,})", caseSensitive: false)
      .firstMatch(action);
  if (m == null) return '';
  final w = m.group(1)!.toLowerCase();
  // for these a wide shot is enough
  const quiet = {'looks', 'look', 'arrives', 'arrive', 'watches', 'watch', 'listens', 'listen', 'comes', 'come', 'sees', 'see',
    'turns', 'turn', 'talks', 'talk', 'speaks', 'speak', 'whispers', 'whisper', 'stops', 'stop', 'waits', 'appears', 'appear',
    'thinks', 'hears', 'notices', 'has', 'gets', 'finds', 'goes', 'puts', 'takes', 'sits', 'sit', 'and', 'are', 'is'};
  if (quiet.contains(w) || (who.length < 2 && !RegExp(r'[^s]s$').hasMatch(w))) return '';
  return w;
}

// ---------------------------------------------------------------- characters

const _colours = {
  'dark blue': C3(0.12, 0.2, 0.5), 'light blue': C3(0.55, 0.78, 0.95), 'sky blue': C3(0.45, 0.72, 0.95),
  'dark green': C3(0.1, 0.38, 0.18), 'light green': C3(0.6, 0.85, 0.5),
  'red': C3(0.78, 0.18, 0.15), 'blue': C3(0.2, 0.4, 0.78), 'green': C3(0.27, 0.62, 0.33), 'yellow': C3(0.96, 0.78, 0.2),
  'orange': C3(0.94, 0.52, 0.14), 'purple': C3(0.5, 0.28, 0.68), 'violet': C3(0.5, 0.28, 0.68), 'pink': C3(0.93, 0.52, 0.66),
  'white': C3(0.96, 0.96, 0.93), 'black': C3(0.12, 0.12, 0.17), 'grey': C3(0.55, 0.55, 0.58), 'gray': C3(0.55, 0.55, 0.58),
  'brown': C3(0.5, 0.33, 0.2), 'maroon': C3(0.45, 0.1, 0.14), 'gold': C3(0.95, 0.72, 0.16), 'golden': C3(0.95, 0.72, 0.16),
  'silver': C3(0.7, 0.8, 0.88), 'turquoise': C3(0.2, 0.7, 0.68), 'teal': C3(0.12, 0.5, 0.5), 'cream': C3(0.95, 0.9, 0.76),
  'amber': C3(0.9, 0.6, 0.12),
};

/// The colour written just before one of [nouns] ("a green cotton saree").
C3? _colourOf(String d, List<String> nouns, [int gap = 3]) {
  final names = _colours.keys.join('|');
  for (final n in nouns) {
    final m = RegExp('\\b($names)\\b(?:[ -][a-z-]+){0,$gap}[ -]$n').firstMatch(d);
    if (m != null) return _colours[m.group(1)!];
  }
  return null;
}

bool _w(String d, String words) => RegExp('\\b($words)\\b').hasMatch(d);

int _hash(String s) => s.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0x3fffffff);

const _spirits = 'ghost|ghosts|spirit|jinn|genie|slime|blob|jellyfish';
const _biped = 'alien|aliens|robot|monster|goblin|demon|troll|dragon|creature|monkey|bear|frog|martian|extraterrestrial|gnome|yeti';
const _birds = 'crow|bird|owl|parrot|hen|chicken|chick|rooster|cock|peacock|duck|eagle|pigeon|sparrow|swan|penguin|crane|vulture';
const _quads = 'dog|puppy|cat|kitten|cow|calf|goat|sheep|buffalo|bull|ox|horse|pony|donkey|elephant|lion|tiger|fox|wolf|deer|rabbit|mouse|squirrel|mongoose|pig|turtle|lizard';
const _snakes = 'snake|cobra|python|viper|worm|serpent|naga|eel';
const _fishes = 'fish|shark|dolphin|whale|goldfish';
const _humans = 'human|girl|boy|woman|man|lady|mother|father|grandmother|grandfather|grandma|grandpa|uncle|aunt|aunty|teacher|farmer|king|queen|prince|princess|doctor|villager|wife|husband|son|daughter|sister|brother|priest|policeman|merchant|fisherman|witch|wizard|child|kid';

/// person | bird | quad | snake | fish | blob | biped | voice, from the description.
String speciesOf(String name, String about) {
  final d = about.toLowerCase(), n = name.toLowerCase();
  if (_w(d, 'human')) return 'person';
  if (_w(d, 'voice only|only a voice|unseen|narrator|heard but') ||
      _w(n, 'voice|everyone|everybody|all|crowd|villagers|narrator|radio')) {
    return 'voice';
  }
  var best = 'person', at = 1 << 20;
  final all = '$d | $n';
  for (final (kind, words) in const [('person', _humans), ('blob', _spirits), ('biped', _biped), ('bird', _birds), ('snake', _snakes), ('fish', _fishes), ('quad', _quads)]) {
    for (final m in RegExp('\\b($words)\\b').allMatches(all)) {
      // "Kaakai's baby", "afraid of dogs": what they own or fear is not what they are
      if (RegExp(r"(of|like|with|loves?|her|his|their|the) (a |an |the )?$").hasMatch(all.substring(0, m.start))) continue;
      // "alien boy" is an alien; a boy who has a dog is a boy
      final p = kind == 'biped' || kind == 'blob' ? m.start - 12 : m.start;
      if (p < at) {
        at = p;
        best = kind;
      }
      break;
    }
  }
  return best;
}

/// The eyes a description gives, or null when it says nothing.
/// "one round blue eye and one golden star-shaped eye", "three purple eyes".
List<CreatureEye>? eyesFrom(String about, {required bool alien}) {
  final d = about.toLowerCase().replaceAll('-', ' ');
  const count = {'one': 1, 'a': 1, 'single': 1, 'other': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5};
  final out = <CreatureEye>[];
  var plain = true;
  for (final m in RegExp(r'\b(one|a|single|other|two|three|four|five)\s+((?:[a-z]+\s+){0,5}?)eyed?s?\b').allMatches(d)) {
    final words = m.group(2)!;
    if (RegExp(r'\b(different|kinds?|types?)\b').hasMatch(words)) continue;
    final (kind, col, size, said) = _eyeWords(words);
    if (said) plain = false;
    for (var i = 0; i < count[m.group(1)!]! && out.length < 5; i++) {
      out.add(CreatureEye(kind, col, size));
    }
  }
  if (out.isEmpty) {
    if (RegExp(r'\b(different|odd|mismatched|unmatched)\b[a-z ]{0,20}\beyes\b').hasMatch(d)) {
      return const [CreatureEye('round', C3(0.45, 0.65, 0.85), 1.25), CreatureEye('star', C3(0.95, 0.7, 0.15), 1.05)];
    }
    final m = RegExp(r'((?:\b[a-z]+\s+){1,4})eyes\b').firstMatch(d);
    if (m == null) return null;
    final (kind, col, size, said) = _eyeWords(m.group(1)!);
    return said ? [CreatureEye(kind, col, size), CreatureEye(kind, col, size)] : null;
  }
  // "a crow, one silver eye": the other eye is an ordinary one
  if (out.length == 1 && !(alien && plain) && !RegExp(r'\b(only one|single|one eyed)\b').hasMatch(d) && !alien) {
    out.insert(0, const CreatureEye('round', C3(0.3, 0.2, 0.12)));
  }
  return out;
}

(String, C3, double, bool) _eyeWords(String w) {
  C3? col;
  for (final e in _colours.entries) {
    if (_w(w, e.key)) {
      col = e.value;
      break;
    }
  }
  final kind = _w(w, 'star|starry')
      ? 'star'
      : _w(w, 'spiral|swirling|hypnotic')
          ? 'spiral'
          : _w(w, 'glowing|shining|bright')
              ? 'glow'
              : _w(w, 'cat|slit|snake|lizard|narrow')
                  ? 'cat'
                  : _w(w, 'button')
                      ? 'button'
                      : 'round';
  final size = _w(w, 'big|huge|large|giant') ? 1.3 : _w(w, 'small|tiny|little') ? 0.75 : 1.0;
  return (kind, col ?? const C3(0.35, 0.22, 0.12), size, col != null || kind != 'round' || size != 1.0);
}

/// The real animal in a description ("a green parrot" -> "parrot bird"), to look
/// up photos of it; null for people, aliens, ghosts and robots.
String? animalWord(String name, String about) {
  final kind = speciesOf(name, about);
  final words = {'bird': _birds, 'quad': _quads, 'snake': _snakes, 'fish': _fishes}[kind];
  if (words == null) return null;
  final w = RegExp('\\b($words)\\b').firstMatch('$about $name'.toLowerCase())?.group(1);
  return w == null ? null : kind == 'bird' && w != 'bird' ? '$w bird' : w;
}

CreatureLook _creature(String name, String about, String plan) {
  final d = about.toLowerCase(), h = _hash(name);
  final all = '$d ${name.toLowerCase()}';
  final baby = _w(all, 'baby|puppy|kitten|chick|calf|little|tiny|small|young');
  final alien = plan == 'biped' || plan == 'blob';
  final eyes = eyesFrom(d, alien: alien);
  // the first colour that is not about the eyes or something they wear
  final bare = d.replaceAll(
      RegExp(r'\b[a-z-]+(?:[ -][a-z-]+){0,2} (eyes?|scarf|towel|collar|horns?|belly|tummy|antennae|spots|stripes|beak)\b'), ' ');
  C3? body = _colourOf(d, ['skin', 'body', 'fur', 'feathers', 'feathered']);
  if (body == null) {
    final m = RegExp('\\b(${_colours.keys.join('|')})\\b').firstMatch(bare);
    if (m != null) body = _colours[m.group(1)!];
  }
  const alienC = [C3(0.32, 0.7, 0.6), C3(0.55, 0.42, 0.78), C3(0.35, 0.58, 0.85), C3(0.85, 0.5, 0.42), C3(0.6, 0.75, 0.3)];
  const furC = [C3(0.78, 0.58, 0.36), C3(0.6, 0.42, 0.28), C3(0.86, 0.8, 0.7), C3(0.5, 0.48, 0.47)];
  const named = {
    'crow': C3(0.13, 0.13, 0.2), 'owl': C3(0.55, 0.4, 0.26), 'parrot': C3(0.3, 0.72, 0.3), 'peacock': C3(0.1, 0.4, 0.62),
    'hen': C3(0.75, 0.42, 0.22), 'chick': C3(0.97, 0.84, 0.35), 'duck': C3(0.95, 0.93, 0.85), 'elephant': C3(0.55, 0.56, 0.62),
    'cow': C3(0.92, 0.88, 0.82), 'goat': C3(0.86, 0.8, 0.72), 'lion': C3(0.86, 0.64, 0.3), 'tiger': C3(0.92, 0.55, 0.18),
    'fox': C3(0.88, 0.46, 0.18), 'robot': C3(0.66, 0.72, 0.78), 'ghost': C3(0.78, 0.84, 0.98), 'spirit': C3(0.98, 0.86, 0.55),
    'snake': C3(0.45, 0.42, 0.2), 'cobra': C3(0.42, 0.32, 0.2), 'python': C3(0.55, 0.42, 0.24), 'fish': C3(0.94, 0.56, 0.2), 'shark': C3(0.5, 0.56, 0.62),
    'monkey': C3(0.5, 0.34, 0.22), 'frog': C3(0.42, 0.7, 0.28), 'buffalo': C3(0.3, 0.28, 0.3),
  };
  if (body == null) {
    for (final e in named.entries) {
      if (_w(all, '${e.key}s?')) body = e.value;
    }
  }
  body ??= alien ? alienC[h % alienC.length] : plan == 'bird' ? const C3(0.45, 0.5, 0.62) : furC[h % furC.length];
  C3 soft(C3 k, double t) => C3(k.r + (1 - k.r) * t, k.g + (0.96 - k.g) * t, k.b + (0.88 - k.b) * t);
  final dark = body.r + body.g + body.b < 0.8;
  final space = _w(all, 'alien|aliens|martian|extraterrestrial');
  final robot = _w(all, 'robot');
  return CreatureLook(
    plan: plan,
    head: space ? const ['egg', 'wide', 'round'][h % 3] : robot ? 'wide' : 'round',
    ears: _w(all, 'cat|kitten|fox|tiger|wolf')
        ? 'cat'
        : _w(all, 'dog|puppy|goat|elephant|cow|calf|rabbit|sheep|buffalo|bull|ox')
            ? 'floppy'
            : _w(all, 'mouse|bear|monkey|lion|squirrel')
                ? 'round'
                : _w(all, 'goblin|demon|pointed ears?|deer|horse|donkey')
                    ? 'pointed'
                    : 'none',
    top: _w(all, 'antennae|antenna|antennas') || space || robot
        ? 'antennae'
        : _w(all, 'horns?|horned|cow|goat|bull|ox|buffalo|demon|dragon|deer')
            ? 'horns'
            : _w(all, 'crest|crown|peacock|parrot|rooster|hen')
                ? 'crest'
                : plan == 'bird' || _w(all, 'tuft|spiky')
                    ? 'tuft'
                    : 'none',
    tail: _w(all, 'fox|squirrel|bushy')
        ? 'bushy'
        : plan == 'bird'
            ? 'feather'
            : plan == 'quad'
                ? (_w(all, 'rabbit|goat|sheep|deer|bear') ? 'short' : 'long')
                : _w(all, 'tail|dragon|monkey|demon')
                    ? 'long'
                    : 'none',
    pattern: _w(all, 'spots|spotted') ? 'spots' : _w(all, 'stripes|striped|tiger') ? 'stripes' : 'none',
    mouth: plan == 'bird' ? 'beak' : plan == 'quad' || _w(all, 'bear|monkey') ? 'snout' : 'mouth',
    size: (baby
            ? (plan == 'bird' ? 0.4 : 0.45)
            : _w(all, 'giant|huge|tall|elephant')
                ? 1.15
                : const {'bird': 0.5, 'quad': 0.62, 'snake': 0.62, 'fish': 0.55, 'blob': 0.75}[plan] ?? 0.82)
        .toDouble(),
    headSize: baby ? 1.35 : space ? 1.2 : 1.0,
    body: body,
    belly: _colourOf(d, ['belly', 'tummy'], 1) ?? soft(body, dark ? 0.2 : 0.55),
    accent: _colourOf(d, ['horns?', 'antennae', 'beak', 'spots', 'stripes'], 1) ??
        (plan == 'quad' ? (dark ? soft(body, 0.3) : body * 0.62) : plan == 'bird' ? const C3(0.88, 0.58, 0.2) : const [C3(0.95, 0.7, 0.2), C3(0.95, 0.5, 0.75), C3(0.98, 0.9, 0.5)][h ~/ 7 % 3]),
    eyes: eyes ??
        [
          for (var i = 0; i < 2; i++)
            CreatureEye(robot || plan == 'blob' ? 'glow' : 'round',
                robot || plan == 'blob' ? const C3(0.3, 0.65, 1) : const C3(0.32, 0.2, 0.12), baby ? 1.3 : 1.1)
        ],
    wings: plan == 'bird' || _w(all, 'wings?|winged|dragon'),
    glow: _w(d, 'glows?|glowing') && eyes?.any((e) => e.kind == 'glow') != true || plan == 'blob',
    scarf: _colourOf(d, ['scarf', 'collar', 'towel'], 1),
  );
}

CharLook _personLook(String name, String about, {required bool female, required String age}) {
  final d = about.toLowerCase(), h = _hash(name);
  final child = age == 'child', old = age == 'old';
  final base = child ? (female ? CharLook.malli : CharLook.bala) : (female ? CharLook.grandma : CharLook.murugan);
  const cloth = [
    C3(0.2, 0.45, 0.7), C3(0.62, 0.22, 0.45), C3(0.15, 0.52, 0.48), C3(0.85, 0.42, 0.2), C3(0.42, 0.3, 0.62), C3(0.72, 0.2, 0.2), //
  ];
  final any = _colourOf(d, ['dress', 'saree', 'sari', 'clothes', 'gown', 'robe', 'uniform', 'suit', 'outfit']);
  final top = _colourOf(d, ['shirt', 'blouse', 't-shirt', 'vest', 'coat', 'jacket', 'top']) ?? any ?? cloth[h % cloth.length];
  final bottom = _colourOf(d, ['pavadai', 'skirt', 'veshti', 'dhoti', 'pants', 'trousers', 'shorts', 'lungi']) ??
      any ??
      (female ? (child ? cloth[(h ~/ 6) % cloth.length] : top) : child ? const C3(0.3, 0.3, 0.42) : const C3(0.95, 0.95, 0.92));
  final hair = _colourOf(d, ['hair', 'braids?', 'bun', 'ponytail', 'curls'], 2) ??
      (old ? const C3(0.88, 0.88, 0.86) : const C3(0.08, 0.06, 0.06));
  const skins = [C3(0.66, 0.45, 0.32), C3(0.55, 0.36, 0.24), C3(0.76, 0.56, 0.42), C3(0.48, 0.31, 0.2)];
  final skin = _w(d, 'dark skin|dark-skinned|dusky') ? skins[3] : _w(d, 'fair|light skin|pale') ? skins[2] : skins[(h ~/ 11) % 4];
  final hairStyle = child && female
      ? (_w(d, 'ponytail') ? 'ponytail' : _w(d, 'short hair|bob') ? 'bob' : _w(d, 'buns') ? 'buns' : _w(d, 'braids?|plaits?') ? 'braids' : const ['ponytail', 'bob', 'buns'][h % 3])
      : child
          ? (_w(d, 'spiky|messy|curly') ? 'spiky' : 'neat')
          : female
              ? ''
              : (_w(d, 'bald|balding') ? 'balding' : 'full');
  return recolour(base,
      skin: skin,
      hair: hair,
      top: top,
      bottom: bottom,
      accent: _colourOf(d, ['scarf', 'towel', 'shawl', 'border', 'dupatta', 'stripes']) ??
          // a boy's shirt is plain unless the script says striped
          (base.body == 'bala' && !_w(d, 'striped|stripes') ? top : null) ?? cloth[(h ~/ 3) % cloth.length],
      glasses: _w(d, 'glasses|spectacles'),
      bindi: female && !_w(d, 'no bindi'),
      moustache: !female && _w(d, 'moustache|mustache'),
      stick: _w(d, 'walking stick|stick|cane'),
      hairStyle: hairStyle,
      faceShape: _w(d, 'thin|slim|tall') ? 'oval' : _w(d, 'plump|fat|chubby') ? 'wide' : const ['round', 'oval'][h ~/ 5 % 2],
      eyes: _w(d, 'big eyes|wide eyes|large eyes') ? 'big' : 'normal',
      brows: _w(d, 'thick eyebrows|bushy eyebrows|thick brows') ? 'thick' : 'normal',
      flower: female && _w(d, 'flowers?|jasmine'),
      earrings: _w(d, 'earrings?') || (female && !child),
      dimples: _w(d, 'dimples?'));
}

/// female | male, and child | adult | old.
(bool, String) ageAndGender(String name, String about) {
  final d = '${about.toLowerCase()} ${name.toLowerCase()}';
  int first(String words) => RegExp('\\b($words)\\b').firstMatch(d)?.start ?? 1 << 20;
  final f = first("female|girl|woman|lady|mother|grandmother|grandma|aunt|aunty|queen|princess|wife|daughter|sister|she|her|witch|hen|cow");
  final m = first('male|boy|man|father|grandfather|grandpa|uncle|king|prince|husband|son|brother|he|his|wizard|headman|policeman|fisherman');
  final n = RegExp(r'\b(\d{1,4})[- ]?(?:years?|yrs?)?\b').firstMatch(d);
  final years = n == null ? null : int.parse(n.group(1)!);
  final age = _w(d, 'grandmother|grandfather|grandma|grandpa|old|elderly|ancient') && !_w(d, r'\d+[- ]years?[- ]old') || (years != null && years >= 60)
      ? 'old'
      : _w(d, 'girl|boy|child|kid|baby|puppy|kitten|chick|little') || (years != null && years <= 15)
          ? 'child'
          : 'adult';
  return (f < m, age);
}

const _enVoices = {
  'f child': ['af_jessica', 'af_aoede', 'af_river', 'af_nova', 'bf_lily'],
  'f adult': ['af_heart', 'af_sarah', 'af_nova', 'af_kore', 'bf_alice', 'af_alloy'],
  'f old': ['bf_isabella', 'bf_alice', 'af_nicole', 'af_sarah'],
  'm child': ['am_liam', 'am_eric', 'am_echo'],
  'm adult': ['am_michael', 'am_adam', 'am_eric', 'bm_daniel', 'am_echo', 'bm_lewis'],
  'm old': ['bm_lewis', 'bm_daniel', 'am_michael'],
};
const _taVoices = {
  'f child': ['Zephyr', 'Laomedeia', 'Autonoe', 'Callirrhoe', 'Despina'],
  'f adult': ['Kore', 'Despina', 'Erinome', 'Pulcherrima', 'Callirrhoe', 'Achernar'],
  'f old': ['Vindemiatrix', 'Sulafat', 'Achernar'],
  'm child': ['Sadachbia', 'Zubenelgenubi', 'Umbriel'],
  'm adult': ['Orus', 'Iapetus', 'Alnilam', 'Schedar', 'Sadaltager', 'Umbriel'],
  'm old': ['Rasalgethi', 'Enceladus', 'Schedar'],
};

String _unused(List<String> pool, Iterable<String> used) {
  final u = used.toList();
  return ([...pool]..sort((a, b) {
          final x = u.where((v) => v == a).length, y = u.where((v) => v == b).length;
          return x != y ? x.compareTo(y) : pool.indexOf(a).compareTo(pool.indexOf(b));
        }))
      .first;
}

/// Gives a character a voice nobody in [cast] has, when there is one left.
void _voices(GoldenCharacter c, CastBook cast, {required bool female, required String age, required bool creature}) {
  final k = '${female ? 'f' : 'm'} $age';
  c
    ..enVoice = _unused(_enVoices[k]!, cast.all.map((x) => x.enVoice))
    ..taVoice = _unused(_taVoices[k]!, cast.all.map((x) => x.taVoice))
    ..enSpeed = age == 'old' ? 0.9 : age == 'child' ? (creature ? 1.14 : 1.05) : 1.0;
}

String _style(String name, String about, String species, bool female, String age) {
  final a = about.replaceAll(RegExp(r'\s+'), ' ').replaceFirst(RegExp(r'^(female|male)?,?\s*(human)?\s*-?\s*', caseSensitive: false), '').trim();
  final who = species == 'person'
      ? '${age == 'old' ? 'an old' : 'a'} Tamil ${age == 'child' ? (female ? 'girl' : 'boy') : (female ? 'woman' : 'man')}'
      : species == 'voice' ? 'a voice' : 'a ${age == 'child' ? 'small, cute ' : ''}talking ${const {'bird': 'bird', 'quad': 'animal', 'blob': 'spirit', 'snake': 'snake', 'fish': 'fish'}[species] ?? 'creature'}';
  return '$who, natural and expressive${a.isEmpty ? '' : ' (${_cut(a, 90)})'}';
}

/// Makes a new character from the words of the script, by rules (no internet).
GoldenCharacter characterFromWords(String name, String about, CastBook cast) {
  final species = speciesOf(name, about);
  final (female, age) = ageAndGender(name, about);
  final d = about.toLowerCase();
  final ch = GoldenCharacter(
    name: name,
    kind: species == 'voice' ? 'voice' : 'person',
    look: switch (species) {
      'person' => _personLook(name, about, female: female, age: age),
      'voice' => CharLook.malli,
      _ => CharLook.ofCreature(_creature(name, about, species)),
    },
    expr: _w(d, 'angry|bossy|strict|grumpy|evil|cruel')
        ? 'angry'
        : _w(d, 'worried|scared|afraid|shy|sad|nervous')
            ? 'worried'
            : _w(d, 'curious|surprised|excited') ? 'surprised' : _w(d, 'sarcastic|proud|clever|naughty|smug') ? 'smug' : 'smile',
    taStyle: _style(name, about, species, female, age),
    voiceFx: species == 'voice' ? 'room' : '',
  );
  _voices(ch, cast, female: female, age: age, creature: species != 'person' && species != 'voice');
  return ch;
}

/// Reads Gemini's answer for [name]; anything missing or wrong keeps the
/// rule-made choice, and the voices always come from the app's own lists.
GoldenCharacter characterFromAnswer(String name, String about, Map j, CastBook cast) {
  final base = characterFromWords(name, about, cast);
  final type = '${j['type']}';
  if (!const {'person', 'creature', 'voice'}.contains(type)) return base;
  final g = j['gender'], a = j['age'];
  final (f0, a0) = ageAndGender(name, about);
  final female = g == 'female' ? true : g == 'male' ? false : f0;
  final age = const {'child', 'adult', 'old'}.contains(a) ? a as String : a0;
  var look = base.look;
  if (type == 'creature' && j['creature'] is Map) {
    look = CharLook.ofCreature(CreatureLook.fromJson(j['creature'] as Map));
  } else if (type == 'person' && j['person'] is Map) {
    final p = Map<String, Object?>.from(j['person'] as Map);
    p.remove('creature');
    final b = _personLook(name, about, female: female, age: age);
    C3 c(String k, C3 d) =>
        p[k] is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(p[k] as String) ? c3Of(p[k] as String) : d;
    bool? flag(String k) => p[k] is bool ? p[k] as bool : null;
    String? one(String k, Set<String> ok) => ok.contains(p[k]) ? p[k] as String : null;
    look = recolour(b,
        skin: c('skin', b.skin),
        hair: c('hair', b.hair),
        top: c('top', b.top),
        bottom: c('bottom', b.bottom),
        accent: c('accent', b.accent),
        glasses: flag('glasses'),
        bindi: flag('bindi'),
        moustache: flag('moustache'),
        stick: flag('stick'),
        flower: flag('flower'),
        earrings: flag('earrings'),
        dimples: flag('dimples'),
        hairStyle: one('hair_style', switch (b.body) {
          'malli' => const {'braids', 'ponytail', 'bob', 'buns'},
          'bala' => const {'spiky', 'neat'},
          'murugan' => const {'balding', 'full'},
          _ => const {},
        }),
        faceShape: one('face', const {'round', 'oval', 'wide'}),
        eyes: one('eyes', const {'normal', 'big', 'small', 'almond'}),
        brows: one('brows', const {'normal', 'thick'}));
  }
  if (type != 'voice' && type == 'creature' && look.creature == null) return base;
  if (type == 'person' && look.creature != null) return base;
  const faces = {'smile', 'surprised', 'worried', 'angry', 'smug'};
  final style = '${j['speaks'] ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
  final out = GoldenCharacter(
    name: name,
    kind: type == 'voice' ? 'voice' : 'person',
    look: look,
    expr: faces.contains(j['usual_face']) ? j['usual_face'] as String : base.expr,
    taStyle: style.isEmpty ? base.taStyle : _cut(style, 160),
    voiceFx: type == 'voice' ? 'room' : '',
  );
  _voices(out, cast, female: female, age: age, creature: type == 'creature');
  return out;
}

/// The prompt that asks Gemini to design [name]. [now] and [change]: the look so
/// far and what Karthik wants different.
String characterPrompt(String name, String about, {GoldenCharacter? now, String change = '', bool photo = false}) => '''You design one new character for a 2D cartoon (an Indian village mystery comedy, warm colours) as JSON. The app draws it from your choices.
Name: "$name"
Description from the script: "${about.isEmpty ? 'none: choose something that suits the name' : about}"
${now == null || change.isEmpty ? '' : 'The design now: ${now.look.creature == null ? lookToJson(now.look) : now.look.creature!.toJson()}\nChange ONLY this and keep everything else the same: "$change"\n'}${photo ? 'The photo shows the real animal: take its true colours, markings, ears, tail and proportions from it, unless the description says otherwise. Ignore it if it shows something else.\n' : ''}Rules:
- Follow every detail of the description (colours, eyes, clothes). An original design: never copy a known film or cartoon character.
- "type": "person" (a human), "creature" (alien, animal, bird, robot, monster, ghost...) or "voice" (never seen).
- "gender": female or male. "age": child, adult or old. "usual_face": smile, surprised, worried, angry or smug.
- "speaks": how the voice should sound, in one short English sentence.
- Colours are "#rrggbb".
- For a person give "person": {"skin","hair","top","bottom","accent" (colours; accent = scarf or border),
  "hair_style" (girl: braids|ponytail|bob|buns, boy: spiky|neat, man: balding|full), "face": round|oval|wide,
  "eyes": normal|big|small|almond, "brows": normal|thick, "glasses","bindi","moustache","stick","flower","earrings","dimples": true/false}
- For a creature give "creature": {"plan": biped (stands like a person)|bird|quad (four legs)|blob (floating ghost)|snake|fish,
  "head": round|egg|wide, "head_size": 0.7-1.6 (a baby 1.35), "size": 0.25-1.3 (1 = as tall as a grown-up, a baby bird 0.4),
  "body","belly","accent" (colours; accent = beak, horns, antennae tips, pattern),
  "eyes": 1 to 5 of {"kind": round|cat|star|spiral|glow|button, "color", "size": 0.5-1.6} from left to right (each may be different),
  "ears": none|cat|floppy|pointed|round, "top": none|antennae|horns|crest|tuft, "tail": none|short|long|bushy|feather,
  "pattern": none|spots|stripes, "mouth": mouth|beak|snout, "wings": true/false, "glow": true/false, "scarf": colour or null}
Answer with ONLY the JSON: {"type": "...", "gender": "...", "age": "...", "usual_face": "...", "speaks": "...", "person" or "creature": {...}}''';
