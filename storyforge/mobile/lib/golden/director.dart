// The Director: one look at the whole script by Gemini (free), which checks the
// app's reading of every action line and corrects the wrong ones. Everything it
// answers is checked here; without internet the app's own reading is used.
import 'cast.dart';
import 'planner.dart';
import 'scenes.dart' show Shot;
import 'stage.dart' show StageError, checkStage, stageFx, stageThings;

/// One picture of a line: a plain sentence the app acts itself, or a staged moment.
class Beat {
  final String line;
  final Map<String, Object?>? stage;
  final List<String> who;
  const Beat(this.line, {this.stage, this.who = const []});
  Map<String, Object?> toJson() => {if (line.isNotEmpty) 'line': line, if (stage != null) 'stage': stage, if (who.isNotEmpty) 'who': who};
}

/// Corrected lines: key = [lineKey] of the scene and the line as written.
typedef Directions = Map<String, List<Beat>>;

String lineKey(int scene, String text) => '$scene|${text.trim().toLowerCase()}';

/// All the action lines, in order: (scene, text).
List<(int, String)> actionLines(ParsedScript s) => [
      for (var i = 0; i < s.scenes.length; i++)
        for (final it in s.scenes[i].items)
          if (it.speaker == null && musicNote(it.text) == null) (i, it.text)
    ];

String _shown(Shot s) {
  final st = s.ex['stage'];
  if (st is! Map) return describeShot(s) + (s.ex['generic'] == 1 ? ' (NOT UNDERSTOOD: people only stand there)' : '');
  final things = {for (final t in (st['things'] as List? ?? const [])) '${(t as Map)['what']}'};
  return 'acted by ${(s.ex['who'] as List).join(' and ')}${things.isEmpty ? '' : ' with ${things.join(', ')}'}';
}

String directorPrompt(ParsedScript script, PlanResult plan) {
  final b = StringBuffer(), byId = {for (final s in plan.episode.shots) s.id: s};
  var n = 0;
  for (var i = 0; i < script.scenes.length; i++) {
    b.writeln('SCENE ${i + 1}: ${script.scenes[i].heading}');
    for (final it in script.scenes[i].items) {
      if (it.speaker != null) {
        b.writeln('  ${it.speaker}: ${it.text}');
      } else if (musicNote(it.text) == null) {
        n++;
        b.writeln('  #$n [${it.text}]');
        final ids = plan.lineShots[lineKey(i, it.text)] ?? const <String>[];
        b.writeln(ids.isEmpty
            ? '     app shows: NOTHING'
            : '     app shows: ${ids.map((id) => '"${plan.lines[id] ?? ''}" -> ${byId[id] == null ? '' : _shown(byId[id]!)}').join(' ; ')}');
      }
    }
  }
  return '''You are the director of a 2D cartoon. An app has read this script and says what it will show for every action line (#number).
Find the lines where the picture is WRONG or something is missing: the wrong person acts, an action or thing is left out, a person is there who can't be, "NOT UNDERSTOOD", "NOTHING". Leave every good line alone.
Characters: ${[for (final c in plan.episode.cast.all) if (c.kind != 'voice') '${c.name}${c.kind == 'crow' ? ' (a crow)' : ''}'].join(', ')}.

$b
For each wrong line give its beats: 1 to 4 pictures, in order, that show exactly what the line says, no more. A beat is one of
1. {"line": "a short plain sentence"}: one person or two, by name, one action. The app acts sentences like: Bala trips over a stone. Malli hides behind Grandma. Murugan slips on a banana peel. Bala gives the murukku to Malli. Malli hugs Bala. Grandma stirs the pot. Bala chases Malli. Malli climbs the tree. Bala faints. Murugan points. Malli cries. Bala digs. Malli opens the box. Bala throws the ball to Malli. Grandma lights the lamp. Malli whispers to Bala. Bala runs away. Kaakai lands on Murugan's head. A shadow moves behind Malli. The door creaks open by itself. Bala leans over the well.
2. {"who": ["Bala", "Malli"], "stage": STAGE} when no such sentence fits. The people in "who" are A, B, C...
STAGE: {"length": seconds 2..6, "actors": [{"who": "A", "keys": [KEY, ...]}], "things": [THING, ...], "fx": [FX, ...]}
x = pixels from the middle (right is +, keep -300..300), y = pixels above the ground. Children are 205 tall, adults 250; people next to each other are about 110 apart, touching about 80.
KEY: {"t": seconds, and only what changes: "x", "y", "way": stand|walk|run|sit|kneel|lie|back|fly, "face": -1 left..1 right, "lean": degrees, "front"/"back": a hand as [forward, up] in % of body height (hanging [14,34], chest [6,55], ahead [24,60], above the head [8,100]) or a spot like "head", "mouth", "B.shoulder", "B.hand", or null, "expr": smile|angry|blank|confused|dazed|smug|surprised|worried, "mouth": 0..1, "eyes": 1 = closed, "look_up": -1..1, "shake": 0..4, "fade": 1 = invisible}
THING: {"what", "size": pixels, "behind": true, "keys": [{"t", "x", "y", "turn", "in": "A.hand", "hide": true, "open": 0..1}]}; the app can draw: ${(stageThings.toList()..sort()).join(', ')}, ladle, book, money, letter, murukku.
FX: {"what", "from", "to", "x", "y" or "at": "A.head"}: ${(stageFx.toList()..sort()).join(', ')}.
Movements must look natural: hands reach what they touch, nobody floats, people face what they look at.
Answer with ONLY JSON: {"lines": [{"n": 3, "why": "short", "beats": [...]}]}. {"lines": []} if everything is right.''';
}

