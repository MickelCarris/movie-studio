// Turns a script (the StoryForge format) into a Golden Seed episode: shots,
// places, camera, faces and a full sound plan, in the Episode 1 style.
// Works offline by rules; Gemini can refine the choices (see director.dart),
// but whatever it says is checked against what the app can draw.
//
// Script format:
//   CHARACTERS (not spoken)            <- optional, skipped
//   - Malli - girl ...
//   SCENE 1 - Night. Village well, moonlight.
//   [Malli walks into the forest]      <- what we see (a silent shot)
//   Narrator: Sixty years ago...       <- a spoken line
//   Malli: A seed...
import 'dart:math' as math;

import 'cast.dart';
import 'episode.dart';
import 'audio.dart' show soundNames;
import 'gestures.dart' show gestureBook;
import 'drama.dart';
import 'stage.dart' show stageBook, stageThings;
import 'stage_acts.dart';
import 'stage_scary.dart' show scaryFor, scaryWords;
import 'stage_tale.dart' show taleFor;
import 'sense.dart';
import 'stage_daily.dart' show dailyFor;
import 'director.dart' show Beat, Directions, lineKey;
import 'props.dart' show propBook;
import 'scenes.dart';
import 'real.dart' show Motion;
import 'rich_places.dart' show richPlaces;
import 'scenes5.dart' show giveThings;
import 'scenes6.dart' show builtInGestures, cameraIn, faceIn;

class ScriptItem {
  final String? speaker; // null = a [what we see] line
  final String text;
  final String how; // the note beside the name: "(shocked)", "(whispers, zoom in)"
  const ScriptItem(this.speaker, this.text, [this.how = '']);
}

class ScriptScene {
  final String heading;
  final List<ScriptItem> items = [];
  final bool dark; // told with hard light and shadow (see drama.dart)
  ScriptScene(this.heading, [this.dark = false]);
}

class ParsedScript {
  final String title;
  final List<ScriptScene> scenes;
  final List<String> problems;
  final Map<String, String> characters; // from the CHARACTERS list: name -> how they look
  ParsedScript(this.title, this.scenes, this.problems, [this.characters = const {}]);
}

