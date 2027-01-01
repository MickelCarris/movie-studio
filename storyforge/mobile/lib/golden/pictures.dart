// Pictures made elsewhere (Gemini) as the look of a shot. The planned film is
// sorted into the few pictures it needs: one for each speaker in each scene
// (it serves all their lines there), and one for each thing that happens.
// For every picture there is a ready text for Gemini. Shots without a picture
// are drawn by the app as before.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'cast.dart';
import 'picture_act.dart';
import 'picture_deep.dart';
import 'picture_face.dart';
import 'picture_shot.dart';
import 'picture_split.dart';
import 'planner.dart';
import 'episode.dart' show Episode, lipsOf;
import 'scenes.dart' show Planned, Shot, blinkAt, indoors;
import 'stage.dart' show paintFog, paintRain;

/// One picture the film could use, and the shots it is for.
class PictureSlot {
  final String key; // the same after other lines of the script were changed
  final String title;
  final String? speaker; // who talks in it
  final String prompt; // the text for Gemini
  final int people; // how many faces it should show
  final List<String> shots = [];
  final List<String> lines = [];
  final bool bird; // a beak is not a mouth: no lips are opened on it
  PictureSlot(this.key, this.title, this.speaker, this.prompt, {this.people = 1, this.bird = false});
}

const _people = {
  'Malli': 'Malli, a cute 9-year-old Tamil village girl: warm brown skin, round face, big dark-brown eyes, thick soft eyebrows, small red bindi, black hair parted in the middle with two long braids tied with yellow ribbons, yellow cotton blouse with a thin red and gold border and a long yellow skirt',
  'Bala': 'Bala, a cute chubby 8-year-old Tamil village boy: warm brown skin, round cheeks, big dark-brown eyes, thin round glasses, short messy black hair, green T-shirt with thin white stripes and brown shorts',
  'Grandma': 'Grandma, a small kind old Tamil grandmother: wrinkled warm brown skin, white hair in a bun, round silver glasses, red bindi, dark red cotton sari with a thin gold border, walking stick',
  'Young Grandma': 'Young Grandma, a Tamil woman of about 25: warm brown skin, long black braid, red bindi, dark red cotton sari with a thin gold border',
  'Murugan': 'Murugan, the comic bossy Tamil village headman of about 50: brown skin, big round belly, big black moustache, short dark hair, white shirt, white dhoti and an orange shawl over one shoulder',
  'Kaakai': 'Kaakai, a clever black crow with shiny feathers and one raised eyebrow',
};

const _places = {
  'forest': 'in a deep green forest with old trees',
  'forest_night': 'in a deep forest at night, blue moonlight and thin mist between old trees',
  'village_night': 'in a small Tamil village at night, clay houses with tiled roofs, warm lamps, moonlight',
  'lane': 'on the mud lane of a small Tamil village, clay houses with tiled roofs and thatch',
  'kitchen': 'in an old Tamil village kitchen at night, clay stove, brass pots, warm lamp light',
  'kitchen_day': 'in an old Tamil village kitchen by day, clay stove, brass pots, sunlight from the window',
  'bedroom': 'in a simple village bedroom at night, a barred wooden window, moonlight and a small oil lamp',
  'bedroom_day': 'in a simple village bedroom in the morning, a barred wooden window with sunlight',
  'square': 'in the village square by day in front of the huge old Golden Tree',
  'square_eve': 'in the village square at night in front of the huge old Golden Tree with faintly glowing leaves',
  'murugan_room': "in the headman's room: wooden desk, old papers, framed pictures, ceiling fan",
  'shop': 'in a small Tamil village shop, shelves full of jars, sacks of rice, hanging bananas',
  'tree_world': 'in the strange golden world inside the magic tree: giant roots, floating glowing leaves, golden mist',
  'malli_night': 'in front of a small village house with a tiled roof and a kolam at the door, at night in moonlight',
  'tree_door': 'before a small secret door in the trunk of the huge Golden Tree',
  'tree_door_night': 'before a small secret door in the trunk of the huge Golden Tree at night, golden light shining out of its gaps',
};

