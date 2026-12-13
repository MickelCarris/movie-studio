// The screenplay: what the AI script writer produces (or the quick, no-AI
// writer when there's no AI), and how it becomes the app's scenes and the
// video prompts Kaggle gets.
//
// One screenplay format for every writer:
// {
//   "title": "...",
//   "characters": [{"name", "name_en", "kind": human|animal|bird|other,
//                   "species", "gender", "age", "appearance", "personality"}],
//   "shots": [{"speaker" (a character name, or null for narration),
//              "text" (what is heard, in the story's language),
//              "emotion", "location", "time_of_day", "camera",
//              "action" (what we SEE, English), "characters_in_shot",
//              "mood", "music"}]
// }
//
// The video prompt for every shot is built HERE from those fields, the same
// way every time: each character's fixed appearance and name badge go into
// every shot they are in, so they look the same from shot to shot.

import 'dart:convert';

import '../local_planner.dart' show parseDialogueScript, splitStory, detectMood;
import 'translate.dart' show languageNames;

const moods = ['calm', 'happy', 'sad', 'action', 'suspense', 'surprise'];

// ── What kind of character a word means ─────────────────────────────────────

class Kind {
  final String kind; // human | animal | bird
  final String species; // English, for the video prompt
  final String size; // small | medium | big
  final String? gender;
  const Kind(this.kind, this.species, this.size, [this.gender]);
}