ParsedScript parseScript(String text, {String title = 'New episode'}) {
  final scenes = <ScriptScene>[];
  final problems = <String>[];
  final characters = <String, String>{};
  var inCharacters = false, dark = false;
  for (var raw in text.split('\n')) {
    final line = raw.trim().replaceAll(RegExp(r'^\*+|\*+$'), '').trim();
    if (line.isEmpty) continue;
    if (RegExp(r'^(TITLE|Title)\s*[:\-]').hasMatch(line)) {
      title = line.replaceFirst(RegExp(r'^(TITLE|Title)\s*[:\-]\s*'), '').trim();
      continue;
    }
    final style = RegExp(r'^STYLE\s*[:\-]\s*(.+)$', caseSensitive: false).firstMatch(line);
    if (style != null) {
      dark = RegExp(r'dark|suspense|thriller|death note', caseSensitive: false).hasMatch(style.group(1)!);
      continue;
    }
    if (RegExp(r'^CHARACTERS', caseSensitive: false).hasMatch(line)) {
      inCharacters = true;
      continue;
    }
    final sm = RegExp(r'^(SCENE|Scene)\s*\d*\s*[-:.–—]?\s*(.*)$').firstMatch(line);
    if (sm != null) {
      inCharacters = false;
      // "Dark style" is how it is told, not where it is: a day stays a day
      final own = darkStyle(sm.group(2)!);
      scenes.add(ScriptScene(sm.group(2)!.replaceAll(RegExp(r'[,.;]?\s*\b(dark|suspense|thriller|death note) style\b\.?', caseSensitive: false), '').trim(), dark || own));
      continue;
    }
    if (inCharacters) {
      // "- Ravi - male, human - 12-year-old boy...", "Ravi: a boy", "Ravi (a boy)"
      final cm = RegExp(r"^[-•*]?\s*([A-Za-z][A-Za-z0-9 .'’]{0,30}?)\s*(?:\s[-–—]\s*|:\s*|\((?=.*\)$))(.+?)\)?$").firstMatch(line);
      if (cm != null && (line.startsWith('-') || scenes.isEmpty)) {
        characters[cm.group(1)!.trim().replaceAll('’', "'")] = cm.group(2)!.trim();
        continue;
      }
      if (line.startsWith('-')) {
        final only = line.replaceFirst(RegExp(r'^-\s*'), '').trim();
        if (only.isNotEmpty && only.length <= 30) characters[only] = '';
        continue;
      }
    }
    if (line.startsWith('[') || line.startsWith('(')) {
      inCharacters = false;
      final t = line.replaceAll(RegExp(r'^[\[(]+|[\])]+$'), '').trim();
      if (scenes.isEmpty) scenes.add(ScriptScene(''));
      if (t.isNotEmpty) scenes.last.items.add(ScriptItem(null, t));
      continue;
    }
    // "Music: scary" is not somebody speaking
    if (RegExp(r'^(?:background )?(?:music|bgm)\s*:', caseSensitive: false).hasMatch(line)) {
      inCharacters = false;
      if (scenes.isEmpty) scenes.add(ScriptScene(''));
      scenes.last.items.add(ScriptItem(null, line));
      continue;
    }
    final dm = RegExp(r"^([A-Za-z][A-Za-z0-9 .'\-]{0,30}?)\s*(\([^)]*\))?\s*:\s*(.+)$").firstMatch(line);
    if (dm != null) {
      inCharacters = false;
      if (scenes.isEmpty) scenes.add(ScriptScene(''));
      var spoken = dm.group(3)!.trim().replaceAll(RegExp(r'^["“”]+|["“”]+$'), '').trim();
      // Stage directions inside a line are not spoken.
      spoken = spoken.replaceAll(RegExp(r'\[[^\]]*\]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (spoken.isNotEmpty) scenes.last.items.add(ScriptItem(dm.group(1)!.trim(), spoken, (dm.group(2) ?? '').replaceAll(RegExp(r'[()]'), '').trim()));
      continue;
    }
    if (!inCharacters) problems.add('Not understood (skipped): "$line"');
  }
  if (scenes.every((s) => s.items.isEmpty)) problems.add('No scenes or lines found in the script.');
  return ParsedScript(title, scenes, problems, characters);
}

bool _has(String s, List<String> words) {
  final l = ' ${s.toLowerCase()} ';
  return words.any((w) => RegExp('\\b${RegExp.escape(w)}').hasMatch(l));
}

bool _isNight(String s) => _has(s, ['night', 'midnight', 'moon', 'dark', 'evening', 'dusk', 'sunset', 'late']);

/// Which drawn place fits a scene heading (falls back on day/night).
String placeFor(String heading) {
  final h = heading;
  final night = _isNight(h);
  // a place from the Drawings library, named in the heading (longest name first)
  final drawn = propBook.values.where((p) => p.isPlace).map((p) => p.name).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final n in drawn) {
    if (h.toLowerCase().contains(n)) return 'drawn:$n';
  }
  // the detailed places (Episode 4 on)
  if (_has(h, ['tree world', 'inside the tree', 'world inside', 'in the tree'])) return 'tree_world';
  if (_has(h, ['tree door', 'door in the tree', 'trunk door', 'door of the tree'])) return night ? 'tree_door_night' : 'tree_door';
  if (!_has(h, ['square', 'shop', 'house']) &&
      (_has(h, ['beside the tree', 'by the tree', 'at the tree', 'under the tree', 'near the tree', 'outside the tree', 'in front of the tree', 'before the tree', 'beside the golden tree', 'in front of the golden tree', 'under the golden tree', 'near the golden tree', 'at the golden tree']) ||
          _has(h, ['tree']) && _has(h, ['bark', 'trunk']))) {
    return night ? 'tree_door_night' : 'tree_door';
  }
  if (_has(h, ['shop', 'store', 'stall', 'moneylender', 'kandasamy'])) return 'shop';
  if (_has(h, ["murugan's", 'murugan house', "headman's", 'headman house', 'office'])) return 'murugan_room';
  if (night && _has(h, ["malli's house", "malli's home", 'outside the house', 'doorstep', 'courtyard'])) return 'malli_night';
  if (_has(h, ['forest', 'wood', 'jungle', 'eye stone', 'stone', 'trees'])) return night ? 'forest_night' : 'forest';
  if (_has(h, ['kitchen', 'stove', 'cooking'])) return night ? 'kitchen' : 'kitchen_day';
  if (_has(h, ['bedroom', 'bed', 'window', 'room', 'sleep'])) {
    return _has(h, ['morning', 'day', 'sunlight', 'sunrise', 'noon', 'afternoon']) ? 'bedroom_day' : 'bedroom';
  }
  if (_has(h, ['lane', 'street', 'road', 'path', 'alley'])) return 'lane';
  if (_has(h, ['house', 'home', 'hut', 'inside', 'grandma'])) return night ? 'kitchen' : 'kitchen_day';
  if (_has(h, ['well'])) return 'village_night';
  if (_has(h, ['square', 'golden tree', 'tree', 'temple', 'market', 'crowd', 'headman'])) {
    return night ? 'square_eve' : 'square';
  }
  if (_has(h, ['village'])) return night ? 'village_night' : 'square';
  return night ? 'village_night' : 'square';
}

/// Places that need their own drawing even when a general word (inside, room,
/// house, stone) would match: "Inside the alien ship" is not a kitchen.
final _newPlace = RegExp(
    r'\b(ships?|spaceships?|outer space|planet|school|classroom|palace|castle|beach|river|sea|ocean|lake|waterfall|hospital|clinic|'
    r'train|bus|cave|mountain|laborator(y|ies)|lab|farm|field|boat|island|desert|city|airport|police|station|cinema|'
    r'theatre|restaurant|hotel|park|playground|library|museum|bridge|rooftop|roof|cellar|basement|tunnel|prison|jail|moon base|'
    r'nest)\b',
    caseSensitive: false);

/// True when a scene heading names a place the app can draw (otherwise
/// [placeFor] falls back on the village square or the village at night).
bool placeKnown(String heading) => placeFor(heading).startsWith('drawn:') || !_newPlace.hasMatch(heading) && _has(heading, [
      'tree world', 'inside the tree', 'world inside', 'in the tree', 'tree door', 'door in the tree', 'trunk door',
      'door of the tree', 'shop', 'store', 'stall', 'moneylender', 'kandasamy', "murugan's", 'murugan house',
      "headman's", 'headman house', 'office', "malli's house", "malli's home", 'outside the house', 'doorstep',
      'courtyard', 'forest', 'wood', 'jungle', 'eye stone', 'stone', 'trees', 'kitchen', 'stove', 'cooking', 'bedroom',
      'bed', 'window', 'room', 'sleep', 'lane', 'street', 'road', 'path', 'alley', 'house', 'home', 'hut', 'inside',
      'grandma', 'well', 'square', 'golden tree', 'tree', 'temple', 'market', 'crowd', 'headman', 'village',
    ]);

/// The music a script line asks for: "[Scary music]", "[Music: sad]", "[Chase
/// music starts]", "[Music stops]" -> scary | chase | sad | happy | funny |
/// magic | none; '?' for music the app doesn't know; null if it isn't about music.
String? musicNote(String text) {
  final l = text.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (RegExp(r'\bmusic ?box\b').hasMatch(l)) return null;
  if (RegExp(r'^(?:complete |total |sudden |dead )?silence$').hasMatch(l)) return 'none';
  if (l.split(' ').length > 8 || !RegExp(r'^(?:background )?(?:music|bgm)\b|\b(?:music|bgm)(?: (?:starts?|begins?|plays?|playing|rises?|builds?|swells?|stops?|ends?|fades?(?: out| in)?|here|now|on|off|again|continues?|gets? louder|in the background))*$').hasMatch(l)) return null;
  // somebody making music is something to see
  if (RegExp(r'\b(?:dances?|listens?|hears?|sings?|plays? (?:the|a|some)|turns?)\b').hasMatch(l)) return null;
  bool has(String w) => RegExp('\\b(?:$w)').hasMatch(l);
  if (has(r'stops?\b|ends?\b|off\b|none\b|no music|without|silen|fades? out|fades?$')) return 'none';
  if (has('chas|running|escape|fast')) return 'chase';
  if (has('scar|horror|creep|eerie|spook|haunt|fear|terrif|terror|fright|suspens|tens|thrill|myster|dark|ghost|danger|sinister')) return 'scary';
  if (has('sad|emotion|sorrow|cry|tear|melanchol|lonely')) return 'sad';
  if (has('happ|joy|cheer|warm|celebrat|gentle|soft')) return 'happy';
  if (has('fun|comed|comic|silly|playful')) return 'funny';
  if (has('magic|wonder|dream|fantasy|golden')) return 'magic';
  return '?';
}

/// The mood of a scene, for its music: eerie | funny | sad | happy | magic.
String sceneMood(String heading, List<String> lines, bool night) {
  final all = '${heading.toLowerCase()} ${lines.join(' ').toLowerCase()}';
  int count(List<String> ws) => ws.where((w) => all.contains(w)).length;
  final score = {
    'funny': count(['snack', 'murukku', 'who is', 'forgot', 'genius', 'debt', 'rupees', 'ladle', 'pays', 'paid', 'obviously', 'joke', 'laugh', 'silly', 'again?']),
    'sad': count(['tear', 'cry', 'cries', 'miss you', 'forget', 'lost', 'alone', 'sorry', 'goodbye', 'never see']),
    'happy': count(['jump for joy', 'celebrate', 'hug', 'happy', 'together', 'welcome back', 'remember', 'thank you', 'half for you']),
    'magic': count(['glow', 'golden', 'magic', 'sparkle', 'tree world', 'inside the tree', 'lights', 'shimmer']),
    'eerie': count(['shadow', 'dark', 'eye', 'whisper', 'trapped', 'nobody', 'strange', 'wrong', 'scream', 'afraid', 'frightened']) + (night ? 1 : 0),
  };
  var best = 'eerie';
  var top = score['eerie']!;
  for (final e in score.entries) {
    if (e.value > top) {
      best = e.key;
      top = e.value;
    }
  }
  return top == 0 ? 'eerie' : best;
}

/// Words the English voices can't say well (they belong in the Tamil version).
const notEnglish = ['ayyo', 'anna', 'akka', 'paati', 'thatha', 'appa', 'amma', 'macha', 'machan', 'crore', 'lakh', 'aiyo', 'enna', 'seri'];

/// Background for close-ups in a place (the blurred copy of the same place).
String cuBackground(String place) => place == 'village_night' && !richPlaces ? 'lane' : place;

class PlanResult {
  final Episode episode;
  final List<String> notes; // things the user should know (missing characters...)
  final List<String> newPlaces; // scene headings the app has no drawing for
  final List<String> newActions; // [what we see] lines it can't act yet
  final Map<String, String> lines; // shot id -> the piece of the script it shows
  final Map<String, List<String>> lineShots; // lineKey -> the shots of that line
  PlanResult(this.episode, this.notes, {this.newPlaces = const [], this.newActions = const [], this.lines = const {}, this.lineShots = const {}});
}

/// Words of trouble: only then do people look worried or angry of themselves.
final _trouble = RegExp(r"\b(?:afraid|scared|sorry|fear|help|dark|darkness|night|shadows?|ghosts?|alone|gone|lost|missing|dies?|died|dead|death|danger(?:ous)?|careful|run|hide|behind|strangers?|nobody|curse[ds]?|cry|crying|cried|blood|kill(?:ed)?|screams?|warn(?:ed|ing)?|wrong|trouble|sick|hurts?|pain|sad|stolen?|stole|thief|never|don't|no|not|must|remember|leave|taken|broken?|lie|lied|liar|enemy)\b");
final _warm = RegExp(r"\b(?:wow|yay|haha|hello|hi|good morning|lovely|beautiful|pretty|nice|great|yummy|tasty|sweet|happy|love|dear|darling|little ones?|my child|come here|thank|thanks|welcome|well done|done|finally|brilliant|best|handsome|smart|shin(?:e|es|ing)|fun|play|gift|laugh|wonderful|super|congratulations)\b");

String _exprFor(String line, GoldenCharacter ch) {
  final l = line.toLowerCase().replaceAll('’', "'"), trouble = _trouble.hasMatch(l);
  if (_has(l, ['afraid', 'scared', 'sorry', "don't", 'never', 'fear', 'help', 'no!', 'remember'])) return 'worried';
  if (_has(l, ['who took', 'who wrote', 'how dare', 'thief', 'stop it', 'get out', 'stole'])) return 'angry';
  if (_warm.hasMatch(l) && !trouble) return 'smile';
  if (_has(l, ['please'])) return trouble ? 'worried' : 'smile';
  if (line.contains('!') || RegExp(r'^\W*\w+\?').hasMatch(line) || line.trim().startsWith('...')) return 'surprised';
  // an ordinary line is said with an ordinary face, whoever says it
  final own = !trouble && const {'worried', 'angry'}.contains(ch.expr) ? 'blank' : ch.expr;
  if (line.contains('?')) return own == 'angry' ? 'surprised' : own;
  return own;
}

/// Builds the shot list and sound plan from a script, by rules.
/// [props]: names of the drawings in the library (a [what we see] line that
/// names one shows it).
PlanResult planEpisode(ParsedScript script, CastBook cast, {Set<String> props = const {}, Directions directed = const {}}) {
  cast = castOfScript(script, cast);
  final told = withNames(script.scenes, cast); // "she" and "the copy" by their names
  final tale = ShadowTale();
  final inTree = <String>{}; // held inside the tree
  final lineShots = <String, List<String>>{};
  final shots = <Shot>[];
  final notes = <String>[...script.problems];
  final newPlaces = <String>[], newActions = <String>[];
  final lines = <String, String>{};
  final sound = <Map<String, Object>>[];
  var n = 0;
  String id() => 'g${(++n).toString().padLeft(3, '0')}';
  final missing = <String>{};
  String? lastShot;
  String? twin; // who has a look-alike in this story

  for (var si = 0; si < script.scenes.length; si++) {
    // lines about the music are heard, not seen
    final sc = ScriptScene(script.scenes[si].heading, script.scenes[si].dark), asked = <ScriptItem, String>{}, cues = <(int, String)>[];
    String? wanted;
    final written = <ScriptItem, String>{}; // the line as the user wrote it
    for (var k = 0; k < told[si].items.length; k++) {
      final it = told[si].items[k];
      if (it.speaker == null) written[it] = script.scenes[si].items[k].text;
      final m = it.speaker == null ? musicNote(it.text) : null;
      if (m == null) {
        if (wanted != null) asked[it] = wanted;
        wanted = null;
        sc.items.add(it);
      } else if (m == '?') {
        notes.add('Scene ${si + 1}: "[${it.text}]": the app can play scary, chase, sad, happy, funny or magic music, or stop it. This line is left out.');
      } else {
        wanted = m;
      }
    }
    if (sc.items.isEmpty) continue;
    final place = placeFor(sc.heading);
    final night = place == 'village_night' || place == 'square_eve' || place == 'bedroom' || place == 'kitchen' || place == 'forest_night';
    final first = shots.length;
    // Conversations: the first person to speak in a scene looks right, the next
    // one left, and so on, so they face each other across the cuts.
    final side = <String, double>{};
    var talk = 0, beats = 0;
    String? lastLook; // the last strong look in a dark scene
    final talkers = {
      for (final it in sc.items)
        if (cast.byName(it.speaker)?.kind == 'person') cast.byName(it.speaker)!.name
    }.length;
    // Who is in the scene (characters with a body), for wide shots.
    final present = <String>[];
    final arrives = <String>{}; // shown entering later: not standing there at the start
    for (final it in sc.items) {
      if (it.speaker == null && _has(it.text, ['runs in', 'run in', 'walks in', 'enters', 'arrives', 'comes in', 'into the', 'flies in'])) {
        for (final c in cast.all) {
          if (RegExp('\\b${RegExp.escape(c.name)}\\b', caseSensitive: false).hasMatch(it.text) &&
              !present.contains(c.name)) {
            arrives.add(c.name);
          }
        }
      }
      final ch = cast.byName(it.speaker);
      // The crow arrives in his own shots; he is not standing there from the start.
      if (ch != null && ch.kind == 'person' && !present.contains(ch.name) && !arrives.contains(ch.name)) {
        present.add(ch.name);
      }
    }
    final flashback = _has(sc.heading, ['years ago', 'long ago', 'flashback', 'memory of', 'the past']);
    // everyone the scene names, for "they" and "everyone"
    final folk = [
      ...present,
      for (final it in sc.items)
        if (it.speaker == null)
          for (final m in RegExp("\\b(?:${_names(cast)})\\b", caseSensitive: false).allMatches(it.text))
            if (cast.byName(m.group(0)) case final c? when c.kind == 'person') c.name
    ].toSet().toList();
    final startsWithSee = sc.items.isNotEmpty && sc.items.first.speaker == null;
    if (!startsWithSee) {
      shots.add(Shot(id(), 'establish', dur: 3.0, ex: {'place': place, 'who': present.take(3).toList()}));
    }
    if (!placeKnown(sc.heading)) {
      newPlaces.add(sc.heading);
      notes.add('Scene ${si + 1} ("${sc.heading}"): the app has no drawing of this place yet, so it uses '
          '${place == 'square' ? 'the village square' : 'the village at night'}. Name a known place, or add one.');
    }
    // "Inside the Tree World; outside, Valli waits at the tree": some are out there
    // somebody outside the window, or a face in a leaf: they are not in the room
    final doubles = [for (final c in cast.all) if (c.look.stare && sc.items.any((i) => i.speaker == c.name || i.speaker == null && namesIn(i.text, cast).contains(c.name))) c.name];
    final knock = sc.items.any((i) => i.speaker == null && _has(i.text, ['knock', 'tap']) && _has(i.text, ['window']));
    final visitor = knock ? doubles.firstOrNull : null, beyond = <String>{}, leaves = <String>{};
    if (visitor != null) {
      beyond.add(visitor);
      present.remove(visitor);
      folk.remove(visitor);
    }
    // "Bala's room": it is his, so he is in it
    if (folk.where((n) => !doubles.contains(n)).isEmpty) {
      for (final n in namesIn(sc.heading, cast)) {
        if (cast.byName(n)?.kind == 'person' && RegExp("\\b${RegExp.escape(n)}'s\\b").hasMatch(sc.heading)) {
          folk.insert(0, n);
          if (!present.contains(n)) present.add(n);
        }
      }
    }
    // someone whose face is only in a leaf is not standing there
    for (final i in sc.items) {
      if (i.speaker == null && _has(i.text, ['leaf']) && _has(i.text, ['face'])) leaves.addAll([for (final n in namesIn(i.text, cast)) if (RegExp("\\b${RegExp.escape(n)}'s face").hasMatch(i.text)) n]);
    }
    present.removeWhere(leaves.contains);
    folk.removeWhere(leaves.contains);
    String? lastOne, handOf;
    final feels = <String, String>{}; // how an action left someone: "looks sad"
    final vanished = <String>{};
    var stamped = shots.length, lostWas = <String>{};
    // what the story has done so far shows in every picture after it
    void stamp() {
      for (; stamped < shots.length; stamped++) {
        final o = shots[stamped], lost = {...tale.lost, ...lostWas}, v = o.kind == 'cu' ? tale.veins[o.speaker] : null;
        if (lost.isEmpty && v == null) continue;
        shots[stamped] = Shot(o.id, o.kind, dur: o.dur, speaker: o.speaker, line: o.line, ex: {...o.ex, if (lost.isNotEmpty) 'noShadow': lost.toList(), if (v != null) 'veins': v});
      }
      lostWas = {};
    }

    final scenePlace = place, outside = <String>{};
    List<String> peopleIn(String x) => [
          for (final m in RegExp("\\b(?:${_names(cast)})\\b", caseSensitive: false).allMatches(x))
            if (cast.byName(m.group(0))?.kind == 'person') cast.byName(m.group(0))!.name
        ];
    if (scenePlace == 'tree_world') {
      final o = RegExp(r'\boutside\b.*', caseSensitive: false).firstMatch(sc.heading)?.group(0);
      if (o != null) outside.addAll(peopleIn(o));
    }
    for (var it in sc.items) {
      stamp();
      final key = it.speaker == null ? lineKey(si, written[it] ?? it.text) : '';
      // asked for before the first line: from the very start of the scene
      if (asked[it] case final m?) cues.add((identical(it, sc.items.first) ? first : shots.length, m));
      var place = scenePlace;
      if (it.speaker == null) {
        var see = it.text;
        final where = RegExp(r'^(outside|inside)\b[^,.;]*,\s+', caseSensitive: false).firstMatch(see);
        if (scenePlace == 'tree_world') {
          final them = peopleIn(see);
          if (where != null) {
            where.group(1)!.toLowerCase() == 'outside' ? outside.addAll(them.take(1)) : outside.removeAll(them.take(1));
            see = see.substring(where.end);
          }
          if (them.isNotEmpty && outside.contains(them.first)) place = night ? 'tree_door_night' : 'tree_door';
        }
        // the look-alike, by whatever name the script calls her
        final like = RegExp("\\b(?:a|the|another) (?:girl|boy|man|woman|child|person) who looks (?:exactly |just )?like (?:her|him|(${_names(cast)}))\\b", caseSensitive: false).firstMatch(see);
        if (like != null) {
          twin = like.group(1) == null ? peopleIn(see.substring(0, like.start)).lastOrNull ?? twin : cast.byName(like.group(1))!.name;
          if (twin != null) see = see.replaceRange(like.start, like.end, 'the second $twin');
        }
        final second = RegExp("\\b(?:second|fake|false)\\s+(${_names(cast)})\\b", caseSensitive: false).firstMatch(see);
        if (second != null) twin = cast.byName(second.group(1))!.name;
        if (twin != null) {
          see = see
              .replaceAll(RegExp(r"\bboth (?:girls|boys|of them)\b", caseSensitive: false), '$twin and the second $twin')
              .replaceAll(RegExp(r"\b(?<!where )the (?:look-?alike|copy|double|copy girl|copy boy|false girl|girl|boy)\b", caseSensitive: false), 'the second $twin')
              .replaceAll(RegExp('\\b(?:the )?real $twin\\b', caseSensitive: false), twin);
        }
        if (see != it.text) it = ScriptItem(null, see);
      } else if (outside.contains(cast.byName(it.speaker)?.name)) {
        place = night ? 'tree_door_night' : 'tree_door';
      }
      // "[Close-up of Malli's eyes]"
      if (it.speaker == null && dramaIn(it.text) == 'eyes' && peopleIn(it.text).length == 1) {
        final who = peopleIn(it.text).first;
        shots.add(Shot(id(), 'cu', dur: 1.6, ex: {'bg': cuBackground(place), 'who': who, 'expr': faceIn(it.text) ?? _exprFor(it.text, cast.byName(who)!), 'drama': 'eyes'}));
        lastLook = 'eyes';
        continue;
      }
      if (it.speaker == null) {
        // every action in the line gets its moment, in the order it is written
        if (!_has(it.text, ['stick', 'vanish', 'returns', 'salute', 'vein'])) tale.hear(it.text, [for (final n in namesIn(it.text, cast)) if (cast.byName(n)?.kind == 'person') n]);
        final cam = cameraIn(it.text);
        StageCue? taleOf(String b) {
          final p = namesIn(b, cast)..removeWhere((n) => cast.byName(n)?.kind != 'person');
          p.sort((a, z) => b.toLowerCase().indexOf(a.toLowerCase()).compareTo(b.toLowerCase().indexOf(z.toLowerCase())));
          final cue = taleFor(b, people: p, present: folk, visitor: visitor ?? doubles.firstOrNull, outside: beyond, lastOne: lastOne, place: place);
          return cue != null && cue.who.every((n) => cast.byName(n) != null) ? cue : null;
        }

        StageCue? dailyOf(String b) {
          final p = [for (final n in namesIn(b, cast)) if (cast.byName(n)?.kind == 'person') n]
            ..sort((a, z) => b.toLowerCase().indexOf(a.toLowerCase()).compareTo(b.toLowerCase().indexOf(z.toLowerCase())));
          final named = [...props.where((n) => propBook[n]?.isPlace != true), ...giveThings, ...stageThings].where((n) => RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false).hasMatch(b) && !const {'well', 'wall', 'hole', 'rope'}.contains(n)).toList()
            ..sort((a, z) => z.length.compareTo(a.length));
          final cue = dailyFor(b, people: p, present: [if (lastOne != null && folk.contains(lastOne) && !beyond.contains(lastOne)) lastOne, for (final n in folk) if (!beyond.contains(n) && n != lastOne) n], crow: namesIn(b, cast).where((n) => cast.byName(n)?.kind == 'crow').firstOrNull, thing: named.firstOrNull, place: _has(sc.heading, ['well']) ? 'well' : place, night: _isNight(sc.heading));
          return cue != null && cue.who.every((n) => cast.byName(n) != null) ? cue : null;
        }

        final moments = [
          for (final m in _moments(it.text, cast))
            m.replaceAllMapped(RegExp(r'\b(?:trips?|stumbles?)(?: over [a-z ]+?)?(?:,| and|, and) (falls?)\b', caseSensitive: false), (x) => x[1]!)
                .replaceAll(RegExp(r'\b(slips? on [a-z ]+?)(?:,| and|, and) falls?(?: down)?\b', caseSensitive: false), 'slips on ${m.contains('banana') ? 'a banana peel' : 'the floor'}')
        ].map((m) => m.replaceAllMapped(RegExp(r',? (?:and )?(falls? (?:into|on|down|flat|over|in)\b)', caseSensitive: false), (x) => x.start == 0 || !x[0]!.startsWith(',') && RegExp("\\b(?:${_names(cast)})\$", caseSensitive: false).hasMatch(m.substring(0, x.start)) ? x[0]! : ', then ${x[1]}')).toList();
        for (var i = 0; i < moments.length; i++) {
          // "The copy grabs Bala's hand; Bala walks out with her"
          if (twin != null && i > 0 && moments[i - 1].contains('second $twin')) {
            moments[i] = moments[i].replaceFirst(RegExp(r'\bwith (?:her|him)\b', caseSensitive: false), 'with the second $twin');
          }
          // "Grandma marches in, hands on her hips": first she comes, then she stands
          final m = RegExp("^((?:${_names(cast)})) (?:marches|storms|strides|stomps|walks|comes) in\\b,?\\s*(?:with )?(?:her |his )?(hands? on .*)", caseSensitive: false).firstMatch(moments[i]);
          if (m != null) {
            moments[i] = '${m.group(1)} walks in';
            moments.insert(++i, '${m.group(1)} stands, ${m.group(2)}');
          }
        }
        final beats = [for (final m in moments) ..._oneMoment(m) || taleOf(m) != null || belongTogether(m) ? [m] : splitActions(m, cast)];
        // the Director's own beats win over the app's reading
        final plan = <Object>[...?directed[key]];
        if (plan.isEmpty) plan.addAll(beats);
        final made = <Shot>[];
        for (final o in plan) {
          if (o is Beat && o.stage != null) {
            final me = id();
            for (final f in ((o.stage!['sounds'] as List?) ?? const []).cast<Map>()) {
              if (soundNames.contains(f['what'])) sound.add({'type': 'at', 'shot': me, 'dt': f['t'] as num, 'fx': '${f['what']}', 'g': 0.8, 'd': 1.0, 'args': <String, num>{}});
            }
            lines[me] = written[it] ?? it.text;
            (lineShots[key] ??= []).add(me);
            made.add(Shot(me, 'stage', dur: (o.stage!['length'] as num).toDouble() + 0.2, ex: {'place': place, 'who': o.who, 'stage': o.stage!}));
            continue;
          }
          final b = o is Beat ? o.line : '$o';
          if (_has(sc.heading, ['rain', 'storm']) && RegExp(r'^(?:the |heavy )?rain (?:beats?|pours?|drums?|falls?|hammers?|lashes|keeps?|goes on)\b', caseSensitive: false).hasMatch(b)) continue; // it is raining already
          final before = sound.length;
          present.removeWhere(vanished.contains);
          folk.removeWhere(vanished.contains);
          final who = [for (final n in namesIn(b, cast)) if (cast.byName(n)?.kind == 'person') n]
            ..sort((a, z) => b.toLowerCase().indexOf(a.toLowerCase()).compareTo(b.toLowerCase().indexOf(z.toLowerCase())));
          final back = _has(b, ['stick', 'vanish', 'returns', 'salute']); // the shadow is home after this, not before
          handOf = RegExp("\\b(${_names(cast)})'s (?:hand|arm|fist|fingers?|palm)", caseSensitive: false).firstMatch(b)?.group(1) ?? handOf;
          if (!back && b.contains('vein')) tale.hear(b, who.isEmpty && (handOf ?? lastOne) != null ? [(handOf ?? lastOne)!] : who);
          final cue = taleOf(b) ?? dailyOf(b), me = id();
          final palm = _palmMoment(me, b, who.isEmpty ? handOf ?? lastOne ?? '' : who.first);
          var x = palm ??
              (cue != null
                  ? _cueShot(me, place == 'tree_world' && _has(b, ['bang']) ? 'tree_door' : place, cue, sound)
                  : _forCreatures(_seeShot(me, b, place, night, cast, present, sound, props, folk), place, cast));
          if (palm != null) sound.add({'type': 'at', 'shot': me, 'dt': 0.8, 'fx': palm.ex['veins'] != null ? 'crackle' : 'rustle', 'g': 0.8, 'd': 1.6, 'args': <String, num>{}});
          if (back) {
            lostWas = {...tale.lost};
            tale.hear(b, who);
          }
          if (_has(b, ['walks out', 'comes out', 'steps out', 'is free', 'falls out', 'climbs out', 'pulled out', 'out of the tree']) && !_has(b, ['hand'])) inTree.removeAll(who);
          if (who.isNotEmpty) lastOne = who.last;
          for (final n in who) {
            feels.remove(n);
          }
          if (who.isNotEmpty && RegExp(r'\b(?:looks?|is|eyes) (?:very )?(?:sad|hurt|lonely|wet)|\bcries|\btears?\b(?! (?:away|off|open))').hasMatch(b)) feels[who.first] = 'worried';
          if (_has(b, ['crumbl', 'is gone', 'falls apart']) || RegExp(r'\binto (?:golden )?leaves\b').hasMatch(b)) {
            for (final n in who.where((n) => cast.byName(n)!.look.stare)) {
              vanished.add(n);
            }
          }
          if (x.ex['generic'] == 1 && beats.length > 1) {
            // part of a longer line that the app can't act: say so, don't show people standing about
            sound.removeRange(before, sound.length);
            newActions.add(b);
            notes.add('Scene ${si + 1}: "$b" (part of "[${it.text}]") has no acting in the app yet and is left out. '
                'Teach it as an action, or reword it.');
            continue;
          }
          lines[x.id] = b;
          (lineShots[key] ??= []).add(x.id);
          if (cam != null) x = Shot(x.id, x.kind, dur: x.dur, ex: {...x.ex, 'cam': cam});
          made.add(x);
        }
        if (made.isEmpty) continue;
        if (made.length > 1) {
          shots.addAll(made);
          continue;
        }
        final shot = made.first;
        if (shot.ex['generic'] == 1 && !_has(it.text, ['stand', 'stands', 'standing', 'look around', 'looks around', 'wait', 'waits'])) {
          newActions.add(it.text);
          notes.add('Scene ${si + 1}: "[${it.text}]" has no acting in the app yet: it will be a wide shot with the '
              'characters standing. Reword it with a known action (walks, gives, holds, scratches his head, faints...) '
              'or add a drawing.');
        }
        shots.add(shot);
        continue;
      }
      final words = it.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      if (words > 20) {
        notes.add('Scene ${si + 1}: ${it.speaker}\'s line has $words words (keep it under 20 so it fits one shot): "${it.text}"');
      }
      for (final w in notEnglish) {
        if (RegExp('\\b$w\\b', caseSensitive: false).hasMatch(it.text)) {
          notes.add('Scene ${si + 1}: "$w" is not an English word; the English voices will say it badly. Keep it for the Tamil version.');
        }
      }
      final ch = cast.byName(it.speaker);
      if (ch == null) {
        missing.add(it.speaker!);
        continue;
      }
      if (ch.kind == 'voice') {
        if (ch.voiceFx == 'tree') {
          shots.add(Shot(id(), 'tree_cu', speaker: ch.name, line: it.text, ex: {if (night) 'eve': 1}));
        } else {
          shots.add(Shot(id(), 'establish',
              speaker: ch.name, line: it.text, ex: {'place': place, 'who': [for (final n in folk) if (!beyond.contains(n) && !vanished.contains(n) && (scenePlace == 'tree_world' || !inTree.contains(n))) n].take(3).toList()}));
        }
        continue;
      }
      tale.hear(it.text, const [], speaker: ch.name);
      final face = faceIn(it.how) ?? feels.remove(ch.name) ?? _exprFor(it.text, ch), camera = cameraIn(it.how);
      final note = <String, Object>{
        if (camera != null) 'cam': camera, if (it.how.isNotEmpty) 'how': it.how,
        if (_has(it.how, ['eyes closed', 'asleep', 'mumbl', 'sleepy'])) 'shut': 1,
        if (_has(it.how, ['eyes wet', 'tears', 'crying', 'cries', 'sobbing'])) 'tear': 1,
      };
      lastOne = ch.kind == 'person' ? ch.name : lastOne;
      final trapped = scenePlace != 'tree_world' && inTree.contains(ch.name);
      if (beyond.contains(ch.name) || leaves.contains(ch.name) || trapped) {
        final where = beyond.contains(ch.name) ? 'window' : leaves.contains(ch.name) ? 'leaf' : 'crack';
        shots.add(Shot(id(), 'cu', speaker: ch.name, line: it.text, ex: {
          'bg': where == 'window' ? 'village_night' : cuBackground(where == 'crack' ? (night || _isNight(sc.heading) ? 'tree_door_night' : 'tree_door') : place),
          'in': where, 'expr': face, 'look': const [0, 0], ...note,
        }));
        continue;
      }
      final wish = dramaIn(it.how);
      // people talk to each other, not to us: who is listening?
      final heard = _hearer(sc, it, ch, cast, present);
      // through the bark nobody sees the other
      final apart = heard != null && (outside.contains(heard.name) != outside.contains(ch.name) || beyond.contains(heard.name) || leaves.contains(heard.name) || scenePlace != 'tree_world' && inTree.contains(heard.name));
      final hearer = apart ? null : heard;
      if (hearer != null) {
        final turnOf = ch.kind == 'person' ? side.putIfAbsent(ch.name, () => side[hearer.name] == null ? (side.length.isEven ? 1.0 : -1.0) : -side[hearer.name]!) : -(side[hearer.name] ?? -1.0);
        // both in the picture first, then closer over a shoulder, and back
        final both = talk++ % 3 == 0 || ch.kind == 'crow' && talk.isEven;
        if (both && wish == null && (place != 'shop' || (ch.look.creature?.size ?? 1) > 0.7)) {
          shots.add(Shot(id(), 'talk', speaker: ch.name, line: it.text, ex: {
            'place': place, 'who': turnOf > 0 ? [ch.name, hearer.name] : [hearer.name, ch.name], 'expr': face,
            if (it.text.contains('!')) 'hears': 'surprised', ...note,
          }));
          continue;
        }
      }
      final ex = <String, Object>{'bg': cuBackground(place), 'expr': face, ...note};
      if (ch.kind == 'person') {
        final dir = side.putIfAbsent(ch.name, () => side.length.isEven ? 1.0 : -1.0);
        if (hearer != null) {
          ex['turn'] = 0.8 * dir;
          ex['look'] = [0.55 * dir, 0.04];
          if (hearer.kind == 'person') ex['to'] = hearer.name;
        } else if (talkers > 1) {
          // a lone speaker faces the camera
          ex['turn'] = 0.4 * dir;
          ex['look'] = [0.3 * dir, 0];
        }
      }
      if (ch.kind == 'crow' && (place == 'square' || place == 'square_eve' || place == 'lane' || place == 'village_night')) {
        ex['wall'] = 1;
      }
      if (wish != null || sc.dark) {
        final look = wish ?? dramaFor(it.text, it.how, last: identical(it, sc.items.lastWhere((x) => x.speaker != null, orElse: () => it)), before: lastLook, n: shots.length);
        ex['drama'] = lastLook = look;
        ex['light'] = ((ex['turn'] as num?) ?? -1) >= 0 ? 1.0 : -1.0; // from the side the face looks to
        if (look == 'mind' && faceIn(it.how) == null) ex['expr'] = 'blank';
        ex.remove('cam'); // the look has its own slow push
      }
      shots.add(Shot(id(), 'cu', speaker: ch.name, line: it.text, ex: ex));
      // what was just said lands on the other face, without a word
      final next = sc.items.indexWhere((x) => identical(x, it)) + 1;
      final eyesNext = next > 0 && next < sc.items.length && dramaIn(sc.items[next].speaker == null ? sc.items[next].text : sc.items[next].how) != null;
      if (sc.dark && beats < 2 && !eyesNext && wish != 'mind' && hearer != null && hearer.kind == 'person' && lastLook != 'eyes' && dramaFor(it.text, '', last: true, before: null, n: 0) == 'red') {
        beats++;
        shots.add(Shot(id(), 'cu', dur: 1.3, ex: {'bg': cuBackground(place), 'who': hearer.name, 'expr': 'surprised', 'drama': 'eyes'}));
        lastLook = 'eyes';
      }
    }
    if (flashback) {
      for (var i = first; i < shots.length; i++) {
        final o = shots[i];
        shots[i] = Shot(o.id, o.kind, dur: o.dur, speaker: o.speaker, line: o.line, ex: {...o.ex, 'old': 1});
      }
    }
    stamp();
    if (sc.dark) {
      // the rest of the scene stays in the same dark room
      for (var i = first; i < shots.length; i++) {
        final o = shots[i];
        if (o.ex['drama'] == null) shots[i] = Shot(o.id, o.kind, dur: o.dur, speaker: o.speaker, line: o.line, ex: {...o.ex, 'drama': 'gloom'});
      }
    }
    if (shots.length == first) continue;
    if (scenePlace == 'tree_world') {
      inTree.addAll([for (final n in folk) if (!leaves.contains(n) && cast.all.any((c) => c.look.stare && c.look.body == cast.byName(n)?.look.body)) n]);
    }
    // rain goes on until it stops; without the lamp it stays dark
    var sky = _has(sc.heading, ['rain', 'rainy', 'raining', 'storm', 'stormy']) ? 'rain' : _has(sc.heading, ['fog', 'foggy', 'mist', 'misty']) ? 'fog' : '';
    final wet = <String>[];
    for (var i = first; i < shots.length; i++) {
      final s = shots[i], sets = s.ex['sets'];
      final own = s.kind == 'stage' && (((s.ex['stage'] as Map)['fx'] as List?) ?? const []).any((f) => (f as Map)['what'] == sky);
      if (sky.isNotEmpty && !own && sets == null && s.ex['dry'] == null) {
        shots[i] = Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: s.line, ex: {...s.ex, 'weather': sky});
        if (sky == 'rain') wet.add(s.id);
      }
      if (sets != null) sky = sets == 'light' || sets == 'dry' ? '' : '$sets';
      if (s.ex['dry'] != null) sky = '';
    }
    // a frightening scene looks and sounds like one, from start to end
    final fear = scaryWords.allMatches([sc.heading, for (final it in sc.items) if (it.speaker == null) it.text].join('\n')).length;
    // in broad daylight a stolen shadow is strange, not dark
    final bright = !_isNight(sc.heading) && _has(sc.heading, ['morning', 'day', 'noon', 'sunlight', 'sunny']);
    final dread = !sc.dark && (fear >= (bright ? 5 : 2) && !(bright && _has(sc.heading, ['sunlight', 'sunny'])) || _has(sc.heading, ['horror', 'scary', 'creepy', 'haunted', 'eerie', 'frightening'])); // dark style has its own light
    if (dread) {
      for (var i = first; i < shots.length; i++) {
        final s = shots[i];
        shots[i] = Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: s.line, ex: {...s.ex, 'dread': 1, if (s.talks && s.ex['cam'] == null) 'cam': 'creep'});
      }
      // a scream is a fright: the music strikes with it
      for (final s in shots.skip(first)) {
        if (RegExp(r'\bscream', caseSensitive: false).hasMatch(lines[s.id] ?? '') && !sound.any((x) => x['shot'] == s.id && (x['fx'] == 'sting' || x['type'] == 'hit'))) {
          sound.add({'type': 'at', 'shot': s.id, 'fx': 'sting', 'dt': 0.35, 'g': 0.8});
        }
      }
    }
    if (wet.isNotEmpty) sound.add(_amb(wet.first, wet.last, 'rain', 0.8));
    // Background sound for the whole scene.
    final a = shots[first].id, b = shots.last.id;
    switch (place) {
      case 'forest':
        sound.add(_amb(a, b, 'birds', 0.9));
        sound.add(_amb(a, b, 'wind', 0.6, {'amt': 0.08}));
      case 'kitchen' || 'kitchen_day':
        sound.add(_amb(a, b, 'crackle', 0.5));
        if (place == 'kitchen_day') sound.add(_amb(a, b, 'birds', 0.25));
      case 'square':
        sound.add(_amb(a, b, 'birds', 0.6));
        sound.add(_amb(a, b, 'wind', 0.5, {'amt': 0.07}));
      case 'lane':
        sound.add(_amb(a, b, 'crickets', dread ? 0.25 : 0.5));
      default: // night places
        sound.add(_amb(a, b, 'crickets', dread ? 0.3 : 0.8)); // the night goes quiet
        sound.add(_amb(a, b, 'wind', 0.5, {'amt': 0.06}));
    }
    if (sc.dark) {
      // silence is half of it: a heartbeat under a thought, one low blow for the eyes and the truth
      for (var i = first; i < shots.length; i++) {
        final s = shots[i];
        switch (s.ex['drama']) {
          case 'eyes':
            sound.add({'type': 'hit', 'shot': s.id, 'dt': 0.04, 'g': 0.45});
          case 'red':
            sound.add({'type': 'riser', 'shot': s.id, 'dt': 0.1, 'd': 1.6, 'g': 0.5});
            sound.add({'type': 'hit', 'shot': s.id, 'dt': 0.1, 'g': 0.8});
          case 'mind':
            sound.add({'type': 'cue', 'shot': s.id, 'to': s.id, 'layers': [{'fx': 'pulse', 'g': 0.55, 'args': <String, num>{'bpm': 62}}]});
        }
      }
    }
    // Music under the scene follows its mood: scary, eerie (the channel's
    // sound), funny, sad, happy or magical; the script may ask for its own.
    final base = dread ? 'scary' : (sc.dark ? 'eerie' : sceneMood(sc.heading, [for (final it in sc.items) it.text], night));
    if (dread && cues.isEmpty) {
      // people running for their lives: the music runs too, then creeps again
      final runs = [
        for (var i = first; i < shots.length; i++)
          if (RegExp(r'\b(?:chas(?:es?|ing)|flees?|fleeing|escapes?|runs? (?:away|for (?:her|his|their) li(?:fe|ves)|after)|running away)\b', caseSensitive: false).hasMatch(lines[shots[i].id] ?? '')) i
      ];
      if (runs.isNotEmpty) {
        cues.add((runs.first, 'chase'));
        if (runs.last + 2 < shots.length) cues.add((runs.last + 2, 'scary'));
      }
    }
    final parts = <(int, String)>[(first, base)];
    for (final c in cues) {
      if (c.$1 >= shots.length) continue;
      if (parts.last.$1 == c.$1) parts.removeLast();
      if (parts.isEmpty || parts.last.$2 != c.$2) parts.add(c);
    }
    final lastScene = si == script.scenes.length - 1;
    for (var k = 0; k < parts.length; k++) {
      final from = shots[parts[k].$1].id, to = shots[(k + 1 < parts.length ? parts[k + 1].$1 : shots.length) - 1].id, mood = parts[k].$2;
      if (mood == 'none') continue;
      if (mood == 'scary' || mood == 'chase') {
        sound.add({'type': 'scary', 'shot': from, 'to': to, 'g': 1.3, 'key': const [0, -2, 2, -1][si % 4], if (mood == 'chase') 'chase': 1});
        continue;
      }
      final home = place == 'kitchen' || place == 'kitchen_day';
      if (mood == 'eerie' && !home && fear > 0) {
        sound.add({'type': 'scary', 'shot': from, 'to': to, 'g': 0.7, 'key': const [0, -2, 2, -1][si % 4], 'soft': 1});
      }
      sound.add({'type': 'cue', 'shot': from, 'to': to, 'layers': <Map<String, Object>>[
        if (mood == 'funny') {'fx': 'pluck', 'g': 0.45, 'args': <String, num>{'bpm': 104}},
        if (mood == 'sad') {'fx': 'pads', 'g': 0.5, 'args': <String, num>{'mood': 1}},
        if (mood == 'happy') {'fx': 'pads', 'g': 0.45, 'args': <String, num>{'mood': 0}},
        if (mood == 'magic') ...[
          {'fx': 'pads', 'g': 0.45, 'args': <String, num>{'mood': 2}},
          {'fx': 'glass', 'g': 0.35, 'args': <String, num>{}},
        ],
        if (mood == 'eerie') ...[
          if (home) {'fx': 'musicbox', 'g': 0.7, 'args': <String, num>{}} else {'fx': 'drone', 'g': night ? 0.8 : 0.6, 'args': <String, num>{}},
          {'fx': 'glass', 'g': 0.5, 'args': <String, num>{}},
        ],
        if (lastScene) {'fx': 'pulse', 'g': mood == 'eerie' ? 0.6 : 0.5, 'args': <String, num>{'bpm': 72}},
      ]});
    }
    lastShot = b;
  }
  for (final m in missing) {
    notes.add('"$m" speaks but is not in Characters yet: add them, then plan again (their lines were left out).');
  }
  // The cliffhanger: rise into a hit on the last shot, and a held ending.
  if (lastShot != null && shots.isNotEmpty) {
    final last = shots.removeLast();
    final ex = Map<String, Object>.from(last.ex);
    if (last.talks) ex['tail'] = 2.5;
    shots.add(Shot(last.id, last.kind, dur: last.talks ? null : (last.dur ?? 3) + 2.5,
        speaker: last.speaker, line: last.line, ex: ex));
    sound.add({'type': 'riser', 'shot': last.id, 'dt': last.talks ? 'lead+0.1' : 0.6, 'd': 2.2, 'g': 0.6});
    sound.add({'type': 'hit', 'shot': last.id, 'dt': last.talks ? 'lead+0.1' : 0.6, 'g': 0.9});
  }
  return PlanResult(Episode(script.title, shots, sound, cast: cast), notes, newPlaces: newPlaces, newActions: newActions, lines: lines, lineShots: lineShots);
}