const _faces = {
  'smile': 'a warm gentle smile',
  'surprised': 'wide surprised eyes and raised eyebrows',
  'worried': 'a worried look, eyebrows drawn up',
  'angry': 'an angry look, eyebrows pulled down',
  'sad': 'a sad look, wet eyes',
  'confused': 'a puzzled look, one eyebrow up',
};

const _style = 'Style: a beautiful frame from a modern 3D animated family film, big expressive eyes, soft real skin, rich detail, warm cinematic light, soft background blur. '
    'Wide picture, 16:9. No text, no letters, no logo, no border.';

String _colour(dynamic k) {
  final r = k.r as double, g = k.g as double, b = k.b as double, hi = math.max(r, math.max(g, b)), lo = math.min(r, math.min(g, b));
  if (hi < 0.22) return 'black';
  if (hi - lo < 0.1) return hi > 0.8 ? 'white' : 'grey';
  final deep = hi < 0.6 ? 'dark ' : '';
  if (r == hi && g > r * 0.8 && b < 0.6) return '${deep}yellow';
  if (r == hi && g > r * 0.5 && b < g) return hi < 0.65 ? 'brown' : 'orange';
  if (r == hi) return b > r * 0.55 ? '${deep}pink' : '${deep}red';
  if (g == hi) return '${deep}green';
  return r > g * 1.25 ? '${deep}purple' : '${deep}blue';
}

/// How [name] looks, in words for Gemini.
String lookInWords(String name, CastBook cast, [Map<String, String> told = const {}]) {
  final said = told.entries.where((e) => e.key.toLowerCase() == name.toLowerCase()).map((e) => e.value).firstOrNull;
  if (_people[name] case final p?) return p;
  if (said != null && said.trim().isNotEmpty) return '$name, ${said.trim()}';
  final c = cast.byName(name);
  if (c == null) return name;
  if (c.kind == 'crow') return '$name, a shiny black crow';
  final l = c.look;
  if (l.creature != null) return name;
  final what = switch (l.body) { 'bala' => 'a Tamil village boy', 'grandma' => 'an old Tamil village woman', 'murugan' => 'a Tamil village man', _ => 'a Tamil village girl' };
  return '$name, $what: ${_colour(l.hair)} hair, ${_colour(l.top)} top, ${_colour(l.bottom)} ${l.body == 'malli' ? 'skirt' : 'clothes below'}'
      '${l.glasses ? ', round glasses' : ''}${l.moustache ? ', a moustache' : ''}${l.bindi ? ', a red bindi' : ''}';
}

List<String> _whoIn(Shot s) {
  final w = s.ex['who'];
  return [
    if (w is List) for (final x in w) '$x' else if (w is String) w,
    if (s.ex['stage'] is Map)
      for (final x in ((s.ex['stage'] as Map)['who'] as List?) ?? const []) x is Map ? '${x['name'] ?? ''}' : '$x',
  ].where((x) => x.isNotEmpty).toSet().toList();
}

