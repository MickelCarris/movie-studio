// Draws a real thing the way an artist does: look at photos of it, draw it,
// put the drawing beside the photo and correct it, and think about how the real
// thing moves. Photos come from Wikimedia Commons (then Openverse), only ones
// that are free to use, or from the phone. They are looked at, never copied into
// the film; their makers are credited.
// Free limit: one request to draw and one to check. A third only when an answer
// can't be read.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

import '../core/app_settings.dart';
import '../golden/cx.dart';
import '../golden/props.dart';

class RefPhoto {
  final Uint8List bytes;
  final String mime, credit;
  const RefPhoto(this.bytes, this.mime, this.credit);
}

const _agent = {'User-Agent': 'GoldenSeedStories/1.0 (personal animation app)'};

String _plain(Object? html) => '${html ?? ''}'.replaceAll(RegExp(r'<[^>]*>'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Up to [max] free photos of [thing]; an empty list when there are none or no internet.
Future<List<RefPhoto>> findPhotos(String thing, {int max = 2, http.Client? client}) async {
  final h = client ?? http.Client();
  final found = <(String url, String credit)>[];
  final q = thing.replaceAll('-', ' ').trim();
  try {
    final r = await h.get(
        Uri.https('commons.wikimedia.org', '/w/api.php', {
          'action': 'query', 'generator': 'search', 'gsrnamespace': '6',
          'gsrsearch': 'filetype:bitmap haslicense:unrestricted|attribution $q',
          'gsrlimit': '8', 'prop': 'imageinfo', 'iiprop': 'url|mime|extmetadata',
          'iiextmetadatafilter': 'LicenseShortName|Artist', 'iiurlwidth': '640', 'format': 'json', 'formatversion': '2', //
        }),
        headers: _agent).timeout(const Duration(seconds: 20));
    if (r.statusCode == 200) {
      final pages = ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['query'] as Map?)?['pages'] as List? ?? const [];
      final l = pages.cast<Map>().toList()..sort((a, b) => ((a['index'] as num?) ?? 99).compareTo((b['index'] as num?) ?? 99));
      for (final p in l) {
        final i = ((p['imageinfo'] as List?) ?? const []).firstOrNull as Map?;
        final m = (i?['extmetadata'] as Map?) ?? const {};
        final lic = _plain((m['LicenseShortName'] as Map?)?['value']);
        // free to use, at most with a credit; "share alike" is left out
        if (i == null || !RegExp(r'^(cc0|public domain|pd|cc by \d)', caseSensitive: false).hasMatch(lic)) continue;
        if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(i['mime'])) continue;
        final who = _plain((m['Artist'] as Map?)?['value']);
        found.add(('${i['thumburl'] ?? i['url']}', '${who.isEmpty ? 'Wikimedia Commons' : who} ($lic, Wikimedia Commons)'));
      }
    }
  } catch (_) {}
  if (found.isEmpty) {
    try {
      final r = await h
          .get(Uri.https('api.openverse.org', '/v1/images/', {'q': q, 'license': 'cc0,pdm,by', 'page_size': '6'}), headers: _agent)
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) {
        for (final p in ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['results'] as List? ?? const []).cast<Map>()) {
          if (!const {'cc0', 'pdm', 'by'}.contains(p['license'])) continue;
          found.add(('${p['thumbnail'] ?? p['url']}', '${_plain(p['creator'])} (${p['license']}, Openverse)'));
        }
      }
    } catch (_) {}
  }
  final out = <RefPhoto>[];
  for (final (url, credit) in found.take(max + 2)) {
    if (out.length == max) break;
    try {
      final r = await h.get(Uri.parse(url), headers: _agent).timeout(const Duration(seconds: 25));
      final mime = (r.headers['content-type'] ?? '').split(';').first.trim();
      if (r.statusCode != 200 || !mime.startsWith('image/') || r.bodyBytes.length > 6 << 20) continue;
      out.add(RefPhoto(r.bodyBytes, mime, credit));
    } catch (_) {}
  }
  return out;
}

/// A photo from the phone, made small enough to send.
Future<RefPhoto> ownPhoto(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 768);
  final img = (await codec.getNextFrame()).image;
  final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  img.dispose();
  return RefPhoto(png, 'image/png', '');
}

/// The drawing as a picture, so its maker can look at it.
Future<Uint8List> pictureOf(PropDef p) async {
  final rec = ui.PictureRecorder();
  final cv = ui.Canvas(rec);
  cv.drawRect(const ui.Rect.fromLTWH(0, 0, 768, 576), ui.Paint()..color = const ui.Color(0xFFE9DFCB));
  if (p.isPlace) {
    drawProp(Cx(cv), p, 384, 504, 432, 0, shadow: false);
  } else {
    final h = p.aspect > 1.45 ? 690 / p.aspect : 470.0;
    drawProp(Cx(cv), p, 384, 288 + h / 2, h, 0.6);
  }
  final img = await rec.endRecording().toImage(768, 576);
  final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  img.dispose();
  return png;
}