Map<String, Object> _amb(String a, String b, String fx, double g, [Map<String, num> args = const {}]) =>
    {'type': 'amb', 'shot': a, 'to': b, 'fx': fx, 'g': g, 'args': args};

/// Who [ch] is talking to in this line: someone they call by name, else whoever
/// spoke last, else whoever speaks next, else anyone standing there.
GoldenCharacter? _hearer(ScriptScene sc, ScriptItem it, GoldenCharacter ch, CastBook cast, List<String> present) {
  bool ok(GoldenCharacter? x) => x != null && x.kind != 'voice' && x.name != ch.name;
  final here = <String>{...present, for (final i in sc.items) if (i.speaker != null) i.speaker!};
  for (final n in here) {
    final x = cast.byName(n);
    // "Bala, wait!" or "..., Malli?"
    if (ok(x) && RegExp('(^|[,.!?] ?)${RegExp.escape(x!.name)}[,.!?]', caseSensitive: false).hasMatch(it.text)) return x;
  }
  final at = sc.items.indexOf(it);
  for (var i = at - 1; i >= 0; i--) {
    final x = cast.byName(sc.items[i].speaker);
    if (ok(x)) return x;
  }
  for (var i = at + 1; i < sc.items.length; i++) {
    final x = cast.byName(sc.items[i].speaker);
    if (ok(x)) return x;
  }
  for (final n in present) {
    if (ok(cast.byName(n))) return cast.byName(n);
  }
  return null;
}