const Map<String, Kind> _kindWords = {
  // animals
  'tiger': Kind('animal', 'tiger', 'big'), 'புலி': Kind('animal', 'tiger', 'big'),
  'lion': Kind('animal', 'lion', 'big'), 'சிங்கம்': Kind('animal', 'lion', 'big'),
  'elephant': Kind('animal', 'elephant', 'big'), 'யானை': Kind('animal', 'elephant', 'big'),
  'cow': Kind('animal', 'cow', 'big', 'female'), 'பசு': Kind('animal', 'cow', 'big', 'female'),
  'மாடு': Kind('animal', 'cow', 'big'),
  'bull': Kind('animal', 'bull', 'big', 'male'), 'காளை': Kind('animal', 'bull', 'big', 'male'),
  'buffalo': Kind('animal', 'buffalo', 'big'), 'எருமை': Kind('animal', 'buffalo', 'big'),
  'horse': Kind('animal', 'horse', 'big'), 'குதிரை': Kind('animal', 'horse', 'big'),
  'bear': Kind('animal', 'bear', 'big'), 'கரடி': Kind('animal', 'bear', 'big'),
  'camel': Kind('animal', 'camel', 'big'), 'ஒட்டகம்': Kind('animal', 'camel', 'big'),
  'crocodile': Kind('animal', 'crocodile', 'big'), 'முதலை': Kind('animal', 'crocodile', 'big'),
  'goat': Kind('animal', 'goat', 'medium'), 'ஆடு': Kind('animal', 'goat', 'medium'),
  'dog': Kind('animal', 'dog', 'medium'), 'நாய்': Kind('animal', 'dog', 'medium'),
  'fox': Kind('animal', 'fox', 'medium'), 'நரி': Kind('animal', 'fox', 'medium'),
  'wolf': Kind('animal', 'wolf', 'medium'), 'ஓநாய்': Kind('animal', 'wolf', 'medium'),
  'deer': Kind('animal', 'deer', 'medium'), 'மான்': Kind('animal', 'deer', 'medium'),
  'monkey': Kind('animal', 'monkey', 'medium'), 'குரங்கு': Kind('animal', 'monkey', 'medium'),
  'donkey': Kind('animal', 'donkey', 'medium'), 'கழுதை': Kind('animal', 'donkey', 'medium'),
  'pig': Kind('animal', 'pig', 'medium'), 'பன்றி': Kind('animal', 'pig', 'medium'),
  'snake': Kind('animal', 'snake', 'medium'), 'பாம்பு': Kind('animal', 'snake', 'medium'),
  'cat': Kind('animal', 'cat', 'small'), 'பூனை': Kind('animal', 'cat', 'small'),
  'squirrel': Kind('animal', 'squirrel', 'small'), 'அணில்': Kind('animal', 'squirrel', 'small'),
  'rabbit': Kind('animal', 'rabbit', 'small'), 'முயல்': Kind('animal', 'rabbit', 'small'),
  'mouse': Kind('animal', 'mouse', 'small'), 'rat': Kind('animal', 'rat', 'small'),
  'எலி': Kind('animal', 'mouse', 'small'),
  'tortoise': Kind('animal', 'tortoise', 'small'), 'turtle': Kind('animal', 'turtle', 'small'),
  'ஆமை': Kind('animal', 'tortoise', 'small'),
  'frog': Kind('animal', 'frog', 'small'), 'தவளை': Kind('animal', 'frog', 'small'),
  'fish': Kind('animal', 'fish', 'small'), 'மீன்': Kind('animal', 'fish', 'small'),
  'ant': Kind('animal', 'ant', 'small'), 'எறும்பு': Kind('animal', 'ant', 'small'),
  // birds
  'crow': Kind('bird', 'crow', 'small'), 'காகம்': Kind('bird', 'crow', 'small'),
  'காக்கை': Kind('bird', 'crow', 'small'),
  'parrot': Kind('bird', 'parrot', 'small'), 'கிளி': Kind('bird', 'parrot', 'small'),
  'peacock': Kind('bird', 'peacock', 'medium', 'male'), 'மயில்': Kind('bird', 'peacock', 'medium'),
  'sparrow': Kind('bird', 'sparrow', 'small'), 'குருவி': Kind('bird', 'sparrow', 'small'),
  'eagle': Kind('bird', 'eagle', 'medium'), 'கழுகு': Kind('bird', 'eagle', 'medium'),
  'owl': Kind('bird', 'owl', 'small'), 'ஆந்தை': Kind('bird', 'owl', 'small'),
  'hen': Kind('bird', 'hen', 'small', 'female'), 'கோழி': Kind('bird', 'hen', 'small', 'female'),
  'rooster': Kind('bird', 'rooster', 'small', 'male'), 'சேவல்': Kind('bird', 'rooster', 'small', 'male'),
  'duck': Kind('bird', 'duck', 'small'), 'வாத்து': Kind('bird', 'duck', 'small'),
  'pigeon': Kind('bird', 'pigeon', 'small'), 'புறா': Kind('bird', 'pigeon', 'small'),
  'swan': Kind('bird', 'swan', 'medium'), 'அன்னம்': Kind('bird', 'swan', 'medium'),
  'cuckoo': Kind('bird', 'cuckoo', 'small'), 'குயில்': Kind('bird', 'cuckoo', 'small'),
  'kingfisher': Kind('bird', 'kingfisher', 'small'), 'மீன்கொத்தி': Kind('bird', 'kingfisher', 'small'),
  // people
  'father': Kind('human', 'man', 'medium', 'male'), 'dad': Kind('human', 'man', 'medium', 'male'),
  'அப்பா': Kind('human', 'man', 'medium', 'male'), 'தந்தை': Kind('human', 'man', 'medium', 'male'),
  'mother': Kind('human', 'woman', 'medium', 'female'), 'mom': Kind('human', 'woman', 'medium', 'female'),
  'அம்மா': Kind('human', 'woman', 'medium', 'female'), 'தாய்': Kind('human', 'woman', 'medium', 'female'),
  'son': Kind('human', 'boy', 'small', 'male'), 'மகன்': Kind('human', 'boy', 'small', 'male'),
  'daughter': Kind('human', 'girl', 'small', 'female'), 'மகள்': Kind('human', 'girl', 'small', 'female'),
  'boy': Kind('human', 'boy', 'small', 'male'), 'பையன்': Kind('human', 'boy', 'small', 'male'),
  'சிறுவன்': Kind('human', 'boy', 'small', 'male'),
  'girl': Kind('human', 'girl', 'small', 'female'), 'சிறுமி': Kind('human', 'girl', 'small', 'female'),
  'grandfather': Kind('human', 'old man', 'medium', 'male'), 'grandpa': Kind('human', 'old man', 'medium', 'male'),
  'தாத்தா': Kind('human', 'old man', 'medium', 'male'),
  'grandmother': Kind('human', 'old woman', 'medium', 'female'), 'grandma': Kind('human', 'old woman', 'medium', 'female'),
  'பாட்டி': Kind('human', 'old woman', 'medium', 'female'),
  'brother': Kind('human', 'young man', 'medium', 'male'), 'அண்ணன்': Kind('human', 'young man', 'medium', 'male'),
  'தம்பி': Kind('human', 'boy', 'small', 'male'),
  'sister': Kind('human', 'young woman', 'medium', 'female'), 'அக்கா': Kind('human', 'young woman', 'medium', 'female'),
  'தங்கை': Kind('human', 'girl', 'small', 'female'),
  'king': Kind('human', 'king', 'medium', 'male'), 'ராஜா': Kind('human', 'king', 'medium', 'male'),
  'அரசன்': Kind('human', 'king', 'medium', 'male'),
  'queen': Kind('human', 'queen', 'medium', 'female'), 'ராணி': Kind('human', 'queen', 'medium', 'female'),
  'teacher': Kind('human', 'teacher', 'medium'), 'ஆசிரியர்': Kind('human', 'teacher', 'medium'),
  'farmer': Kind('human', 'farmer', 'medium', 'male'), 'விவசாயி': Kind('human', 'farmer', 'medium', 'male'),
  'man': Kind('human', 'man', 'medium', 'male'), 'woman': Kind('human', 'woman', 'medium', 'female'),
  'husband': Kind('human', 'man', 'medium', 'male'), 'wife': Kind('human', 'woman', 'medium', 'female'),
  'uncle': Kind('human', 'man', 'medium', 'male'), 'aunt': Kind('human', 'woman', 'medium', 'female'),
  'prince': Kind('human', 'prince', 'medium', 'male'), 'princess': Kind('human', 'princess', 'medium', 'female'),
};

