// Reading a script the way a reader does: who "she" is, who "the copy" is, who
// has lost a shadow, and which sentences belong together as one moment.
import 'art.dart' show CharLook;
import 'cast.dart';
import 'newcomers.dart' show ageAndGender, characterFromWords;
import 'planner.dart';

/// Someone who looks exactly like [l]: the same drawing, but never blinking, and
/// (when the story is about shadows) without one.
CharLook doubleLook(CharLook l, {bool noShadow = true, bool stare = true}) => CharLook(
    body: l.body, skin: l.skin, skinD: l.skinD, hair: l.hair, top: l.top, bottom: l.bottom, sleeve: l.sleeve, accent: l.accent,
    accent2: l.accent2, jewel: l.jewel, glassCol: l.glassCol, side: l.side, glasses: l.glasses, bindi: l.bindi, moustache: l.moustache,
    stick: l.stick, hairStyle: l.hairStyle, faceShape: l.faceShape, eyes: l.eyes, brows: l.brows, flower: l.flower, earrings: l.earrings,
    dimples: l.dimples, creature: l.creature, noShadow: noShadow, stare: stare);

String _any(Iterable<String> names) => (names.toList()..sort((a, b) => b.length.compareTo(a.length))).map(RegExp.escape).join('|');

/// The cast with everybody this script brings who needs no new drawing: exact
/// look-alikes ("Copy - the tree's copy of Malli") and voices nobody sees.
CastBook castOfScript(ParsedScript s, CastBook cast) {
  final more = <GoldenCharacter>[];
  final about = {for (final e in s.characters.entries) e.key.trim(): e.value};
  for (final sc in s.scenes) {
    for (final it in sc.items) {
      if (it.speaker != null) about.putIfAbsent(it.speaker!.trim(), () => '');
    }
  }
  final people = _any([for (final c in cast.all) if (c.kind != 'voice') c.name]);
  if (people.isEmpty) return cast;
  final all = [for (final sc in s.scenes) for (final it in sc.items) it.text].join('\n').toLowerCase();
  for (final e in about.entries) {
    if (e.key.isEmpty || cast.byName(e.key) != null) continue;
    final d = e.value;
    final voice = RegExp(r"\b(?:voice|heard|unseen)\b", caseSensitive: false).hasMatch(d) && RegExp(r"voice (?:in|from|inside|only|heard|behind)|(?:only|just) (?:a |the )?voice|'s voice|never seen|unseen|not seen|voice$", caseSensitive: false).hasMatch(d) ||
        RegExp(r"\bvoice$", caseSensitive: false).hasMatch(e.key);
    if (voice) {
      final v = characterFromWords(e.key, d.isEmpty ? 'a voice' : d, cast);
      final of = RegExp("\\b($people)(?:'s|’s)\\b", caseSensitive: false).firstMatch('${e.key} $d');
      final who = of == null ? null : cast.byName(of.group(1));
      more.add(GoldenCharacter(
          name: e.key, kind: 'voice', look: v.look, expr: v.expr, voiceFx: 'room', sayAs: '',
          enVoice: who?.enVoice ?? v.enVoice, enSpeed: who?.enSpeed ?? v.enSpeed, taVoice: who?.taVoice ?? v.taVoice, taStyle: who?.taStyle ?? v.taStyle));
      continue;
    }
    final like = RegExp("\\b(?:copy|double|twin|clone|duplicate|look-?alike|reflection|shape) of ($people)\\b|\\b(?:looks?|looking) (?:exactly |just )?like ($people)\\b|\\b(?:fake|false|second|other) ($people)\\b", caseSensitive: false).firstMatch('$d. ${e.key}') ??
        RegExp("\\b($people)(?:'s|’s) (?:copy|double|twin|clone|look-?alike)\\b", caseSensitive: false).firstMatch('$d. ${e.key}');
    if (like == null) continue;
    // "Young Grandma - looks like Grandma when she was nine" needs her own drawing
    if (RegExp(r'\b(?:young|younger|older|when (?:she|he) was|but (?:with|has|wears))\b', caseSensitive: false).hasMatch('${e.key} $d')) continue;
    final x = cast.byName([for (var i = 1; i <= like.groupCount; i++) like.group(i)].firstWhere((g) => g != null))!;
    more.add(GoldenCharacter(
        name: e.key, kind: x.kind, look: doubleLook(x.look, noShadow: all.contains('shadow')), expr: 'smile', enVoice: x.enVoice, enSpeed: x.enSpeed * 0.94,
        taVoice: x.taVoice, taStyle: '${x.taStyle}, but sweet, soft and a little too calm', sayAs: ''));
  }
  return more.isEmpty ? cast : CastBook([...cast.all, ...more]);
}