String _names(CastBook cast) => ([for (final c in cast.all) if (c.kind != 'voice') c.name]
      ..sort((a, b) => b.length.compareTo(a.length)))
    .map(RegExp.escape)
    .join('|');

/// "laughs" also finds "laugh"; "looks around" also "look around".
String _stem(String g) {
  final w = g.split(' ');
  final v = RegExp(r'(sh|ch|ss|x)es$').hasMatch(w.first) ? '${w.first.substring(0, w.first.length - 2)}(?:es)?' : w.first.endsWith('s') ? '${w.first.substring(0, w.first.length - 1)}s?' : w.first;
  return [v, ...w.skip(1)].join(' ');
}

/// Who does which known actions in a line: "Malli waves and laughs while Bala
/// yawns" -> {Malli: waves>laughs, Bala: yawns}.
Map<String, String> actsIn(String text, CastBook cast) {
  final names = _names(cast);
  final verbs = builtInGestures.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  final v = verbs.map(_stem).join('|');
  if (names.isEmpty) return const {};
  final out = <String, String>{};
  final who = RegExp("\\b((?:$names)(?:(?:, and |, | and )(?:$names))*)\\s+(?:both\\s+|suddenly\\s+)?(?:[a-z]+ly\\s+)?((?:$v)\\b[^,.;]*?)(?=,|;|\\.|\\band\\b|\\bthen\\b|\\bwhile\\b|\$)", caseSensitive: false);
  final more = RegExp("^\\s*(?:, and then|and then|, then|, and|and|then|,)\\s+(?:[a-z]+ly\\s+)?((?:$v))\\b", caseSensitive: false);
  String key(String s) => verbs.firstWhere((g) => RegExp('^${_stem(g)}\\b', caseSensitive: false).hasMatch(s), orElse: () => '');
  for (final m in who.allMatches(text)) {
    var acts = key(m.group(2)!);
    var rest = text.substring(m.end);
    for (var c = more.firstMatch(rest); c != null; c = more.firstMatch(rest)) {
      acts += '>${key(c.group(1)!)}';
      rest = rest.substring(c.end).replaceFirst(RegExp(r'^[^,.;]*?(?=,|;|\.| and | then |$)'), '');
    }
    for (final n in RegExp(names, caseSensitive: false).allMatches(m.group(1)!)) {
      out[cast.byName(n.group(0))!.name] = acts;
    }
  }
  return out;
}