String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// The pictures the planned film could use, in the order of the story.
List<PictureSlot> pictureSlots(PlanResult plan, [Map<String, String> told = const {}]) {
  final cast = plan.episode.cast, out = <String, PictureSlot>{}, visits = <String, int>{};
  String? place;
  var close = false; // [place] is only known from a close-up so far
  for (final s in plan.episode.shots) {
    final p = s.ex['place'] as String?, bg = s.ex['bg'] as String?;
    if (p != null) {
      if (place != p) {
        if (!(close && place == cuBackground(p))) visits[p] = (visits[p] ?? 0) + 1;
        visits[p] ??= 1;
        place = p;
        close = false;
      }
    } else if (bg != null && bg != place && (place == null || close || cuBackground(place) != bg)) {
      visits[bg] = (visits[bg] ?? 0) + 1;
      place = bg;
      close = true;
    }
    final at = place ?? '', run = visits[at] ?? 1, where = _places[at] ?? 'in a small Tamil village';
    final air = [
      if (s.ex['weather'] == 'rain') 'It is raining.',
      if (s.ex['weather'] == 'fog') 'Thick fog.',
      if (s.ex['dread'] != null || s.ex['weather'] == 'dark') 'Dark, mysterious and tense mood, but nothing bloody.',
    ].join(' ');
    final speaker = s.speaker, body = speaker == null ? null : cast.byName(speaker);
    final PictureSlot slot;
    if (s.talks && body != null && body.kind != 'voice') {
      slot = out.putIfAbsent('say|${speaker!.toLowerCase()}|$at|$run', () {
        final face = _faces[s.ex['expr']] ?? 'a natural calm look';
        return PictureSlot(
            'say|${speaker.toLowerCase()}|$at|$run',
            '$speaker speaks',
            speaker,
            '${lookInWords(speaker, cast, told)}. Only $speaker in the picture, $where. $air\n'
            'Shown from the chest up, facing the camera, head straight, both eyes open and clearly visible, $face. '
            'The mouth is closed, lips together. Hands and hair do not touch the face.\n$_style',
            bird: body.kind == 'crow');
      });
    } else {
      final who = _whoIn(s).where((n) => cast.byName(n)?.kind != 'voice').toList();
      final piece = s.talks ? '' : (plan.lines[s.id] ?? (who.isEmpty ? 'The place, before anything happens' : '${who.join(' and ')} there, before anyone speaks'));
      final key = s.talks ? 'hear|$at|$run' : 'see|${_plain(piece)}|$at|$run';
      slot = out.putIfAbsent(
          key,
          () => PictureSlot(key, s.talks ? '${speaker ?? 'Narrator'} is heard' : piece, null,
              '${s.talks ? 'A quiet wide view' : 'What happens: $piece.'}${s.talks ? '' : ' It happens'} $where. $air\n'
              '${who.isEmpty ? '' : 'In the picture:\n${who.map((n) => '- ${lookInWords(n, cast, told)}').join('\n')}\nFaces turned towards the camera, mouths closed.\n'}$_style', people: math.min(4, who.length)));
    }
    slot.shots.add(s.id);
    if (s.talks) slot.lines.add(s.line!);
  }
  return out.values.toList();
}

/// A picture chosen for a slot.
class ChosenPicture {
  final String file;
  List<PicFace> faces;
  ChosenPicture(this.file, this.faces);
  Map<String, Object> toJson() => {'file': file, 'faces': [for (final f in faces) f.toJson()]};
  static ChosenPicture fromJson(Map j) => ChosenPicture('${j['file']}', [for (final f in (j['faces'] as List?) ?? const []) PicFace.fromJson(f as Map)]);
}

/// [ep] with its shots told which picture they are; the camera stands
/// somewhere else each time the same picture comes back.
Episode withPictures(Episode ep, List<PictureSlot> slots, Map<String, ChosenPicture> chosen) {
  final pic = <String, Map<String, Object>>{}, sides = <String, Map<String, int>>{};
  for (final slot in slots) {
    final c = chosen[slot.key];
    if (c == null) continue;
    for (var n = 0; n < slot.shots.length; n++) {
      final move = slot.speaker != null ? const ['in', 'close', 'left', 'close', 'out', 'right'][n % 6] : const ['in', 'right', 'close', 'left'][n % 4];
      // in one scene the first looks to the right, the next one to the left: so
      // they look at each other and not both past the camera
      final scene = slot.key.split('|').skip(slot.speaker == null ? 1 : 2).join('|'), here = sides[scene] ??= {};
      final side = slot.speaker == null ? 1 : (here[slot.speaker!] ??= here.length.isEven ? 1 : -1);
      pic[slot.shots[n]] = {...c.toJson(), 'move': move, 'side': side, 'people': slot.speaker != null ? 1 : slot.people};
    }
  }
  return Episode(ep.title, [
    for (final s in ep.shots)
      if (pic[s.id] case final p?) Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: s.line, ex: {...s.ex, 'pic': p}) else s
  ], ep.sound, cast: ep.cast);
}