/// 'f' | 'm' | '' for someone in the cast.
String genderOf(GoldenCharacter c) {
  if (c.kind == 'crow') return 'm';
  if (c.kind == 'voice') return '';
  if (c.look.creature != null) return ageAndGender(c.name, c.taStyle).$1 ? 'f' : 'm';
  return c.look.body == 'malli' || c.look.body == 'grandma' ? 'f' : 'm';
}

/// The scenes with every "she", "his" and "the copy" written as a name, so each
/// sentence can be understood on its own.
List<ScriptScene> withNames(List<ScriptScene> scenes, CastBook cast) {
  final out = <ScriptScene>[];
  final seen = _any([for (final c in cast.all) if (c.kind != 'voice') c.name]);
  final doubles = [for (final c in cast.all) if (c.look.stare && c.kind != 'voice') c];
  final nameRe = RegExp("\\b(?:$seen)\\b", caseSensitive: false);
  for (final sc in scenes) {
    final r = ScriptScene(sc.heading, sc.dark);
    final last = <String, String>{}; // 'f'/'m' -> who was meant last
    final around = <String>[]; // the latest last
    void met(String? n) {
      final c = cast.byName(n);
      if (c == null) return;
      around
        ..remove(c.name)
        ..add(c.name);
      final g = genderOf(c);
      if (g.isNotEmpty) last[g] = c.name;
    }

    for (final m in nameRe.allMatches(sc.heading)) {
      met(m.group(0));
    }
    for (final it in sc.items) {
      if (it.speaker != null) {
        if (cast.byName(it.speaker)?.kind == 'person') met(it.speaker); // the crow is seldom "he"
        r.items.add(it);
        continue;
      }
      var text = it.text;
      for (final d in doubles) {
        final n = RegExp.escape(d.name);
        text = text.replaceAll(RegExp("\\b(?:the|a)\\s+(?:$n|copy girl|copy boy)\\b", caseSensitive: false), d.name);
        if (doubles.length == 1) text = text.replaceAll(RegExp(r'\b(?:the|a) (?:copy|double|look-?alike|twin|clone|fake girl|fake boy)\b', caseSensitive: false), d.name);
      }
      if (doubles.isNotEmpty) text = text.replaceAllMapped(RegExp("\\b(?:the )?real ($seen)\\b", caseSensitive: false), (m) => m[1]!);
      // "they both", "both girls": the two who are there
      final pair = [for (final n in around.reversed) if (cast.byName(n)?.kind == 'person') n];
      String two(String? g) => pair.where((n) => g == null || genderOf(cast.byName(n)!) == g).take(2).toList().reversed.join(' and ');
      if (!nameRe.hasMatch(text)) {
        for (final (re, g) in [(r'^(?:the )?(?:both|two) girls\b|^both of the girls\b', 'f'), (r'^(?:the )?(?:both|two) boys\b', 'm'), (r'^(?:they both|both of them|the two of them|they)\b', null)]) {
          final both = two(g);
          if (both.contains(' and ')) text = text.replaceFirst(RegExp(re, caseSensitive: false), both);
        }
      }
      final done = <String>[];
      for (final sentence in text.split(RegExp(r'(?<=[.;!?])\s+'))) {
        done.add(_named(sentence, last, cast, nameRe));
        for (final m in nameRe.allMatches(done.last)) {
          met(m.group(0));
        }
      }
      r.items.add(ScriptItem(null, done.join(' '), it.how));
    }
    out.add(r);
  }
  return out;
}

final _doesNext = RegExp(r'^(?:opens|closes|moves|turns|looks|stands|falls|smiles|laughs|is|are|was|has|starts|stops|comes|goes|glows|appears|wakes|speaks|grows|shakes|burns|breaks)$');
const _notNoun = {'and', 'but', 'then', 'as', 'while', 'to', 'with', 'from', 'by', 'in', 'on', 'at', 'for', 'again', 'away', 'back', 'up', 'down', 'off', 'out', 'into', 'over', 'a', 'the', 'slowly', 'suddenly', 'tightly', 'until'};

String _named(String s, Map<String, String> last, CastBook cast, RegExp nameRe) {
  final here = <String>{}; // who this sentence itself has named so far
  final out = StringBuffer();
  var i = 0;
  final re = RegExp("${nameRe.pattern}|\\b(?:she|he|her|his|him|hers)\\b", caseSensitive: false);
  for (final m in re.allMatches(s)) {
    out.write(s.substring(i, m.start));
    i = m.end;
    final w = m.group(0)!, low = w.toLowerCase();
    final c = cast.byName(w);
    if (c != null) {
      out.write(c.name);
      here.add(genderOf(c));
      continue;
    }
    final g = low == 'she' || low == 'her' || low == 'hers' ? 'f' : 'm', who = last[g];
    // "Bala opens his fist": his own, the reader needs no help
    if (who == null || here.contains(g)) {
      out.write(w);
      continue;
    }
    here.add(g);
    final next = RegExp(r"^\s+([a-z']+)", caseSensitive: false).firstMatch(s.substring(m.end))?.group(1)?.toLowerCase();
    // "a leaf beside her opens": not something of hers
    final beside = RegExp(r'\b(?:beside|behind|near|before|around|above|over|under|past|towards?|at|to|with|from|by|on) $', caseSensitive: false).hasMatch(s.substring(0, m.start));
    final own = low == 'his' || low == 'hers' || low == 'her' && next != null && !_notNoun.contains(next) && !(beside && _doesNext.hasMatch(next));
    out.write(own ? "$who's" : who);
  }
  out.write(s.substring(i));
  return out.toString();
}