/// The separate actions of one line, each with its own subject: "[Bala bites the
/// murukku, then gives it to Malli and she hugs him]" is three moments.
List<String> splitActions(String text, CastBook cast) {
  final names = _names(cast);
  if (names.isEmpty) return [text];
  final acts = actsIn(text, cast);
  if (acts.length > 1 && RegExp(r'\bwhile\b|\band\b|,').hasMatch(text)) {
    // everybody busy at the same time, and nothing else going on
    final left = RegExp("\\b($names)\\b", caseSensitive: false).allMatches(text).map((m) => cast.byName(m.group(0))!.name).toSet();
    if (left.every(acts.containsKey)) return [text];
  }
  const verb = r"(?:[a-z]+ly\s+)?(?:is\s+|are\s+)?[a-z]+(?:s|es)\b";
  final cut = RegExp("\\s*;\\s*|\\.\\s+|,?\\s+(?:and\\s+)?then\\s+|,?\\s+(?:and|while|as)\\s+(?=(?:(?:$names|he|she|they|it)\\s+)$verb|$verb)|,\\s+(?=(?:$names|he|she|they)\\s+$verb)", caseSensitive: false);
  final parts = <String>[];
  var from = 0;
  final has = RegExp("\\b(?:$names)\\b[^,.;]*?\\s$verb", caseSensitive: false);
  for (final m in cut.allMatches(text)) {
    final left = text.substring(from, m.start);
    // still inside a list of names
    if (!(from == 0 ? has : RegExp("^(?:(?:$names|he|she|they|it)\\s+)?$verb", caseSensitive: false)).hasMatch(left)) continue;
    // "stands with her hands and looks": the right side must be a verb we understand
    final right = text.substring(m.end);
    if (!RegExp("^(?:(?:$names|he|she|they|it)\\s+)?(?:[a-z]+ly\\s+)?(?:$_doing)\\b", caseSensitive: false).hasMatch(right)) continue;
    parts.add(left);
    from = m.end;
  }
  parts.add(text.substring(from));
  if (parts.length == 1) return [text];
  final out = <String>[];
  String? doer, other, thing;
  final things = [...propBook.keys, ...giveThings]..sort((a, b) => b.length.compareTo(a.length));
  for (var p in parts) {
    p = p.trim();
    // "bites the murukku, then gives it to Malli": it = the murukku
    if (thing != null) p = p.replaceFirst(RegExp(r'\bit\b(?! (?:is|was))', caseSensitive: false), 'the ${RegExp('(?:mountain|pile|heap|mound) of (?:[a-z]+ )?${RegExp.escape(thing)}', caseSensitive: false).firstMatch(text)?.group(0) ?? thing}');
    thing = things.where((n) => RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false).hasMatch(p)).firstOrNull ?? thing;
    final lead = RegExp("^(?:$names)\\b", caseSensitive: false).firstMatch(p)?.group(0);
    final he = RegExp(r'^(he|she|they|it)\s+', caseSensitive: false).firstMatch(p);
    if (lead == null && doer != null) {
      final sub = he != null && other != null ? other : doer; // "...to Malli, and she hugs him"
      p = '$sub ${he == null ? p : p.substring(he.end)}';
      if (sub != doer) other = doer;
      doer = sub;
    }
    if (other != null) p = p.replaceAll(RegExp(r'\b(him|her|them|it to him|it to her)\b(?=\s*(?:$|[,.;!]|tight|back|again))', caseSensitive: false), other);
    final all = [for (final m in RegExp("\\b(?:$names)\\b", caseSensitive: false).allMatches(p)) cast.byName(m.group(0))!.name];
    if (all.isNotEmpty) {
      if (all.first != doer) {
        other = doer ?? other;
        doer = all.first;
      }
      other = all.firstWhere((n) => n != doer, orElse: () => other ?? doer!);
      if (other == doer) other = null;
    }
    out.add(p);
  }
  // one person doing one known thing after another: a single, unbroken shot
  final each = [for (final p in out) actsIn(p, cast)];
  if (each.every((a) => a.length == 1) && each.map((a) => a.keys.first).toSet().length == 1 && acts.values.firstOrNull?.split('>').length == out.length) {
    return [text];
  }
  return out;
}

/// "Bala freezes. Under the lamp, Malli has no shadow": two moments, each with
/// its own subject. What only goes on with the first ("; it bursts") stays.
List<String> _moments(String text, CastBook cast) {
  final names = _names(cast), out = <String>[];
  for (var x in text.split(RegExp(r'(?<=\w)[.;]\s+(?=\w)'))) {
    if (out.isNotEmpty && stateOnly.hasMatch(x)) continue;
    if (out.isNotEmpty && belongTogether('${out.last}; $x') && !belongTogether(out.last)) {
      out.last = '${out.last}; $x';
      continue;
    }
    if (out.isNotEmpty) {
      final he = RegExp(r'^(?:then )?(?:he|she)\s+', caseSensitive: false).firstMatch(x);
      final last = RegExp("\\b(?:$names)\\b", caseSensitive: false).allMatches(out.last).lastOrNull?.group(0);
      if (he != null && last != null) x = '$last ${x.substring(he.end)}';
      final own = RegExp("\\b(?:$names)\\b", caseSensitive: false).hasMatch(x) &&
          !RegExp(r'^(?:it|its|they|deep inside|the village)\b', caseSensitive: false).hasMatch(x) &&
          !(RegExp(r'\bholds out\b', caseSensitive: false).hasMatch(out.last) && RegExp(r'\btakes? it\b', caseSensitive: false).hasMatch(x));
      if (!own) {
        out.last = '${out.last}; $x';
        continue;
      }
    }
    out.add(x);
  }
  return out;
}

/// Lines that are one picture, however many verbs they have.
bool _oneMoment(String t) => [
      r'\bout of\b.*\b(door|tree)\b.*\bfollow',
      r'\b(touch(es)?|pops?|bursts?|pokes?)\b.*\bbubble',
      r'\bholds out\b.*\btakes? it\b',
      r'\bdoor\b.*\bclos.*\b(runs?|reach(es)?)\b',
      r'\bpulled (through|into|inside)\b',
      r'\bunfolds?\b',
      r'\b(stirs?|cooks?)\b.*\b(tastes?|sips?|licks?)\b',
      r'\bthrows?\b.*\b(breaks?|shatters?|smash(es)?|cracks?)\b',
      r'\bdigs?\b.*\bfinds?\b',
      r'\b(steals?|snatch(es)?)\b.*\b(flies|runs) (away|off)\b',
      r'\brain\w*\b',
      r'\b(rides?|cycles?)\b.*\b(crash(es)?|bumps?|falls?)\b',
      r'\bkicks?\b.*\b(hits?|breaks?|at)\b',
      r'\bpoints? at the sky\b',
      r'\bbangs?\b.*\bbark\b',
      r'\b(?:walks|goes|comes|runs) (?:up |over )?to\b.*\b(?:taps?|pats?|pokes?)\b',
      r'^(?!.*\bwhile\b).*\b(?:dries|drying)\b',
      r'\bpulls?\b.*\bcomes? up\b',
    ].any((r) => RegExp(r, caseSensitive: false).hasMatch(t));

/// The characters a line names, in its order.
List<String> namesIn(String text, CastBook cast) => {
      for (final m in RegExp("\\b(?:${_names(cast)})\\b", caseSensitive: false).allMatches(text))
        if (cast.byName(m.group(0)) case final c? when c.kind != 'voice') c.name
    }.toList();

/// Verbs that start a new moment in a line.
final _doing = [
  ...builtInGestures.keys.map(_stem),
  'gives?', 'hands?', 'offers?', 'takes?', 'hugs?', 'embraces?', 'bites?', 'eats?', 'munch(?:es)?', 'chews?', 'tastes?', 'walks?', 'runs?',
  'jumps?', 'cheers?', 'dances?', 'faints?', 'falls?', 'collapses?', 'cries', 'cry', 'scratch(?:es)?', 'salutes?', 'holds?', 'lifts?', 'shows?',
  'knocks?', 'chases?', 'fights?', 'flies', 'fly', 'lands?', 'rides?', 'kneels?', 'wakes?', 'sits?', 'leaves?', 'enters?', 'arrives?', 'stops?', 'opens?',
  'celebrates?',
  // understood as an action even when there is no acting for it yet: then the
  // app asks for it instead of leaving it out without a word
  'crash(?:es)?', 'bumps?', 'ties', 'unties', 'draws?', 'paints?', 'writes?', 'pushes', 'pulls?', 'drags?', 'kicks?', 'punch(?:es)?', 'slaps?', 'hits?',
  'throws?', 'catch(?:es)?', 'climbs?', 'slips?', 'trips?', 'digs?', 'pours?', 'spills?', 'breaks?', 'cuts?', 'sweeps?', 'washes', 'combs?', 'ties?',
  'steals?', 'snatch(?:es)?', 'grabs?', 'hides?', 'peeks?', 'crawls?', 'swims?', 'dives?', 'floats?', 'vanish(?:es)?', 'disappears?', 'transforms?',
  'spins?', 'rolls?', 'swings?', 'shoots?', 'blows?', 'closes?', 'shuts?', 'locks?', 'burns?', 'melts?', 'grows?', 'shrinks?', 'explodes?',
  'whispers?', 'tickles?', 'dries', 'pinches', 'twists?', 'argues?', 'quarrels?', 'snores?', 'sleeps?', 'stirs?', 'drinks?', 'juggles?', 'bows?', 'escapes?', 'touch(?:es)?', 'presses', 'stamps?', 'flees',
].join('|');

/// A stage moment as a shot, with its sounds.
Shot _cueShot(String id, String place, StageCue cue, List<Map<String, Object>> sound) {
  void at(Object dt, String fx, double g, {Object? d, Map<String, num> args = const {}}) =>
      sound.add({'type': 'at', 'shot': id, 'dt': dt, 'fx': fx, 'g': g, 'args': args, if (d != null) 'd': d});
  for (final (t, fx, g) in cue.sounds) {
    switch (fx) {
      case 'steps' || 'walk':
        for (var k = 0; k < (fx == 'steps' ? 6 : 4); k++) {
          at(t + k * (fx == 'steps' ? 0.24 : 0.48), 'step', g);
        }
      case 'flap':
        at(t, 'flap', g, d: 1.4, args: {'beats': 8});
      case 'pluck':
        at(t, 'pluck', g, d: 2.6);
      case 'pulse' || 'drone' || 'musicbox':
        at(t, fx, g, d: 3.4, args: fx == 'pulse' ? {'bpm': 84} : const {});
      case 'sting' || 'step' || 'knock' || 'click' || 'thud' || 'crunch' || 'jingle' || 'drip' || 'hit':
        at(t, fx, g);
      default:
        at(t, fx, g, d: fx == 'rain' || fx == 'bubbles' ? 3.0 : 1.2);
    }
  }
  return Shot(id, 'stage', dur: (cue.spec['length'] as num).toDouble() + 0.2, ex: {
    'place': place, 'who': cue.who, 'stage': cue.spec, if (cue.weather != null) 'sets': cue.weather!,
  });
}

/// A hand close to us: golden veins creeping over it, or what a fist held.
Shot? _palmMoment(String id, String text, String who) {
  if (_has(text, ['vein']) && _has(text, ['hand', 'arm', 'palm', 'finger']) && !_has(text, ['vanish', 'fade'])) {
    return Shot(id, 'palm_cu', dur: 3.6, ex: {'who': who, 'veins': 1});
  }
  if (_has(text, ['opens']) && _has(text, ['fist', 'palm']) && _has(text, ['ribbon'])) {
    return Shot(id, 'palm_cu', dur: 3.4, ex: {'who': who, 'ribbon': 1});
  }
  return null;
}

/// Close work made for human arms (hugs, beds, palms) looks wrong on a bird or
/// an alien: those moments become a close-up or a wide shot of them instead.
Shot _forCreatures(Shot s, String place, CastBook cast) {
  const human = {'wake', 'window_peek', 'palm_cu', 'reflection_cu', 'two_shot', 'kneel_tree', 'leaf_on'};
  if (!human.contains(s.kind)) return s;
  final w = s.ex['who'];
  final who = [for (final n in w is List ? w : [w]) '$n'];
  if (!who.any((n) => cast.byName(n)?.look.creature != null)) return s;
  return who.length == 1
      ? Shot(s.id, 'cu', dur: s.dur, ex: {'who': who.first, 'bg': cuBackground(place), 'expr': s.kind == 'kneel_tree' ? 'worried' : 'surprised'})
      : Shot(s.id, 'establish', dur: s.dur, ex: {'place': place, 'who': who.take(3).toList()});
}

/// Things a person can be seen sitting on.
bool ridable(String prop) => RegExp(
        r'\b(bicycle|cycle|bike|motorbike|scooter|cart|boat|raft|horse|pony|donkey|elephant|camel|buffalo|bull|cow|ox|carpet)\b')
    .hasMatch(prop);