/// A number that stays the same for a shot, in every film and on every phone.
int pictureSeed(String id) {
  var v = 7;
  for (final c in id.codeUnits) {
    v = (v * 31 + c) % 9973;
  }
  return v % 97;
}

final _acting = Expando<(ShotPicture, int, List<Actor>)>();

/// Who acts in a shot and how, worked out once for the whole shot.
List<Actor> actorsOf(Planned s, ShotPicture p, PicFace? speaker, CastBook? cast) {
  final had = _acting[s];
  if (had != null && identical(had.$1, p) && had.$2 == p.faces.length) return had.$3;
  final who = s.shot.speaker, pic = s.ex['pic'] is Map ? s.ex['pic'] as Map : const {}, side = (pic['side'] as num? ?? 1).toDouble(), expr = '${s.ex['expr'] ?? ''}';
  ActStyle style(String? name) {
    final c = cast?.byName(name);
    return ActStyle.of(name, body: c == null ? '' : '${c.look.body}', kind: c?.kind ?? '');
  }

  final seed = pictureSeed(s.id), lips = s.env == null ? null : lipsOf(s.env!), out = <Actor>[];
  if (p.faces.isEmpty) {
    if (p.deep?.cut != null && who != null && cast?.byName(who)?.kind != 'voice') {
      out.add(Actor(null, Act.make(s.d, seed, expr: expr, lips: lips, lead: s.lead, line: s.shot.line ?? '', side: side, style: style(who)), style(who)));
    }
  } else {
    final mid = p.faces.fold(0.0, (a, f) => a + f.midX) / p.faces.length;
    for (var i = 0; i < p.faces.length; i++) {
      final f = p.faces[i], talks = identical(f, speaker), st = style(f.who.isEmpty ? (talks ? who : null) : f.who);
      // two in one picture turn to each other
      final to = p.faces.length > 1 ? (f.midX < mid ? 1.0 : -1.0) : side;
      out.add(Actor(f, Act.make(s.d, seed + i * 13, expr: talks || speaker == null ? expr : '', lips: talks ? lips : null, lead: s.lead, line: talks ? s.shot.line ?? '' : '', side: to, style: st, by: pic['act'] as List?), st));
    }
  }
  _acting[s] = (p, p.faces.length, out);
  return out;
}

/// Films the picture of shot [s] at [t] seconds.
void paintPictureShot(ui.Canvas cv, Planned s, double t, ShotPicture p, CastBook? cast) {
  final who = s.shot.speaker, voice = who == null || const {'voice', 'crow'}.contains(cast?.byName(who)?.kind);
  final speaker = voice ? null : p.faceOf(who);
  final lips = speaker == null || s.env == null ? null : lipsOf(s.env!);
  final seed = pictureSeed(s.id);
  final shake = const {'shake', 'crash'}.contains(s.ex['cam']) ? 7.0 * math.max(0.12, 1 - t / 1.4) : 0.0;
  final pic = s.ex['pic'] is Map ? s.ex['pic'] as Map : const {}, place = '${s.ex['place'] ?? s.ex['bg'] ?? ''}', outside = !indoors.contains(place), now = s.t0 + t;
  final night = s.ex['dread'] != null || place.contains('night') || const {'square_eve', 'tree_world'}.contains(place);
  final expr = '${s.ex['expr'] ?? ''}';
  final alive = [
    for (var i = 0; i < p.faces.length; i++)
      liveFace(t, s.d, seed + i * 7, lips: identical(p.faces[i], speaker) ? lips : null, lead: s.lead, expr: speaker == null ? '' : expr, blink: blinkAt(t, seed + i * 5)),
  ];
  if (p.deep != null) {
    paintDeep(cv, p, t, s.d, alive, actorsOf(s, p, speaker, cast),
        speaker: speaker,
        move: '${pic['move'] ?? ''}',
        shake: shake,
        seed: seed.toDouble(),
        side: p.faces.length == 1 ? (pic['side'] as num? ?? 0).toDouble() : 0,
        night: night,
        air: const {'tree_world', 'square', 'square_eve', 'forest', 'forest_night', 'tree_door', 'tree_door_night'}.contains(place)
            ? Air.leaves
            : night && outside
                ? Air.seeds
                : Air.dust);
    if (s.ex['weather'] == 'fog' || outside && s.ex['dread'] != null) paintFog(cv, now, s.ex['weather'] == 'fog' ? 0.7 : 0.25);
    if (s.ex['weather'] == 'rain' && outside) paintRain(cv, now, 0.7);
    return;
  }
  paintPicture(
      cv, p, t, s.d, alive,
      speaker: speaker,
      flicker: p.faces.isEmpty && s.ex['dread'] != null,
      move: '${pic['move'] ?? ''}',
      shake: shake,
      seed: seed.toDouble());
  if (p.faces.isEmpty) _air(cv, now, const {'forest_night', 'village_night', 'square_eve', 'tree_door_night', 'tree_world', 'malli_night'}.contains(place));
  // mist drifts slowly through a night of fear, thicker when the script says so
  if (s.ex['weather'] == 'fog' || outside && s.ex['dread'] != null) paintFog(cv, now, s.ex['weather'] == 'fog' ? 0.8 : 0.4);
  if (s.ex['weather'] == 'rain' && outside) paintRain(cv, now, 0.7);
}