/// Sentences that only make sense as one picture: they are kept together.
final _together = [
  r"\blamp\b.*\bbehind\b.*\bshadow\b",
  r"\bleaf\b.*\bopens?\b.*\bface\b",
  r"\bstops? (?:above|over|near)\b.*\b(?:cannot|can't|can not)\b",
  r"\breach(?:es)? for\b.*\bnot let go\b",
  r"\bopens? (?:his|her|the) (?:fist|hand|palm)\b.*\w",
  r"\bdoes not move\b.*\bshadow\b",
  r"\balready (?:standing |sitting )?(?:right )?behind\b",
  r"\btakes?\b.*\blooks? (?:sad|happy|surprised)\b",
  r"\bgrabs?\b.*\bhand\b.*\bface (?:appears?|shows?)\b",
  r"\bcrumbl(?:es?|ing)\b.*\b(?:smiles?|looks? at)\b",
  r"\bback to (?:us|the camera|\w+)\b.*\bturns?\b",
  r"\bchew(?:s|ing)?\b.*\bsnaps? open\b",
  r"\blaughs?\b.*\bdies\b",
  r"\bties\b.*\brope\b.*\bholds?\b",
  r"\bclimbs? down\b.*\brope\b",
  r"\bpulls?\b.*\bcomes? up\b",
  r"\bturns? (?:around|round)\b.*\bstanding (?:right )?(?:there|behind)\b",
  r"\bsplash\b.*\bthrows?\b",
  r"\bjumps? back\b.*\b(?:feels?|scratch(?:es)?)\b",
  r"\bskips?\b.*\bshadow follows\b",
  r"\btightens?\b.*\blooks? away\b",
].map((p) => RegExp(p, caseSensitive: false)).toList();

bool belongTogether(String text) => _together.any((r) => r.hasMatch(text));

/// A sentence that tells how things are, not something that happens.
final stateOnly = RegExp(
    r"^(?:(?:it is |all )?(?:dark|black|silence|night|total silence|nothing)|(?:[A-Z][\w']*(?: [A-Z][\w']*)? )(?:is|are|was) (?:old|young|small|tall|alone|awake|asleep|safe|free|still|silent|himself|herself|human)(?: again)?|[A-Z][\w']* (?:does|do|did|is|has|can|could) ?not|every(?:thing|one) (?:else )?(?:has|have) .*\bexcept\b.*|.*\bmakes? no sound|the (?:laugh|smile|sound|humming|breathing|chewing) (?:dies|fades|stops|is gone))\.?$",
    caseSensitive: false);

/// Who walks about without a shadow while the story goes on.
class ShadowTale {
  final Set<String> lost = {};
  /// Golden veins growing on someone: name -> how far (0..1).
  final Map<String, double> veins = {};
  /// Who is outside the window of this scene.
  final Set<String> outside = {};

  /// What [text] changes. [people]: the names in it; [speaker]: who says it.
  void hear(String text, List<String> people, {String? speaker}) {
    final low = text.toLowerCase();
    if (!low.contains('shadow') && !low.contains('vein')) return;
    if (speaker != null) {
      if (RegExp(r"\bmy shadow (?:is|'s|has) (?:gone|missing|stolen|disappeared)|\blost my shadow\b").hasMatch(low)) lost.add(speaker);
      return;
    }
    if (people.isEmpty) return;
    if (RegExp(r"\bexcept (?:him|her|\w+'?s?)\b|\b(?:has|have) no shadow\b|\bwithout a shadow\b|\bshadow (?:is|has) (?:gone|vanished|disappeared)\b|\bsteals?\b.*\bshadow\b").hasMatch(low) && !low.contains('returns')) {
      lost.add(people.firstWhere((p) => low.contains("${p.toLowerCase()}'s shadow"), orElse: () => people.first));
    }
    if (RegExp(r"\bshadow\b.*\b(?:returns?|comes? back|sticks? to|joins?|goes back|runs? home|salutes?)\b").hasMatch(low)) {
      lost.removeWhere((n) => people.contains(n));
    }
    if (low.contains('vein')) {
      final who = people.last;
      if (RegExp(r'\bvanish|\bfade|\bdisappear|\bgone\b').hasMatch(low)) {
        veins.clear();
      } else {
        veins[who] = (veins[who] ?? 0) + 0.4;
      }
    }
  }
}