/// Finds the kind of character from its name and role, in English or Tamil
/// ("Raja (Tiger)", "அணில்", "Steve (Father)").
Kind? detectKind(String name, String? role) {
  // Role first: "Raja (Tiger)" is a tiger whatever the name says.
  for (final source in [role ?? '', name]) {
    final low = source.toLowerCase();
    for (final word in low.split(RegExp(r'[\s,./()-]+'))) {
      final k = _kindWords[word];
      if (k != null) return k;
    }
    // Tamil words carry endings ("புலியின்"): match as a prefix too.
    for (final e in _kindWords.entries) {
      if (e.key.runes.first > 0x0B00 && low.contains(e.key)) return e.value;
    }
  }
  return null;
}

// ── Tamil → Latin letters, for the name badge in the (English) video prompt ─

const _tVowels = {
  'அ': 'a', 'ஆ': 'aa', 'இ': 'i', 'ஈ': 'ee', 'உ': 'u', 'ஊ': 'oo',
  'எ': 'e', 'ஏ': 'ae', 'ஐ': 'ai', 'ஒ': 'o', 'ஓ': 'o', 'ஔ': 'au',
};
const _tCons = {
  'க': 'k', 'ங': 'ng', 'ச': 's', 'ஞ': 'nj', 'ட': 'd', 'ண': 'n', 'த': 'th',
  'ந': 'n', 'ப': 'p', 'ம': 'm', 'ய': 'y', 'ர': 'r', 'ல': 'l', 'வ': 'v',
  'ழ': 'zh', 'ள': 'l', 'ற': 'r', 'ன': 'n', 'ஜ': 'j', 'ஷ': 'sh', 'ஸ': 's', 'ஹ': 'h',
};
const _tSigns = {
  'ா': 'aa', 'ி': 'i', 'ீ': 'ee', 'ு': 'u', 'ூ': 'oo', 'ெ': 'e', 'ே': 'ae',
  'ை': 'ai', 'ொ': 'o', 'ோ': 'o', 'ௌ': 'au', '்': '',
};