/// Dust in the light, or little glowing seeds at night: the air of a picture
/// with nobody in it is never quite still.
void _air(ui.Canvas cv, double t, bool night) {
  for (var i = 0; i < 26; i++) {
    double r(int k) {
      final v = math.sin(i * 12.9 + k * 78.2) * 43758.5453;
      return v - v.floorToDouble();
    }

    final deep = 0.4 + r(1) * 1.2, x = (r(2) * 1400 + t * (6 + 12 * r(3)) * deep + 26 * math.sin(t * 0.5 + i)) % 1400 - 60;
    final y = 760 - (r(4) * 800 + t * (7 + 10 * r(5)) * deep) % 800 + 16 * math.sin(t * 0.7 + i * 2.1);
    final a = (night ? 0.75 : 0.3) * math.pow(0.5 + 0.5 * math.sin(t * (0.8 + r(6)) + i * 1.7), 2), size = (night ? 2.0 : 1.6) * deep;
    if (night) cv.drawCircle(ui.Offset(x, y), size * 4.5, ui.Paint()..shader = ui.Gradient.radial(ui.Offset(x, y), size * 4.5, [ui.Color.fromRGBO(255, 190, 90, a * 0.4), const ui.Color(0x00FFBE5A)]));
    cv.drawCircle(ui.Offset(x, y), size, ui.Paint()..color = ui.Color.fromRGBO(255, 236, 190, a.toDouble()));
  }
}


/// Opens a picture not larger than a film needs it. The faces are measured on
/// this size.
Future<ui.Image> openPicture(Uint8List bytes) async {
  final buf = await ui.ImmutableBuffer.fromUint8List(bytes), d = await ui.ImageDescriptor.encoded(buf);
  try {
    final wide = d.width / d.height >= 1.2, w = d.width, h = d.height;
    final k = math.min(1.0, wide ? 1920 / w : 1600 / h);
    final codec = await d.instantiateCodec(targetWidth: (w * k).round(), targetHeight: (h * k).round());
    final f = await codec.getNextFrame();
    codec.dispose();
    return f.image;
  } finally {
    d.dispose();
    buf.dispose();
  }
}

/// The faces found in an opened picture, not more than [people]; in a picture
/// of one speaker it is the biggest one.
Future<List<PicFace>> facesIn(ui.Image im, {String? speaker, int people = 4}) async {
  if (people < 1) return [];
  final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (bd == null) return [];
  final fs = findFaces(PicPixels(bd.buffer.asUint8List(), im.width, im.height), atMost: speaker == null ? people : 3);
  if (speaker == null || fs.isEmpty) return fs;
  return [fs.reduce((a, b) => a.size >= b.size ? a : b)..who = speaker];
}