/// A [what we see] line as a shot, plus its sound effects.
Shot _seeShot(String id, String text, String place, bool night, CastBook cast, List<String> present,
    List<Map<String, Object>> sound, [Set<String> props = const {}, List<String> folk = const []]) {
  final named = <String>[
    for (final c in cast.all)
      if (c.kind != 'voice' && RegExp('\\b${RegExp.escape(c.name)}\\b', caseSensitive: false).hasMatch(text)) c.name
  ];
  // "Young Grandma" also contains "Grandma": keep the shorter name only if it
  // appears on its own somewhere else in the line
  named.removeWhere((n) => named.any((m) =>
      m != n &&
      m.toLowerCase().contains(n.toLowerCase()) &&
      !RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false)
          .hasMatch(text.replaceAll(RegExp(RegExp.escape(m), caseSensitive: false), ''))));
  void at(Object dt, String fx, double g, {Object? d, Map<String, num> args = const {}}) =>
      sound.add({'type': 'at', 'shot': id, 'dt': dt, 'fx': fx, 'g': g, 'args': args, if (d != null) 'd': d});
  bool says(String r) => RegExp('\\b(?:$r)\\b', caseSensitive: false).hasMatch(text);
  final crowName = named.firstWhere((n) => cast.byName(n)?.kind == 'crow', orElse: () => '');
  final mover = named.firstWhere((n) => cast.byName(n)?.kind == 'person', orElse: () => '');

  final person = named.where((n) => cast.byName(n)?.kind == 'person').toList();
  final bedroom = place.startsWith('bedroom') || place == 'murugan_room' ? place : 'bedroom';
  // who comes first in the sentence (the giver comes before the one who gets it)
  int posIn(String n) => text.toLowerCase().indexOf(n.toLowerCase());
  final inOrder = [...person]..sort((a, b) => posIn(a).compareTo(posIn(b)));
  // food: what is eaten, from the drawings or the simple things
  String food() {
    final l = props.where((n) => RegExp('\\b${RegExp.escape(n)}', caseSensitive: false).hasMatch(text)).toList()..sort((a, b) => b.length.compareTo(a.length));
    return l.isNotEmpty ? l.first : giveThings.firstWhere((w) => _has(text, [w]), orElse: () => 'murukku');
  }

  // ---- the stage: common actions with people, things and weather
  String? stageThing(String piece) {
    final l = [...props.where((n) => propBook[n]?.isPlace != true), ...giveThings, ...stageThings, 'laddus', 'sweets']
        .where((n) => RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false).hasMatch(piece)).toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return l.firstOrNull;
  }

  Shot staged(Map<String, Object?> spec, List<String> who, {String? weather}) => Shot(id, 'stage', dur: (spec['length'] as num).toDouble() + 0.2, ex: {
        'place': place, 'who': who, 'stage': spec, if (weather != null) 'sets': weather,
      });
  final people = [for (final n in inOrder) n], isTwin = says(r'second (?:' + _names(cast) + ')');
  // what the user approved for this verb comes first
  for (final e in stageBook.entries.toList()..sort((x, y) => y.key.length.compareTo(x.key.length))) {
    final need = (e.value['actors'] as List).length, all = [...named]..sort((a, b) => posIn(a).compareTo(posIn(b)));
    if (all.length < need || !RegExp('\\b${RegExp.escape(e.key)}\\b', caseSensitive: false).hasMatch(text)) continue;
    for (final f in ((e.value['sounds'] as List?) ?? const []).cast<Map>()) {
      if (soundNames.contains(f['what'])) at(f['t'] as num, '${f['what']}', 0.8, d: 1.0);
    }
    return staged(e.value, all.take(need).toList());
  }
  // "Malli laughs while Bala yawns": each has something of their own to do
  final busy = actsIn(text, cast);
  final scare = isTwin ? null : scaryFor(text, people: people, present: folk, place: place);
  final cue = scare ?? (isTwin || busy.length > 1 && busy.values.toSet().length > 1 ? null : stageFor(text, people: people, crow: crowName.isEmpty ? null : crowName, present: folk, thing: stageThing, night: night));
  if (cue != null && cue.who.every((n) => cast.byName(n) != null)) {
    return _cueShot(id, place, cue, sound);
  }

  if (person.isNotEmpty && RegExp(r'\b(bites?|biting|eats?|eating|munch(es|ing)?|chews?|chewing|tastes?|takes? a bite)\b', caseSensitive: false).hasMatch(text)) {
    for (final b in const [0.95, 2.35]) {
      at(b, 'crunch', 0.6);
    }
    return Shot(id, 'eat', dur: 3.6, ex: {'place': place, 'who': inOrder.take(2).toList(), 'thing': food()});
  }
  // one drags another along: "pulling Murugan by the towel"
  final drag = RegExp("\\b(?:pull(?:s|ing)?|drag(?:s|ging)?|tug(?:s|ging)?)\\s+(${_names(cast)})\\b(?:[^,.;]*?\\bby\\s+(?:the|his|her|its|one)\\s+([a-z]+))?", caseSensitive: false).firstMatch(text);
  if (drag != null) {
    final pulled = cast.byName(drag.group(1))!.name;
    final puller = named.where((n) => n != pulled && posIn(n) < drag.start).fold<String?>(null, (a, n) => a == null || posIn(n) > posIn(a) ? n : a);
    if (puller != null && cast.byName(pulled)?.kind == 'person') {
      final by = switch (drag.group(2)?.toLowerCase()) {
        'ear' || 'ears' => 'ear',
        'collar' || 'shirt' || 'neck' => 'collar',
        'towel' || 'shawl' || 'cloth' || 'scarf' || 'dhoti' => 'towel',
        _ => cast.byName(puller)!.kind == 'crow' ? 'collar' : 'hand',
      };
      final inHand = [...props.where((n) => propBook[n]?.isPlace != true && (propBook[n]?.sizeM ?? 0.3) < 0.9), ...giveThings]
          .where((n) => RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false).hasMatch(text)).fold('', (String a, n) => n.length > a.length ? n : a);
      at(0, 'rustle', 0.7, d: 3.0);
      if (cast.byName(puller)!.kind == 'crow') at(0, 'flap', 0.7, d: 3.0, args: {'beats': 14});
      return Shot(id, 'pull', dur: 3.4, ex: {'place': place, 'who': [puller, pulled], 'by': by, if (inHand.isNotEmpty) 'thing': inHand});
    }
  }
  // the same face twice: "the second Malli speaks one beat late and never blinks"
  final twin = !says(r'speaks?|talks?|says|repeats?|cop(?:y|ies)|blinks?|stares?|stands?|smiles?') ? null : RegExp("\\b(?:second|other|fake|false)\\s+(${_names(cast)})\\b", caseSensitive: false).firstMatch(text)?.group(1);
  if (twin != null && cast.byName(twin)?.kind == 'person') {
    return Shot(id, 'twin', dur: 3.6, ex: {'place': place, 'who': [cast.byName(twin)!.name]});
  }
  // "Kandasamy's red book shakes in his hands"
  if (person.length == 1 && RegExp(r"\b(shak(es?|ing)|trembl(es?|ing)|rattl(es?|ing)|quiver(s|ing)?)\b.*\bhands?\b", caseSensitive: false).hasMatch(text)) {
    final thing = props.where((n) => propBook[n]?.isPlace != true && (propBook[n]?.sizeM ?? 0.3) < 0.9 && RegExp('\\b${RegExp.escape(n)}', caseSensitive: false).hasMatch(text)).firstOrNull ??
        (_has(text, ['red book']) ? 'account book' : giveThings.firstWhere((w) => _has(text, [w]), orElse: () => ''));
    if (thing.isNotEmpty) {
      at(0, 'rustle', 0.7, d: 2.6);
      return Shot(id, 'act', dur: 2.8, ex: {'place': place, 'who': person, 'acts': ['holds shaking'], 'thing': thing, 'holder': person.first});
    }
  }
  // hugging a thing, or finding a whole heap of it
  final heap = _has(text, ['mountain of', 'pile of', 'heap of', 'mound of']);
  final cuddles = RegExp(r'\b(hugs?|hugging|embraces?|cuddles?)\b', caseSensitive: false).hasMatch(text);
  if (person.length == 1 && (cuddles || heap && _has(text, ['finds', 'sees', 'discovers', 'spots']))) {
    final all = [...props.where((n) => propBook[n]?.isPlace != true && (propBook[n]?.sizeM ?? 0.3) < 1.2), ...giveThings]..sort((a, b) => b.length.compareTo(a.length));
    final thing = all.where((n) => RegExp('\\b${RegExp.escape(n)}(?:e?s)?\\b', caseSensitive: false).hasMatch(text)).firstOrNull;
    if (thing != null) {
      return Shot(id, 'cuddle', dur: 3.2, ex: {'place': place, 'who': person, 'thing': thing, if (heap) 'heap': 1, if (!cuddles) 'finds': 1});
    }
  }
  // what hangs on the wall
  if (person.isEmpty && _has(text, ['chart', 'drawing', 'poster']) && _has(text, ['wall', 'hangs', 'hanging'])) {
    return Shot(id, 'wall_cu', dur: 3.6, ex: {'place': place == 'murugan_room' || place == 'shop' ? place : 'murugan_room'});
  }
  if (person.length >= 2 && RegExp(r'\b(hugs?|hugging|embraces?|embracing|cuddles?)\b', caseSensitive: false).hasMatch(text)) {
    bool small(String n) => const {'malli', 'bala'}.contains(cast.byName(n)!.look.body);
    final two = inOrder.take(2).toList();
    if (two.any((n) => cast.byName(n)!.look.creature != null) || small(two[0]) == small(two[1])) {
      return Shot(id, 'embrace', dur: 3.4, ex: {'place': place, 'who': two});
    }
    return Shot(id, 'hug', dur: 3.4, ex: {'place': place, 'who': small(two[0]) ? two.reversed.toList() : two});
  }
  if (person.length >= 2 && RegExp(r'\b(fights?|fighting|wrestles?|wrestling|scuffles?|brawl)\b', caseSensitive: false).hasMatch(text)) {
    for (final b in const [0.1, 0.6, 1.0, 1.5, 2.0, 2.5]) {
      at(b, 'thud', 0.7);
    }
    at(0, 'rustle', 0.8, d: 2.8);
    return Shot(id, 'scuffle', dur: 3.6, ex: {'place': place, 'who': inOrder.take(2).toList()});
  }
  if (place.startsWith('tree_door') && person.isNotEmpty && _has(text, ['knock', 'knocks', 'knocking', 'bangs on'])) {
    for (final k in const [0.3, 0.75, 1.2]) {
      at(k, 'thud', 0.6);
    }
    return Shot(id, 'knock', dur: 2.8, ex: {'who': inOrder.first, 'knock': 1, 'place': place});
  }
  // --- story moments (scenes7.dart) ---
  final order = [...named]..sort((a, b) => posIn(a).compareTo(posIn(b)));
  final secondOf = RegExp("\\bsecond\\s+(${_names(cast)})\\b", caseSensitive: false).firstMatch(text)?.group(1);
  final double_ = secondOf == null ? null : cast.byName(secondOf)?.name;
  if (person.isNotEmpty && says(r'clapping game|claps? (?:hands )?with|hand-?clap')) {
    for (var k = 0; k < 5; k++) {
      at(0.33 + k * 0.667, 'click', 0.8);
    }
    return Shot(id, 'twin_act', dur: 3.6, ex: {'place': place, 'who': double_ != null ? [double_] : inOrder.take(2).toList(), 'act': 'clap'});
  }
  if (double_ != null && says(r'turns?|leads?|steers?') && says('away')) {
    at(0.9, 'rustle', 0.4, d: 1.2);
    return Shot(id, 'twin_act', dur: 3.6, ex: {'place': place, 'who': [double_], 'act': 'turn'});
  }
  if (double_ != null && says(r'falls?|collapse|tumble')) {
    at(0.1, 'whoosh', 0.8, d: 1.0);
    at(1.2, 'thud', 0.8);
    return Shot(id, 'twin_act', dur: 3.0, ex: {'place': place, 'who': [double_], 'act': 'fall'});
  }
  final byHand = RegExp("\\b(?:grabs?|catches|takes?|seizes)\\s+(${_names(cast)})(?:'s|\u2019s)\\s+(?:hand|arm)\\b", caseSensitive: false).firstMatch(text);
  if (byHand != null) {
    final to = cast.byName(byHand.group(1))!.name, from = double_ ?? inOrder.firstWhere((n) => n != to, orElse: () => '');
    if (from.isNotEmpty && from != to) return Shot(id, 'pull', dur: 3.0, ex: {'place': place, 'who': [from, to], 'by': 'hand'});
  }
  if (person.isNotEmpty && says('bubble') && says(r'pops?|touch(?:es)?|bursts?|pokes?')) {
    final label = RegExp(r'["\u201c]([^"\u201d]+)["\u201d]').firstMatch(text)?.group(1);
    final of = RegExp("\\bmemor(?:y|ies) of (${_names(cast)})\\b", caseSensitive: false).firstMatch(text)?.group(1);
    final inside = cast.byName(label ?? of)?.name, big = says('huge|giant|big|enormous');
    final who = inOrder.firstWhere((n) => n != inside || of != null, orElse: () => inOrder.first);
    at(1.7, 'whoosh', 0.8, d: 0.5);
    at(1.75, 'sparkle', 0.9, d: 1.8);
    if (big) at(1.7, 'chimes', 1.0, d: 2.2);
    return Shot(id, 'bubble_burst', dur: big ? 4.2 : 3.4, ex: {
      'place': place, 'who': [who], if (inside != null) 'inside': inside, if (big) 'big': 1,
      if (says('rupees?|money|coins?')) 'label': '\u20b9' else if (inside == null && label != null) 'label': label,
    });
  }
  if (says(r'pulled|sucked|dragged') && says(r'through|into|inside') && says('door|light|tree') && order.isNotEmpty) {
    at(0, 'shimmer', 0.8, d: 3.5);
    for (var i = 0; i < order.length; i++) {
      at(0.5 + 0.9 * i, 'whoosh', 0.7, d: 0.8);
    }
    return Shot(id, 'tumble_in', dur: 1.4 + 0.9 * order.length, ex: {'who': order});
  }
  if (order.isNotEmpty && says(r'walks?|comes?|steps?|runs?|climbs?') && says(r'out (?:of|through)') && says('door')) {
    final all = [order.first, if (double_ != null) double_, ...order.skip(1).where((n) => n != double_)];
    at(0, 'shimmer', 0.7, d: 3.0);
    return Shot(id, 'door_out', dur: 2.2 + 0.7 * all.length, ex: {'place': place.startsWith('tree_door') ? place : night ? 'tree_door_night' : 'tree_door', 'who': all.take(5).toList()});
  }
  if (person.isNotEmpty && says('door') && says(r'clos(?:es?|ing)|shuts?') && says(r'runs?|reach(?:es)?|rushes')) {
    at(0, 'creak', 0.9, d: 2.6);
    for (var k = 0; k < 7; k++) {
      at(0.1 + k * 0.32, 'step', 0.7);
    }
    return Shot(id, 'door_reach', dur: 3.6, ex: {'who': [inOrder.last]});
  }
  if (person.isNotEmpty && place == 'tree_world' && says(r'bangs?|beats|knocks?|hits?') && says('bark|wall')) {
    // she is behind it: what we hear is far away
    for (var k = 0; k < 5; k++) {
      at(0.3 + k * 0.6, 'thud', 0.3);
    }
    return Shot(id, 'bang_inside', dur: 3.4, ex: {'place': night ? 'tree_door_night' : 'tree_door', 'who': [inOrder.first]});
  }
  if (person.isNotEmpty && says('no shadow|without a shadow')) {
    final none = double_ ?? inOrder.last;
    return Shot(id, 'shadowless', dur: 3.6, ex: {'place': place, 'who': [none, ...present.where((n) => n != none && cast.byName(n)?.kind == 'person').take(1)]});
  }
  if (order.isNotEmpty && says('eyes?') && says(r'glows?|glowing|glints?|gleams?|shines?|flash(?:es)?|turns? gold(?:en)?')) {
    at(0.8, 'shimmer', 0.9, d: 1.8);
    return Shot(id, 'eyes_glow', dur: 2.8, ex: {'place': place, 'who': [order.first], if (says(r'red')) 'red': 1});
  }
  if (person.isNotEmpty && says(r'face lights up|beams|lights up with')) {
    at(0.6, 'chimes', 0.7, d: 2.0);
    return Shot(id, 'lights_up', dur: 2.8, ex: {'place': place, 'who': [inOrder.first]});
  }
  if (place == 'tree_world' && person.length == 1 && says(r'kneels?|kneeling')) {
    at(0, 'shimmer', 0.6, d: 3.0);
    return Shot(id, 'lights_up', dur: 3.4, ex: {'place': place, 'who': [inOrder.first], 'kneel': 1});
  }
  if (person.isEmpty && says('bubbles?')) {
    at(0, 'shimmer', 0.6, d: 3.4);
    return Shot(id, 'lights_up', dur: 3.6, ex: {'place': place, 'bubbles': [for (final c in cast.all) if (c.kind == 'person') c.name].take(6).toList()});
  }
  if (place == 'tree_world' && person.isEmpty && says('lights?') && says(r'rises?|rising|floats?')) {
    at(0, 'sparkle', 0.7, d: 3.0);
    return Shot(id, 'lights_up', dur: 3.4, ex: {'place': place});
  }
  if (crowName.isNotEmpty && says(r'lands?|perch(?:es)?|sits?|settles')) {
    final host = RegExp("\\bon (${_names(cast)})(?:'s|\u2019s) (head|shoulder|arm)", caseSensitive: false).firstMatch(text);
    if (host != null || says('counter|table|post|stone|pole|fence') && !says('wall')) {
      at(0, 'flap', 0.8, d: 1.3, args: {'beats': 6});
      return Shot(id, 'crow_perch', dur: 2.8, ex: {
        'place': place, 'who': [crowName, if (host != null) cast.byName(host.group(1))!.name],
        'on': host == null ? 'counter' : host.group(2)!.toLowerCase() == 'head' ? 'head' : 'shoulder',
      });
    }
  }

  // the tree's own door, also when the scene itself is elsewhere
  final treeDoor = place.startsWith('tree_door')
      ? place
      : place.startsWith('tree') || _has(text, ['bark', 'tree door', "tree's door"]) ? (night ? 'tree_door_night' : 'tree_door') : null;
  if (treeDoor != null && _has(text, ['door']) && _has(text, ['close', 'closes', 'closing', 'shuts', 'shut'])) {
    at(0.2, 'creak', 1.0, d: 1.8);
    at(2.0, 'thud', 1.0);
    return Shot(id, 'door_open', dur: 3.2, ex: {'place': treeDoor, 'close': 1});
  }
  if (treeDoor != null && _has(text, ['door', 'bark']) && _has(text, ['open', 'opens', 'opening', 'glows']) && !_has(text, ['eye'])) {
    at(0.2, 'creak', 0.9, d: 2.0);
    at(0, 'shimmer', 0.7, d: 3.0);
    if (_has(text, ['bursts', 'burst', 'cracks', 'flash'])) at(0.3, 'thud', 1.0);
    return Shot(id, 'door_open', dur: 3.2, ex: {'place': treeDoor});
  }
  if (person.isNotEmpty && _has(text, ['bubble', 'bubbles'])) {
    // a memory bubble with someone inside it floats past (they are not there in person)
    final b = text.toLowerCase().indexOf('bubble');
    final inside = inOrder.firstWhere((n) => posIn(n) > b, orElse: () => inOrder.first);
    at(0, 'shimmer', 0.6, d: 3.4);
    return Shot(id, 'memory_bubble', dur: 3.4, ex: {'place': place, 'who': inside});
  }
  // a winged creature or a spirit flies across
  if (inOrder.isNotEmpty &&
      cast.byName(inOrder.first)?.look.creature?.flies == true &&
      _has(text, ['fly', 'flies', 'flying', 'floats', 'glides', 'swoops', 'flutters'])) {
    at(0, 'flap', 0.7, d: 'd*0.9', args: {'beats': 8});
    return Shot(id, 'walk', dur: 2.8, ex: {'place': place, 'who': inOrder.first, 'fly': 1});
  }
  final heldThing = giveThings.firstWhere((w) => _has(text, [w]), orElse: () => '');
  if (person.isNotEmpty && heldThing.isNotEmpty && !(person.length > 1 && _has(text, ['holds out'])) && _has(text, ['holds', 'holding', 'lifts', 'shows', 'carries'])) {
    return Shot(id, 'establish', dur: 3.2, ex: {'place': place, 'who': person.take(3).toList(), 'near': 1, 'hold': {inOrder.first: heldThing}});
  }
  if (person.length >= 2 && _has(text, ['gives', 'give', 'holds out', 'hands', 'hand over', 'hands over', 'offers', 'passes', 'pays'])) {
    final propNames = props.toList()..sort((a, b) => b.length.compareTo(a.length));
    var thing = propNames.firstWhere((n) => RegExp('\\b${RegExp.escape(n)}', caseSensitive: false).hasMatch(text),
        orElse: () => '');
    if (thing.isEmpty) {
      thing = giveThings.firstWhere((w) => _has(text, [w]), orElse: () => _has(text, ['pays']) ? 'money' : 'parcel');
    }
    at(0.7, 'whoosh', 0.3, d: 0.6);
    return Shot(id, 'give', dur: 3.2, ex: {'place': place, 'who': inOrder.take(2).toList(), 'thing': thing});
  }
  if (person.isNotEmpty && _has(text, ['jumps for joy', 'cheer', 'cheers', 'celebrate', 'celebrates', 'dance', 'dances', 'jump', 'jumps'])) {
    at(0.2, 'chimes', 0.5, d: 2.5);
    return Shot(id, 'cheer', dur: 3.0, ex: {'place': place, 'who': inOrder.take(3).toList()});
  }
  if (person.isNotEmpty && _has(text, ['faints', 'faint', 'passes out', 'collapses', 'falls down', 'swoons'])) {
    at(1.5, 'thud', 0.8);
    return Shot(id, 'faint_any', dur: 3.2, ex: {'place': place, 'who': person.first});
  }
  // known actions: one person, or several at once, or one after another
  final acting = actsIn(text, cast);
  final taught = gestureBook.keys.any((a) => RegExp('\\b${RegExp.escape(a)}', caseSensitive: false).hasMatch(text));
  // older, more detailed shots stay in charge of these
  final better = acting.length == 1 && (_has(text, ['sits up', 'wakes', 'music box', 'lamp', 'calendar', 'fruit', 'trunk', 'chest', 'photo', 'window', 'leaf', 'well', 'anklet', 'seed', 'sky']) ||
      const {'looks up', 'knocks'}.contains(acting.values.first) && place.startsWith('tree_door'));
  if (acting.isNotEmpty && !better && (acting.length > 1 || !taught)) {
    // what is in the hand: a drawing, or one of the simple things
    final held = props.where((n) => propBook[n]?.isPlace != true && (propBook[n]?.sizeM ?? 0.3) < 0.9 && RegExp('\\b${RegExp.escape(n)}', caseSensitive: false).hasMatch(text)).firstOrNull ??
        giveThings.firstWhere((w) => _has(text, [w]), orElse: () => '');
    // the others named in the line stand with them
    final who = {...acting.keys, ...inOrder}.take(4).toList()..sort((a, b) => posIn(a).compareTo(posIn(b)));
    var len = 2.6;
    for (final a in acting.values) {
      len = math.max(len, [for (final g in a.split('>')) math.max(1.6, builtInGestures[g]!.length)].fold(0.0, (a, b) => a + b) + 0.2);
    }
    return Shot(id, 'act', dur: math.min(len, 6.5), ex: {'place': place, 'who': who, 'acts': [for (final n in who) acting[n] ?? ''], if (held.isNotEmpty) ...{'thing': held, 'holder': inOrder.first, if (says(r'glows?|glowing|shines?')) 'shine': 1}});
  }
  // an action from the library ("waves", "shrugs"...), longest name first
  if (person.isNotEmpty) {
    final acts = gestureBook.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
    for (final a in acts) {
      if (RegExp('\\b${RegExp.escape(a)}', caseSensitive: false).hasMatch(text)) {
        return Shot(id, 'gesture', dur: math.max(2.6, gestureBook[a]!.length + 0.4),
            ex: {'place': place, 'who': inOrder.first, 'action': a});
      }
    }
  }
  // a drawing from the library (longest name first: "bullock cart" before "cart")
  final propNames = props.toList()..sort((a, b) => b.length.compareTo(a.length));
  final plain = text.replaceAll('-', ' '); // "light post" and "light-post" are the same thing
  final prop = propNames.firstWhere(
      (n) => RegExp('\\b${RegExp.escape(n.replaceAll('-', ' '))}', caseSensitive: false).hasMatch(plain),
      orElse: () => '');
  if (prop.isNotEmpty) {
    // it goes somewhere by itself: "a snake slithers across", "an auto stops near Bala"
    final first = inOrder.isEmpty ? -1 : posIn(inOrder.first);
    final at0 = plain.toLowerCase().indexOf(prop.toLowerCase().replaceAll('-', ' '));
    final mo = propBook[prop]?.motion ?? const Motion('still');
    final stops = _has(text, ['stops', 'stop', 'arrives', 'arrive', 'parks', 'comes to', 'reaches', 'pulls up', 'waits']);
    final lands = _has(text, ['lands', 'land', 'comes down', 'descends']);
    if ((first < 0 || at0 < first) && propBook[prop]?.isPlace != true &&
        (lands || stops || _has(text, ['slither', 'slithers', 'crawls', 'crawl', 'swims', 'swim', 'drives', 'drive', 'goes', 'moves', 'comes',
          'passes', 'runs', 'rolls', 'roll', 'hops', 'jumps', 'flies', 'fly', 'walks', 'speeds', 'races', 'rushes', 'floats', 'sails', 'crosses', 'enters', 'leaves']))) {
      if (mo.type == 'drive') at(0, 'rumble', 0.35, d: stops ? 2.8 : 4.0);
      if (mo.type == 'slither') at(0, 'rustle', 0.5, d: 4.0);
      if (mo.type == 'swim') at(0.6, 'drip', 0.5);
      if (mo.type == 'fly') at(0, 'whoosh', 0.4, d: 2.0);
      return Shot(id, 'prop_move', dur: 4.2, ex: {
        'prop': prop, 'place': place, if (person.isNotEmpty) 'who': inOrder.take(2).toList(),
        if (stops) 'stops': 1, if (lands) 'lands': 1,
        if (mo.type == 'slither' || _has(text, ['scared', 'afraid', 'shocked', 'towards', 'chases'])) 'scary': 1,
      });
    }
    if (person.isNotEmpty && ridable(prop) && _has(text, ['rides', 'ride', 'riding', 'sits on', 'rows', 'drives', 'goes on', 'comes on', 'arrives on'])) {
      at(0, mo.type == 'float' ? 'ripple_wash' : 'click', 0.3);
      return Shot(id, 'prop_move', dur: 4.2, ex: {'prop': prop, 'place': place, 'rider': inOrder.first, if (stops) 'stops': 1});
    }
    if (person.isNotEmpty) {
      if (_has(text, ['holds', 'holding', 'hold', 'carries', 'carrying', 'lifts', 'shows', 'with a', 'with the', 'with his', 'with her'])) {
        return Shot(id, 'establish', dur: 3.2, ex: {'place': place, 'who': person.take(3).toList(), 'near': 1, 'hold': {person.first: prop}});
      }
      return Shot(id, 'establish', dur: 3.2, ex: {'place': place, 'who': person.take(3).toList(), 'props': [prop]});
    }
    return Shot(id, 'prop_cu', dur: 3.0, ex: {'prop': prop, 'bg': cuBackground(place)});
  }
  if (_has(text, ['music box', 'musicbox'])) {
    final state = _has(text, ['stop', 'stops', 'slow', 'slows'])
        ? 'stop'
        : _has(text, ['key', 'turn', 'turns', 'wind', 'winds'])
            ? 'turn'
            : _has(text, ['play', 'plays', 'playing', 'tune', 'song'])
                ? 'play'
                : 'closed';
    if (state == 'turn') {
      for (final k in const [0.2, 0.6, 1.0]) {
        at(k, 'click', 0.6);
      }
    }
    return Shot(id, 'musicbox_cu', dur: 3.0, ex: {'state': state});
  }
  if (_has(text, ['lamp', 'flame', 'candle']) && person.isEmpty) {
    at(0, 'chimes', 0.6, d: 3.0);
    return Shot(id, 'lamp_cu', dur: 3.0);
  }
  if (_has(text, ['calendar'])) {
    at(0.4, 'shimmer', 0.4, d: 1.6);
    return Shot(id, 'calendar_cu', dur: 3.0);
  }
  if (_has(text, ['fruit']) && _has(text, ['reflection', 'reflect', 'smile', 'smiles', 'wink', 'winks'])) {
    return Shot(id, 'reflection_cu', dur: 4.0, ex: {'who': person.isEmpty ? 'Malli' : person.first, if (_has(text, ['wink', 'winks'])) 'wink': 1});
  }
  if (_has(text, ['fruit'])) {
    at(0, 'hum', 0.6, d: 3.4, args: {'f': 50});
    return Shot(id, 'fruit_cu', dur: 3.4);
  }
  if (_has(text, ['trunk', 'chest', 'lid'])) {
    at(0.4, 'creak', 1.0, d: 1.6);
    return Shot(id, 'trunk_open', dur: 3.2);
  }
  if (_has(text, ['mat', 'bed']) && _has(text, ['empty'])) {
    at(0, 'sparkle', 0.5, d: 2.4);
    return Shot(id, 'mat_empty', dur: 3.2);
  }
  if (_has(text, ['palm', 'hand']) && _has(text, ['dust', 'sparkle', 'sparkles', 'glitter', 'golden'])) {
    at(0.2, 'sparkle', 0.7, d: 2.0);
    return Shot(id, 'palm_cu', dur: 2.8, ex: {'who': person.isEmpty ? 'Malli' : person.first});
  }
  if (person.isNotEmpty && _has(text, ['wakes', 'wake', 'woke', 'sits up'])) {
    return Shot(id, 'wake', dur: 3.6, ex: {'who': person.first, 'place': bedroom});
  }
  if (person.isNotEmpty && _has(text, ['window']) && _has(text, ['face', 'pops', 'peeks', 'appears', 'head'])) {
    return Shot(id, 'window_peek', dur: 2.6, ex: {'who': person.first, 'place': bedroom, if (_has(text, ['munch', 'eating', 'chewing'])) 'munch': 1});
  }
  if (person.isNotEmpty && place != 'tree_world' && _has(text, ['kneel', 'kneels', 'kneeling']) && _has(text, ['tree'])) {
    at(0, 'shimmer', 0.4, d: 3.0);
    return Shot(id, 'kneel_tree', dur: 3.2, ex: {'who': person.first, 'place': place, if (_has(text, ['light', 'glow'])) 'light': 1});
  }
  if (person.isNotEmpty && _has(text, ['leaf']) && _has(text, ['lands', 'falls on', 'on her', 'on his', 'head', 'hair'])) {
    at(1.9, 'sparkle', 0.7, d: 1.2);
    return Shot(id, 'leaf_on', dur: 3.6, ex: {'who': person.first, 'place': place, 'after': 'blank'});
  }
  if (person.length >= 2 && _has(text, ['hug', 'hugs', 'holds', 'hold', 'together', 'embrace'])) {
    return Shot(id, 'two_shot', dur: 3.2, ex: {'who': person.take(2).toList(), 'hold': 1, 'place': cuBackground(place)});
  }
  if (person.isNotEmpty && _has(text, ['scratch', 'scratches', 'scratching', 'puzzled', 'confused', 'forgets', 'forgot'])) {
    return Shot(id, 'cu', dur: 2.8, ex: {
      'who': person.first, 'bg': cuBackground(place), 'expr': 'confused',
      if (_has(text, ['scratch', 'scratches', 'scratching', 'head'])) 'scratch': 1,
    });
  }
  if (person.isNotEmpty && _has(text, ['salute', 'salutes', 'saluting'])) {
    return Shot(id, 'cu', dur: 2.6, ex: {'who': person.first, 'bg': cuBackground(place), 'expr': 'blank', 'salute': 1});
  }
  if (person.isNotEmpty && _has(text, ['hands on', 'hand on her hip', 'hand on his hip', 'on her hips', 'on his hips'])) {
    return Shot(id, 'cu', dur: 2.6, ex: {
      'who': person.first, 'bg': cuBackground(place), 'hips': 1,
      'expr': _has(text, ['angry', 'cross', 'glare', 'glares', 'scold', 'scolds']) ? 'angry' : 'smug',
    });
  }
  if (person.length == 1 && _has(text, ['tear', 'tears', 'cries', 'crying', 'frowns', 'looks down', 'stares', 'lowers', 'blank', 'shocked'])) {
    final tear = _has(text, ['tear', 'tears', 'cries', 'crying']);
    final expr = _has(text, ['blank']) ? 'blank' : _has(text, ['shocked', 'wide']) ? 'surprised' : 'worried';
    return Shot(id, 'cu', dur: 2.6, ex: {
      'who': person.first, 'bg': cuBackground(place), 'expr': expr, if (tear) 'tear': 1,
      if (_has(text, ['looks down', 'lowers'])) 'look': [0, 0.9],
    });
  }
  if (_has(text, ['eye']) && _has(text, ['tree'])) {
    at(0.6, 'creak', 1.0, d: 1.6);
    at(0.8, 'rumble', 0.9, d: 3.0);
    return Shot(id, 'tree_eye', dur: 5.0);
  }
  if (_has(text, ['sky', 'ship', 'spaceship']) && _has(text, ['eye', 'ship', 'open', 'look'])) {
    at(0, 'rumble', 0.8, d: 4.0);
    sound.add({'type': 'riser', 'shot': id, 'dt': 1.4, 'd': 2.5, 'g': 0.6});
    sound.add({'type': 'hit', 'shot': id, 'dt': 1.4, 'g': 0.8});
    return Shot(id, 'sky_eye', dur: 4.0);
  }
  if (place == 'tree_world' && _has(text, ['lights', 'light', 'glow', 'kneel', 'kneels'])) {
    // inside the tree there is no tree to show: the place itself glows around whoever is there
    at(0, 'sparkle', 0.7, d: 3.0);
    at(0, 'shimmer', 0.6, d: 3.4);
    return Shot(id, 'establish', dur: 3.4, ex: {'place': place, 'who': (named.isNotEmpty ? named : present).take(3).toList(), 'glow': 1});
  }
  if (_has(text, ['lights', 'light']) && _has(text, ['rise', 'rising', 'float', 'up'])) {
    at(0, 'sparkle', 0.7, d: 3.0);
    at(0, 'shimmer', 0.6, d: 3.4);
    return Shot(id, 'lights_rise', dur: 3.4);
  }
  if (_has(text, ['leaves', 'leaf']) && _has(text, ['fall', 'falling', 'drift', 'blow'])) {
    at(0, 'rustle', 1.0, d: 3.4);
    at(0, 'chimes', 0.6, d: 3.4);
    return Shot(id, 'square_leaves', dur: 3.4, ex: {if (night) 'eve': 1});
  }
  if (_has(text, ['tree']) && _has(text, ['grow', 'grew', 'sway', 'glow', 'golden', 'stand', 'huge'])) {
    at(0, 'chimes', 1.0, d: 3.5);
    at(0, 'rustle', 0.8, d: 3.5);
    return Shot(id, place == 'square_eve' || night ? 'tree_sway' : 'square_tree',
        dur: 3.5, ex: {if (place == 'square_eve' || night) 'eve': 1});
  }
  if (_has(text, ['seed']) && _has(text, ['glow', 'warm', 'pulse', 'shine', 'hand', 'palm'])) {
    at(0, 'shimmer', 0.8, d: 2.8);
    at(0.3, 'sparkle', 0.6, d: 1.6);
    return Shot(id, 'seed_cu', dur: 2.8);
  }
  if (_has(text, ['well']) && (person.isEmpty || says(r'(?:looks?|peers?|peeks?|leans?|stares?|shouts?) (?:down )?(?:in|into|inside)'))) {
    at(0.4, 'drip', 0.8);
    at(0, 'hum', 0.5, d: 3.2, args: {'f': 48});
    return Shot(id, 'well_cu', dur: 3.2);
  }
  if (_has(text, ['stone']) && _has(text, ['glow', 'eye', 'shine'])) {
    at(0, 'hum', 0.7, d: 2.8, args: {'f': 55});
    at(0.3, 'shimmer', 0.6, d: 2.2);
    return Shot(id, 'stone_cu', dur: 2.8);
  }
  if (_has(text, ['photo', 'photograph', 'picture'])) {
    at(0, 'shimmer', 0.3, d: 3.6);
    return Shot(id, 'photo_full', dur: 3.6);
  }
  if (_has(text, ['anklet'])) {
    at(0.4, 'jingle', 0.8);
    at(1.6, 'jingle', 0.6);
    return Shot(id, 'anklet_cu', dur: 2.8);
  }
  if (crowName.isNotEmpty && !(person.isNotEmpty && posIn(inOrder.first) < posIn(crowName) && says(r'(?:flies|fly|rides?|sits?) on')) && _has(text, ['fly', 'flies', 'flew', 'land', 'lands', 'swoop', 'arrive'])) {
    if (place == 'forest') {
      at(0, 'flap', 0.9, d: 'd*0.6', args: {'beats': 6});
      at('d*0.6', 'thud', 0.5);
      return Shot(id, 'crow_land', dur: 2.8);
    }
    if (place == 'bedroom') {
      at(0, 'flap', 0.9, d: 'd*0.6', args: {'beats': 6});
      at('d*0.6', 'thud', 0.5);
      return Shot(id, 'crow_sill', dur: 2.8);
    }
    if ((place == 'square' || place == 'lane') && (person.isEmpty || says(r'lands?|wall|roof|fence|arrives?|comes?|flies in|watch(?:es)?|looks?'))) {
      at(0, 'flap', 0.9, d: 'd*0.55', args: {'beats': 6});
      at('d*0.55', 'thud', 0.5);
      return Shot(id, 'crow_wall', dur: 2.8);
    }
    at(0, 'flap', 0.9, d: 'd*0.9', args: {'beats': 8});
    return Shot(id, 'walk', dur: 2.6, ex: {'place': place, 'who': crowName});
  }
  if (inOrder.length >= 2 && _has(text, ['chases', 'chase', 'chasing', 'runs after', 'run after'])) {
    // the one being chased runs in front, the other close behind
    for (final (off, g) in const [(0.0, 0.6), (0.1, 0.45)]) {
      sound.add({'type': 'every', 'shot': id, 'step': 0.21, 'fx': 'step', 'g': g, 'skip': 1, 'off': off, 'frac': 0.95,
        'args': <String, num>{'soft': 0.7}});
    }
    return Shot(id, 'walk', dur: 3.0, ex: {'place': place, 'who': inOrder[1], 'with': inOrder[0], 'run': 1});
  }
  if (mover.isNotEmpty && _has(text, ['walk', 'walks', 'walking', 'run', 'runs', 'running', 'rush', 'goes', 'enter', 'leave', 'leaves',
      'hop', 'hops', 'crawls', 'sneaks', 'marches'])) {
    final mover = inOrder.first; // whoever the sentence starts with walks first
    final run = _has(text, ['run', 'runs', 'running', 'rush']);
    final step = run ? 0.36 : 0.41; // as the feet are seen
    sound.add({'type': 'every', 'shot': id, 'step': step, 'fx': 'step', 'g': 0.6, 'skip': 1, 'off': 0, 'frac': 0.95,
      'args': <String, num>{'soft': run ? 0.7 : 0.5}});
    if (cast.byName(mover)?.look.body == 'malli') {
      sound.add({'type': 'every', 'shot': id, 'step': step, 'fx': 'jingle', 'g': 0.4, 'skip': 2, 'off': 0.02,
        'frac': 0.95, 'args': <String, num>{}});
    }
    // the Golden Tree stands in the square: show it when the line mentions it
    final tree = place.startsWith('square') && _has(text, ['tree']);
    final away = _has(text, ['out of', 'away from', 'leaves', 'from the tree']);
    // "[Murugan walks to the tree with Young Grandma]": the second one walks along
    final others = inOrder.where((n) => n != mover).toList();
    final mate = others.isNotEmpty && _has(text, ['with', 'and', 'together', 'follows', 'follow']) ? others.first : null;
    // straight at us: when the script says so, and when people run for their lives
    final toward = RegExp(r"\b(?:towards?|to|at|near|nearer|closer to) (?:us|(?:the )?(?:camera|viewers?|audience|screen))\b", caseSensitive: false).hasMatch(text) ||
        run && (tree && away || _has(text, ['scared', 'afraid', 'terrified', 'panic', 'for their lives', 'for her life', 'for his life', 'in fear', 'screaming']));
    return Shot(id, 'walk', dur: run ? 3.0 : 3.8, ex: {
      if (toward) 'toward': 1,
      'place': place, 'who': mover, if (run) 'run': 1, if (tree) 'tree': 450, if (tree && away) 'away': 1,
      if (mate != null) 'with': mate,
    });
  }
  // Anything else: the place with the characters named (or present) standing in it.
  final who = named.isNotEmpty ? named : present;
  final glowy = _has(text, ['glow', 'shine', 'golden', 'magic', 'light']);
  if (glowy) at(0, 'shimmer', 0.5, d: 3.0);
  final tree = place.startsWith('square') && _has(text, ['tree']);
  return Shot(id, 'establish', dur: 3.0,
      ex: {'place': place, 'who': who.take(3).toList(), if (named.isNotEmpty && !tree) 'near': 1, if (glowy) 'glow': 1, if (tree) 'tree': 430, if (!glowy && !tree) 'generic': 1});
}