const _format = '''The JSON: {"name": "...", "detailed": true, "aspect": width/height (0.1-14), "size_m": real height in metres, "spine": y of the body line (snakes, fish), "motion": {...}, "parts": [...]}
A 100 x 100 box, x right, y DOWN, standing on y = 100, filling the box. Anything with a front faces RIGHT.
x is stretched by "aspect": a circle of height 20 is 20/aspect wide.
Parts, drawn back to front, 10 to 150 of them:
- "shape": "path" (smooth closed outline through its points; use it for everything natural), "polygon" (straight edges), "ellipse" and "rect" (x, y, w, h, "round"), "curve" (smooth line: points, "width", "width_end" to taper), "line".
- "color" "#rrggbb" and "color2": real colours blend into each other ("blend": down|right|up|corner).
- "finish": matte|soft|shiny|wet|metal|glass. The app adds light, shade, shine and shadow itself: do not draw them.
- "texture": none|veins|scales|speckles|fur|wood|ribs|rust|stone, "texture_color". A leaf also has "rib": [root, middle, tip] as three [x,y].
- "inside": true with "soft_edge": 1-12 paints a patch only on the solid part before it (a blush, stains, markings, a pale belly).
- "opacity" 0.1-1. "shade": false for tiny flat details.
- "move": "spin" (wheels, fans), "leg" (with "pivot" at the hip and "phase" 0-1 for its turn in the step), "flap" (wings, "pivot" at the shoulder), "fin", "sway", "flick" (a snake's tongue), "glow" (lamps).
- In wind: "pivot" = where a leaf is held, "bend" 0-2.
Think like someone who has watched the real thing move, then give "motion": {"type": still|slither|swim|drive|wind|roll|hop|walk|fly|hang|float, "speed": its own lengths per second, "amount": 0.3-2, "waves": bends along the body, "root": [x,y] it hangs or grows from}. A slithering body is drawn straight along x with the tail left and the head right.''';

String lifePrompt(String thing, {required int photos, bool place = false, String detail = ''}) =>
    '''You are a careful nature and object illustrator for a 2D animated film (an Indian village, warm colours). You draw as JSON.
Draw: "$thing"${detail.isEmpty ? '' : '\nIt must be like this: $detail'}
${photos == 0 ? 'Picture the real thing in your mind first.' : 'The photo${photos > 1 ? 's show' : ' shows'} the real thing: study it. Ignore a photo that shows something else.'}
Before drawing, notice: the outline and its proportions, which parts there are and where they join, the real colours and how they change across it, the surface, and the small details that make people say "yes, that is it".
Draw it as it is in India if it differs there. Your own drawing in a clean side view (or the view that shows it best): the photo is only to learn from. No text, no brand names or logos.
${place ? 'This is a whole PLACE: "kind": "place", "aspect": 1.78, cover the whole box edge to edge, the first part is the sky or back wall, the floor from y = 80 to 100, keep x 30-70 clear near y = 90 because people stand there. No people. No "motion".\n' : ''}$_format
Answer with ONLY the JSON.''';

String checkPrompt(String thing, PropDef p, bool photo) => '''${photo ? 'The first picture is a photo of a real "$thing". The last picture' : 'The picture'} is your own drawing of "$thing" made from this JSON:
${jsonEncode(p.toJson())}
Look at it as a strict art teacher. Would anyone know at once what it is? Check the outline, proportions, parts that float, overlap wrongly or are missing, wrong colours, missing details, and whether "motion" and "size_m" fit the real thing.
If it is already right, answer {"ok": true}. Otherwise answer with the complete corrected JSON.
$_format
Answer with ONLY JSON.''';