bool isLatin(String s) => !RegExp(r'[^\x00-\x7F]').hasMatch(s);

String toLatinName(String name) {
  if (isLatin(name)) return name;
  final chars = name.split('');
  final out = StringBuffer();
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    if (_tCons.containsKey(c)) {
      out.write(_tCons[c]);
      final next = i + 1 < chars.length ? chars[i + 1] : '';
      if (_tSigns.containsKey(next)) {
        out.write(_tSigns[next]);
        i++;
      } else {
        out.write('a');
      }
    } else if (_tVowels.containsKey(c)) {
      out.write(_tVowels[c]);
    } else if (isLatin(c)) {
      out.write(c);
    }
  }
  final s = out.toString().trim();
  if (s.isEmpty) return 'the character';
  return s[0].toUpperCase() + s.substring(1);
}

String _onlyLatin(String s) => s.replaceAll(RegExp(r'[^\x00-\x7F]+'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

// ── Defaults the quick writer (and a sloppy AI answer) falls back on ────────

String defaultAppearance(Kind? k, String? gender) {
  if (k == null || k.kind == 'human') {
    final who = k?.species ?? (gender == 'female' ? 'woman' : gender == 'male' ? 'man' : 'person');
    return 'a South Indian $who with warm brown skin, black hair, '
        'friendly expressive face, simple everyday clothes in one fixed colour scheme';
  }
  if (k.kind == 'bird') {
    return 'a cartoon ${k.species} with clear natural feather colours, bright expressive eyes, '
        'standing upright like a storybook character';
  }
  return 'a cartoon ${k.species} with natural fur/skin colours and markings, '
      'big expressive eyes, friendly storybook-animal design';
}

String badgeFor(String kind, String nameEn) {
  switch (kind) {
    case 'animal':
      return 'wearing a collar with a clear name tag reading "$nameEn"';
    case 'bird':
      return 'wearing a tiny name tag around the neck reading "$nameEn"';
    default:
      return 'wearing a name badge pinned to the chest reading "$nameEn" in clear bold letters';
  }
}

// Location / time from the words of the story (quick writer only).
const _places = {
  'forest': 'a green forest', 'jungle': 'a dense jungle', 'காடு': 'a green forest',
  'காட்டில்': 'a green forest', 'house': 'inside a simple house', 'home': 'inside a simple house',
  'வீடு': 'inside a simple house', 'வீட்டில்': 'inside a simple house',
  'village': 'a South Indian village street', 'கிராமம்': 'a South Indian village street',
  'river': 'a riverbank', 'ஆறு': 'a riverbank', 'ஆற்றில்': 'a riverbank',
  'school': 'a school classroom', 'பள்ளி': 'a school classroom',
  'market': 'a busy market', 'சந்தை': 'a busy market',
  'sea': 'a sandy beach by the sea', 'beach': 'a sandy beach by the sea', 'கடல்': 'a sandy beach by the sea',
  'temple': 'outside a temple', 'கோயில்': 'outside a temple',
  'farm': 'a farm field', 'field': 'a farm field', 'வயல்': 'a paddy field',
  'city': 'a city street', 'நகரம்': 'a city street', 'tree': 'under a big tree', 'மரம்': 'under a big tree',
  'pond': 'beside a pond', 'குளம்': 'beside a pond', 'palace': 'a royal palace hall', 'அரண்மனை': 'a royal palace hall',
};

String _guessPlace(String text, String fallback) {
  final low = text.toLowerCase();
  for (final e in _places.entries) {
    if (low.contains(e.key)) return e.value;
  }
  return fallback;
}

String _guessTime(String text, String fallback) {
  final low = text.toLowerCase();
  if (RegExp(r'night|இரவு|நிலா|moon').hasMatch(low)) return 'night';
  if (RegExp(r'morning|காலை|sunrise').hasMatch(low)) return 'morning';
  if (RegExp(r'evening|மாலை|sunset').hasMatch(low)) return 'evening';
  return fallback;
}

/// No-AI screenplay: dialogue lines parsed exactly, plain stories split by
/// sentence; characters' kind and look from their names/roles.
Map<String, dynamic> quickScreenplay(String story, String language) {
  final characters = <Map<String, dynamic>>[];
  final shots = <Map<String, dynamic>>[];
  final dialogue = parseDialogueScript(story, language);
  var place = _guessPlace(story, 'a place that fits the story');
  var time = _guessTime(story, 'day');
  const cams = ['wide', 'medium', 'medium close-up', 'close-up'];

  if (dialogue != null) {
    for (final c in dialogue.characters) {
      final k = detectKind(c.name, c.role);
      final gender = k?.gender;
      characters.add({
        'name': c.name,
        'name_en': toLatinName(c.name),
        'role': c.role,
        'kind': k?.kind ?? 'human',
        'species': k?.species ?? 'person',
        'size': k?.size ?? 'medium',
        'gender': gender ?? 'unknown',
        'age': (k?.species ?? '').contains('old') ? 'old' : k?.size == 'small' && k?.kind == 'human' ? 'child' : 'adult',
        'appearance': defaultAppearance(k, gender),
      });
    }
    var i = 0;
    for (final s in dialogue.scenes) {
      place = _guessPlace(s.narration, place);
      time = _guessTime(s.narration, time);
      shots.add({
        'speaker': s.character,
        'text': s.narration,
        'emotion': s.expression,
        'location': place,
        'time_of_day': time,
        'camera': s.character != null ? (i.isEven ? 'medium close-up' : 'close-up') : 'wide',
        // The line itself: Kaggle's notebook translates it to English in place.
        'action': s.narration,
        'characters_in_shot': s.character != null ? [s.character] : <String>[],
        'mood': s.mood,
      });
      i++;
    }
  } else {
    var i = 0;
    for (final s in splitStory(story)) {
      place = _guessPlace(s.narration, place);
      time = _guessTime(s.narration, time);
      shots.add({
        'speaker': null,
        'text': s.narration,
        'emotion': 'neutral',
        'location': place,
        'time_of_day': time,
        'camera': cams[i % cams.length],
        'action': s.narration,
        'characters_in_shot': <String>[],
        'mood': s.mood,
      });
      i++;
    }
  }
  return {'title': '', 'characters': characters, 'shots': shots};
}

// ── The instructions every AI writer gets (Kaggle and Gemini alike) ─────────

String writerSystemPrompt() => '''
You are an expert screenwriter for short animated films for YouTube.
You turn a story into a shot-by-shot screenplay and answer with JSON only.''';

String writerUserPrompt(String story, String language) {
  final lang = languageNames[language] ?? 'English';
  return '''
Write a screenplay for this story. Answer with ONE JSON object and nothing else.

Rules:
1. Keep the story's events, characters and names. Do not add new main characters.
2. "text" is what the audience HEARS (dialogue or narration). Write it in $lang. Keep each "text" short: one or two sentences, at most 25 words.
3. For every character decide "kind": "human", "animal", "bird" or "other" (a talking tiger is still an "animal").
4. Give every character ONE fixed "appearance" in English that is used in every shot: humans - age, skin tone, hair, face, clothes and colours; animals - species, size, fur or skin colours, markings, eyes; birds - species, feather colours, beak. Make different characters look clearly different.
5. "name_en" is the character's name in English letters (used on a name badge).
6. Make 4 to 20 shots in story order. Each shot has exactly one speaker (a character's "name") or null for narration.
7. "location", "time_of_day", "camera" and "action" are in English and describe what we SEE: the place, the light, the camera shot (wide, medium, close-up, over-the-shoulder, low angle...), and what the characters do. Never put dialogue or on-screen text in "action".
8. "mood" is one of: calm, happy, sad, action, suspense, surprise. "emotion" is the speaker's facial expression (one English word).
9. "music" is a short English description of fitting background music (instruments, tempo, feeling).

JSON format:
{
  "title": "short film title in $lang",
  "characters": [
    {"name": "name as in the story", "name_en": "Name", "kind": "human|animal|bird|other",
     "species": "e.g. man, girl, tiger, crow", "gender": "male|female|unknown",
     "age": "child|young|adult|old", "appearance": "English visual description",
     "personality": "a few English words"}
  ],
  "shots": [
    {"speaker": "character name or null", "text": "in $lang", "emotion": "happy",
     "location": "English", "time_of_day": "morning|day|evening|night", "camera": "medium close-up",
     "action": "English, what we see", "characters_in_shot": ["names"], "mood": "calm",
     "music": "English"}
  ]
}

Story:
$story''';
}

/// Pulls the JSON object out of a model's answer (```json fences, chatter).
Map<String, dynamic>? parseScreenplayJson(String reply) {
  var s = reply.trim();
  final a = s.indexOf('{'), b = s.lastIndexOf('}');
  if (a < 0 || b <= a) return null;
  s = s.substring(a, b + 1);
  try {
    final d = jsonDecode(s);
    if (d is Map && d['shots'] is List && (d['shots'] as List).isNotEmpty) {
      return Map<String, dynamic>.from(d);
    }
  } catch (_) {}
  return null;
}

// ── Screenplay → the app's characters + scenes (with video prompts) ─────────

const _style = 'Animated short film, 2D cinematic look, expressive characters, '
    'coherent detailed background, studio Ghibli-inspired lighting, smooth animation';

String _str(dynamic v, [String fallback = '']) {
  final s = (v ?? '').toString().trim();
  return s.isEmpty || s == 'null' ? fallback : s;
}

double _pitchFor(String kind, String size, String gender, String age) {
  var p = gender == 'male' ? 0.85 : gender == 'female' ? 1.1 : 1.0;
  if (kind != 'human') p *= size == 'small' ? 1.25 : size == 'big' ? 0.82 : 1.0;
  if (kind == 'bird') p *= 1.1;
  if (age == 'child') p *= 1.18;
  if (age == 'old') p *= 0.92;
  return p.clamp(0.55, 1.9).toDouble();
}

double _rateFor(String kind, String size, String age) {
  var r = 0.5;
  if (kind != 'human') r *= size == 'small' ? 1.1 : size == 'big' ? 0.9 : 1.0;
  if (age == 'old') r *= 0.92;
  return r.clamp(0.3, 0.8).toDouble();
}

({List<Map<String, dynamic>> scenes, List<Map<String, dynamic>> characters})
    screenplayToProject(Map<String, dynamic> sp, String language) {
  // Characters, cleaned up.
  final chars = <Map<String, dynamic>>[];
  final byName = <String, Map<String, dynamic>>{};
  for (final raw in ((sp['characters'] as List?) ?? const [])) {
    if (raw is! Map) continue;
    final name = _str(raw['name']);
    if (name.isEmpty || byName.containsKey(name.toLowerCase())) continue;
    final role = _str(raw['role']).isEmpty ? null : _str(raw['role']);
    final detected = detectKind(name, '${role ?? ''} ${_str(raw['species'])}');
    var kind = _str(raw['kind']).toLowerCase();
    if (!['human', 'animal', 'bird', 'other'].contains(kind)) kind = detected?.kind ?? 'human';
    final species = _str(raw['species'], detected?.species ?? (kind == 'human' ? 'person' : kind));
    final size = detected?.size ?? (kind == 'bird' ? 'small' : 'medium');
    var gender = _str(raw['gender']).toLowerCase();
    if (!['male', 'female'].contains(gender)) gender = detected?.gender ?? 'unknown';
    // Unknown people alternate female/male so two speakers never sound alike
    // (same rule the old planner used).
    if (gender == 'unknown' && kind == 'human') gender = chars.length.isEven ? 'female' : 'male';
    var age = _str(raw['age']).toLowerCase();
    if (!['child', 'young', 'adult', 'old'].contains(age)) age = 'adult';
    var nameEn = _onlyLatin(_str(raw['name_en']));
    if (nameEn.isEmpty) nameEn = toLatinName(name);
    final appearance = _onlyLatin(_str(raw['appearance']));
    final c = <String, dynamic>{
      'name': name,
      'name_en': nameEn,
      'role': role,
      'kind': kind,
      'species': species,
      'size': size,
      'gender': gender,
      'age': age,
      'appearance': appearance.isEmpty ? defaultAppearance(detected, gender) : appearance,
      'personality': _str(raw['personality']),
      'pitch_factor': _pitchFor(kind, size, gender, age),
      'rate_factor': _rateFor(kind, size, age),
    };
    chars.add(c);
    byName[name.toLowerCase()] = c;
    byName[nameEn.toLowerCase()] = c;
  }

  Map<String, dynamic>? findChar(dynamic n) {
    final s = _str(n).toLowerCase();
    if (s.isEmpty || s == 'narrator' || s == 'narration') return null;
    return byName[s];
  }

  String describe(Map<String, dynamic> c) =>
      '${c['name_en']} (${c['species']}): ${c['appearance']}, '
      '${badgeFor(c['kind'] as String, c['name_en'] as String)}';

  final scenes = <Map<String, dynamic>>[];
  var n = 1;
  for (final raw in ((sp['shots'] as List?) ?? const [])) {
    if (raw is! Map) continue;
    final text = _str(raw['text']);
    if (text.isEmpty) continue;
    final speaker = findChar(raw['speaker']);
    var mood = _str(raw['mood']).toLowerCase();
    if (!moods.contains(mood)) mood = detectMood(text);
    final emotion = _onlyLatin(_str(raw['emotion'], 'neutral')).toLowerCase();
    final inShot = <Map<String, dynamic>>[];
    for (final who in ((raw['characters_in_shot'] as List?) ?? const [])) {
      final c = findChar(who);
      if (c != null && !inShot.contains(c)) inShot.add(c);
    }
    if (speaker != null && !inShot.contains(speaker)) inShot.insert(0, speaker);

    final location = _onlyLatin(_str(raw['location'], 'a place that fits the story'));
    final time = _onlyLatin(_str(raw['time_of_day'], 'day'));
    final camera = _onlyLatin(_str(raw['camera'], 'medium'));
    // An action that is the spoken line itself (quick writer) is kept as is:
    // the render notebook translates exactly that part to English.
    final rawAction = _str(raw['action']);
    final action = rawAction == text ? rawAction : _onlyLatin(rawAction);
    final prompt = StringBuffer('$_style. ${camera.isEmpty ? 'Medium' : camera} shot. '
        'Location: ${location.isEmpty ? 'a place that fits the story' : location}, '
        '${time.isEmpty ? 'day' : time}. ');
    if (action.isNotEmpty) prompt.write('$action. ');
    if (inShot.isNotEmpty) {
      prompt.write('Characters in this shot: ${inShot.map(describe).join('; ')}. ');
    }
    if (speaker != null) {
      prompt.write('${speaker['name_en']} is speaking with a '
          '${emotion.isEmpty ? 'neutral' : emotion} expression. ');
    }
    prompt.write('Mood: $mood. Keep every character exactly as described, same design in every shot. '
        'No captions or other text on screen.');

    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final dur = (3.0 + words / 2.2).clamp(3.0, 10.0);
    scenes.add({
      'scene_number': n++,
      'narration': text,
      'visual_prompt': prompt.toString(),
      'mood': mood,
      'duration_seconds': double.parse(dur.toStringAsFixed(1)),
      'character': speaker?['name'],
      'expression': emotion.isEmpty ? 'neutral' : emotion,
      'location': location,
      'time_of_day': time,
      'camera': camera,
      'music': _onlyLatin(_str(raw['music'])),
    });
  }
  return (scenes: scenes, characters: chars);
}