/// A short, readable summary of a planned shot (for the review screen).
String describeShot(Shot s) {
  final place = s.ex['place'] ?? s.ex['bg'] ?? '';
  final who = s.ex['who'];
  final String whoText = who is List ? who.join(', ') : (who ?? '').toString();
  return switch (s.kind) {
    'cu' => '${s.speaker} close-up · $place · ${s.ex['expr'] ?? ''}',
    'establish' => 'Wide shot · $place${whoText.isEmpty ? '' : ' · $whoText'}',
    'walk' => '$whoText ${s.ex['run'] != null ? 'runs' : 'walks'} · $place',
    'talk' => '${s.speaker} talking · $whoText · $place',
    'act' => '${[for (var i = 0; i < (who as List).length; i++) '${who[i]} ${'${(s.ex['acts'] as List)[i]}'.replaceAll('>', ', then ')}'.trim()].join(' · ')} · $place',
    'eat' => '$whoText eats ${s.ex['thing']} · $place',
    'scuffle' => '$whoText fight (comic) · $place',
    'twin_act' => '$whoText and the one who looks the same · $place',
    'bubble_burst' => '$whoText bursts a bubble · $place',
    'crow_perch' => '$whoText lands · $place',
    'door_out' => '$whoText out of the tree door',
    'door_reach' => '$whoText runs for the closing door',
    'shadowless' => '$whoText · no shadow · $place',
    'eyes_glow' => '$whoText · eyes glow · $place',
    'bang_inside' => '$whoText bangs on the bark from inside',
    'lights_up' => '${whoText.isEmpty ? 'lights' : whoText} · $place',
    'pull' => '$whoText (one pulls the other) · $place',
    'twin' => '$whoText and the one who looks the same · $place',
    'cuddle' => '$whoText · ${s.ex['heap'] == 1 ? 'a heap of ' : ''}${s.ex['thing']} · $place',
    'wall_cu' => 'the chart on the wall · $place',
    'embrace' || 'hug' => '$whoText hug · $place',
    'prop_move' => '${s.ex['prop']} ${s.ex['stops'] != null ? 'arrives' : s.ex['lands'] != null ? 'lands' : 'moves'} · $place${whoText.isEmpty ? '' : ' · $whoText'}',
    'prop_cu' => '${s.ex['prop']} (from your drawings) · $place',
    _ => s.kind.replaceAll('_', ' '),
  };
}