/// Draws [thing] from life. [photo]: the user's own photo (then none are searched for).
/// [onStep] says what is happening. Throws [PropError] with a plain reason.
Future<PropDef> drawFromLife(String thing,
    {bool place = false,
    String detail = '',
    RefPhoto? photo,
    void Function(String)? onStep,
    http.Client? client,
    String? key,
    String? model,
    Future<void> Function(Duration) wait = Future.delayed}) async {
  final s = key == null ? await AppSettings.load() : null;
  final k = key ?? s!.firstGeminiKey;
  if (k.isEmpty) throw PropError('Add your Gemini key in Settings first (it is free).');
  final m = model ?? ((s?.geminiModel.trim().isEmpty ?? true) ? 'gemini-flash-latest' : s!.geminiModel.trim());
  final h = client ?? http.Client();
  final name = thing.trim().toLowerCase();

  Future<String> ask(String prompt, List<(Uint8List, String)> pictures) async {
    var why = '', light = false;
    for (var i = 0; i < 4; i++) {
      final http.Response r;
      try {
        r = await h
            .post(
                Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/'
                    '${light ? 'gemini-flash-lite-latest' : m}:generateContent'),
                headers: {'Content-Type': 'application/json', 'x-goog-api-key': k},
                body: jsonEncode({
                  'contents': [
                    {
                      'role': 'user',
                      'parts': [
                        for (final (b, mime) in pictures) {'inlineData': {'mimeType': mime, 'data': base64Encode(b)}},
                        {'text': prompt}
                      ]
                    }
                  ],
                  'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.3},
                }))
            .timeout(const Duration(minutes: 4));
      } on TimeoutException {
        why = 'Gemini took too long';
        light = true;
        continue;
      } on Exception catch (e) {
        // A line that breaks once (weak signal, the phone asleep, a change of
        // network) is not "no internet": try again, and say what it was.
        final e0 = '$e'.toLowerCase();
        why = e0.contains('failed host lookup') || e0.contains('unreachable')
            ? "The phone could not reach Gemini's server"
            : 'The connection to Gemini broke off';
        if (i < 3) await wait(Duration(seconds: 3 * (i + 1)));
        continue;
      }
      if (r.statusCode == 500 || r.statusCode == 503) {
        why = 'Gemini is busy';
        if (i == 2) light = true;
        await wait(Duration(seconds: 12 * (i + 1)));
        continue;
      }
      if (r.statusCode == 429) throw PropError("Gemini's free limit is used up for now. Try again later.");
      if (r.statusCode != 200) throw PropError('Gemini could not draw it (HTTP ${r.statusCode}).');
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final parts = (((d['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?;
      return (parts ?? const []).map((p) => (p as Map)['text'] ?? '').join();
    }
    throw PropError('$why. Try again in a few minutes.');
  }

  Map read(String t) {
    final i = t.indexOf('{'), j = t.lastIndexOf('}');
    if (i < 0 || j <= i) throw PropError('no JSON in the answer');
    try {
      return jsonDecode(t.substring(i, j + 1)) as Map;
    } on FormatException catch (e) {
      throw PropError('the JSON is broken (${e.message})');
    }
  }

  PropDef make(Map j) => PropDef.fromJson({...j, 'name': _short(name), 'detailed': true, if (place) 'kind': 'place'});

  onStep?.call(photo != null ? 'Looking at your photo' : 'Looking for photos of $thing');
  final photos = photo != null ? [photo] : await findPhotos(thing, client: client);
  final looks = [for (final p in photos) (p.bytes, p.mime)];
  final credits = [for (final p in photos) if (p.credit.isNotEmpty) p.credit];

  onStep?.call('Drawing $thing${photos.isEmpty ? '' : ' from ${photos.length == 1 ? 'a photo' : '${photos.length} photos'}'}');
  final prompt = lifePrompt(thing, photos: photos.length, place: place, detail: detail);
  PropDef first;
  try {
    first = make(read(await ask(prompt, looks)));
  } on PropError catch (e) {
    if (!RegExp(r'JSON|[Pp]art|aspect|parts|point|colour|number').hasMatch(e.message)) rethrow;
    first = make(read(await ask('$prompt\n\nYour last answer had a mistake: ${e.message}. Answer again with correct JSON only.', looks)));
    return first.copy(name: name, credits: credits); // two requests used: that is enough
  }

  onStep?.call('Checking the drawing${photos.isEmpty ? '' : ' beside the photo'}');
  try {
    final j = read(await ask(checkPrompt(thing, first, photos.isNotEmpty),
        [if (looks.isNotEmpty) looks.first, (await pictureOf(first), 'image/png')]));
    if (j['parts'] is List) {
      final better = make(j);
      // a "correction" that lost most of the drawing is not one
      if (better.parts.length >= first.parts.length * 0.6) first = better;
    }
  } catch (_) {
    // the first drawing stands
  }
  return first.copy(name: name, credits: credits);
}

/// Whether the words ask for a person. People are made on the Characters page:
/// a drawing can't speak, turn or look at anybody.
bool asksForPerson(String words) => RegExp(
        r'\b(?:man|men|woman|women|boy|girl|guy|lady|gentleman|human|person|people|male|female|grandma|grandpa|grandmother|grandfather|uncle|aunty|auntie|mother|father|brother|sister|farmer|teacher|doctor|policeman|police officer|king|queen|villager)\b',
        caseSensitive: false)
    .hasMatch(words.replaceAll(RegExp(r"\b\w+(?:'s|s')", caseSensitive: false), ' '));

String _short(String n) => n.length <= 40 ? n : n.substring(0, 40);