/// Reads the Director's answer. Beats that can't be shown are left out; a line
/// without a good beat keeps the app's own reading.
Directions readDirector(Object? j, ParsedScript script, CastBook cast) {
  if (j is! Map || j['lines'] is! List) throw StageError('"lines" is missing.');
  final all = actionLines(script), out = <String, List<Beat>>{};
  for (final l in (j['lines'] as List).whereType<Map>()) {
    final n = l['n'] is num ? (l['n'] as num).toInt() : int.tryParse('${l['n']}') ?? 0;
    if (n < 1 || n > all.length || l['beats'] is! List) continue;
    final beats = <Beat>[];
    for (final b in (l['beats'] as List).whereType<Map>().take(4)) {
      if (b['stage'] != null) {
        final who = [for (final w in (b['who'] as List? ?? const [])) cast.byName('$w')];
        if (who.any((c) => c == null || c.kind == 'voice')) continue;
        try {
          final spec = checkStage(b['stage']);
          final ids = {for (final a in spec['actors'] as List) '${(a as Map)['who']}'};
          if (ids.any((i) => i.codeUnitAt(0) - 65 >= who.length)) continue;
          beats.add(Beat('', stage: spec, who: [for (final c in who) c!.name]));
        } on StageError {
          continue;
        }
      } else {
        final t = '${b['line'] ?? ''}'.trim().replaceAll(RegExp(r'[\[\]]'), '');
        if (t.isNotEmpty && t.length <= 140) beats.add(Beat(t));
      }
    }
    if (beats.isNotEmpty) out[lineKey(all[n - 1].$1, all[n - 1].$2)] = beats;
  }
  return out;
}

Map<String, Object?> directionsToJson(Directions d) => {for (final e in d.entries) e.key: [for (final b in e.value) b.toJson()]};

/// Directions saved with an episode (made by an older app: what no longer works is dropped).
Directions directionsFromJson(Object? j) {
  final out = <String, List<Beat>>{};
  if (j is! Map) return out;
  for (final e in j.entries) {
    final beats = <Beat>[];
    for (final b in (e.value is List ? e.value as List : const []).whereType<Map>()) {
      try {
        beats.add(Beat('${b['line'] ?? ''}', stage: b['stage'] == null ? null : checkStage(b['stage']), who: [for (final w in (b['who'] as List? ?? const [])) '$w']));
      } on StageError {
        continue;
      }
    }
    if (beats.isNotEmpty) out['${e.key}'] = beats;
  }
  return out;
}