/// The files beside picture [file] that hold its layers.
List<String> deepFiles(String file) => ['$file.deep.json', '$file.back.png', '$file.cut.png'];

Future<ui.Image> _decode(Uint8List b) async {
  final c = await ui.instantiateImageCodec(b), f = await c.getNextFrame();
  c.dispose();
  return f.image;
}

/// The layers of picture [file], or null when it was not taken apart.
Future<DeepPicture?> openDeep(String file) async {
  final [info, back, cut] = [for (final f in deepFiles(file)) File(f)];
  if (!await info.exists() || !await back.exists()) return null;
  try {
    final j = jsonDecode(await info.readAsString()) as Map, d = base64Decode('${j['depth']}'), m = base64Decode('${j['mask']}');
    if (d.length != deepNx * deepNy || m.length != maskNx * maskNy) return null;
    return DeepPicture(j['cut'] == true ? await _decode(await cut.readAsBytes()) : null, await _decode(await back.readAsBytes()), Float32List.fromList([for (final v in d) v / 236]), m);
  } catch (_) {
    return null;
  }
}

/// Keeps the layers of [s] beside picture [file].
Future<void> saveDeep(String file, SplitPicture s) async {
  Future<ui.Image> image(Uint8List px, int w, int h) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  Future<void> png(ui.Image im, String to) async {
    final b = await im.toByteData(format: ui.ImageByteFormat.png);
    im.dispose();
    await File(to).writeAsBytes(b!.buffer.asUint8List(), flush: true);
  }

  final [info, back, cut] = deepFiles(file);
  if (s.cut != null) await png(await image(s.cut!, s.w, s.h), cut);
  final raw = await image(s.back, s.w, s.h);
  if (s.cut == null) {
    await png(raw, back);
  } else {
    final far = Uint8List(deepNx * deepNy * 4);
    for (var i = 0; i < s.depth.length; i++) {
      far[i * 4 + 3] = ((1 - s.depth[i]).clamp(0.0, 1.0) * 255).round();
    }
    final f = await image(far, deepNx, deepNy), pic = softPlace(raw, f), soft = await pic.toImage(s.w, s.h);
    await png(soft, back);
    pic.dispose();
    f.dispose();
    raw.dispose();
  }
  await File(info).writeAsString(
      jsonEncode({'cut': s.cut != null, 'depth': base64Encode([for (final v in s.depth) (v * 236).round().clamp(0, 255)]), 'mask': base64Encode(s.mask)}),
      flush: true);
}

/// Keeps the few pictures needed right now open: a whole film of them does not
/// fit into the memory of a phone.
class PictureReel {
  final _open = <String, ShotPicture>{};
  final _broken = <String>{};

  /// Takes a picture apart that was chosen before the app could do that. Set by
  /// the app; false = it stays flat.
  static Future<bool> Function(String file, {required bool people, required List<PicFace> faces})? split;

  Future<void> ready(Shot s) async {
    final p = s.ex['pic'];
    if (p is! Map) return;
    final key = '${p['file']}';
    if (_broken.contains(key)) return;
    if (_open.remove(key) case final had?) {
      _open[key] = had; // used last
      return;
    }
    try {
      final c = ChosenPicture.fromJson(p);
      final im = await openPicture(await File(c.file).readAsBytes());
      var deep = await openDeep(c.file);
      if (deep == null && split != null && await split!(c.file, people: (p['people'] as num? ?? 1) > 0, faces: c.faces)) deep = await openDeep(c.file);
      _open[key] = ShotPicture(im, c.faces, deep: deep);
    } catch (_) {
      _broken.add(key); // the picture is gone: the shot is drawn
    }
    while (_open.length > 2) {
      _open.remove(_open.keys.first)!.dispose();
    }
  }

  ShotPicture? of(Shot s) => switch (s.ex['pic']) { final Map p => _open['${p['file']}'], _ => null };

  void dispose() {
    for (final p in _open.values) {
      p.dispose();
    }
    _open.clear();
  }
}
