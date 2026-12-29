// The cast: every character's look and voices, saved once and used in every
// episode (same face, same voice, every time). The Episode 1 characters are
// built in with their approved looks and voices.
import 'art.dart';
import 'creature.dart';
import 'cx.dart';

/// Kokoro English voices (name -> description shown in the app).
const kokoroVoices = {
  'af_sky': 'Girl, bright and curious',
  'af_nicole': 'Young woman, soft',
  'af_heart': 'Woman, warm',
  'af_bella': 'Woman, lively',
  'af_sarah': 'Woman, calm',
  'af_nova': 'Woman, clear',
  'af_jessica': 'Woman, friendly',
  'af_river': 'Woman, gentle',
  'af_kore': 'Woman, steady',
  'af_aoede': 'Woman, airy',
  'af_alloy': 'Woman, neutral',
  'am_onyx': 'Man, deep narrator',
  'am_puck': 'Boy/young man, playful',
  'am_fenrir': 'Man, strong',
  'am_adam': 'Man, plain',
  'am_michael': 'Man, warm',
  'am_echo': 'Man, soft',
  'am_eric': 'Man, confident',
  'am_liam': 'Young man, friendly',
  'am_santa': 'Old man, jolly',
  'bf_emma': 'British woman, older and kind',
  'bf_isabella': 'British woman, elegant',
  'bf_alice': 'British woman, crisp',
  'bf_lily': 'British woman, light',
  'bm_george': 'British man, deep and slow',
  'bm_fable': 'British man, dry storyteller',
  'bm_lewis': 'British man, rich',
  'bm_daniel': 'British man, calm',
};

/// Gemini Tamil voices used so far (any Gemini voice name works).
const geminiVoices = [
  'Charon', 'Leda', 'Achird', 'Gacrux', 'Fenrir', 'Algenib', 'Algieba', 'Kore', 'Puck', 'Aoede',
  'Zephyr', 'Orus', 'Iapetus', 'Umbriel', 'Despina', 'Erinome', 'Laomedeia', 'Schedar', 'Sulafat',
  'Sadachbia', 'Sadaltager', 'Vindemiatrix', 'Zubenelgenubi', 'Pulcherrima', 'Rasalgethi',
  'Alnilam', 'Achernar', 'Autonoe', 'Callirrhoe', 'Enceladus',
];

String hexOf(C3 c) {
  String h(double v) => (v.clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0');
  return '#${h(c.r)}${h(c.g)}${h(c.b)}';
}

C3 c3Of(String hex) {
  final v = int.parse(hex.replaceFirst('#', ''), radix: 16);
  return C3(((v >> 16) & 255) / 255, ((v >> 8) & 255) / 255, (v & 255) / 255);
}

Map<String, Object> lookToJson(CharLook l) => {
      'body': l.body,
      'skin': hexOf(l.skin),
      'skin_d': hexOf(l.skinD),
      'hair': hexOf(l.hair),
      'top': hexOf(l.top),
      'bottom': hexOf(l.bottom),
      'sleeve': hexOf(l.sleeve),
      'accent': hexOf(l.accent),
      'accent2': hexOf(l.accent2),
      'jewel': hexOf(l.jewel),
      'glass': hexOf(l.glassCol),
      if (l.side != null) 'side': [hexOf(l.side!.$1), hexOf(l.side!.$2)],
      'glasses': l.glasses,
      'bindi': l.bindi,
      'moustache': l.moustache,
      'stick': l.stick,
      'hair_style': l.hairStyle,
      'face': l.faceShape,
      'eyes': l.eyes,
      'brows': l.brows,
      'flower': l.flower,
      'earrings': l.earrings,
      'dimples': l.dimples,
      if (l.noShadow) 'no_shadow': true,
      if (l.stare) 'stare': true,
      if (l.creature != null) 'creature': l.creature!.toJson(),
    };

CharLook lookFromJson(Map j) {
  if (j['creature'] is Map) return CharLook.ofCreature(CreatureLook.fromJson(j['creature'] as Map));
  final base = CharLook.preset((j['body'] as String?) ?? 'malli');
  C3 c(String k, C3 d) => j[k] is String ? c3Of(j[k] as String) : d;
  final side = j['side'];
  return CharLook(
    body: base.body,
    skin: c('skin', base.skin),
    skinD: c('skin_d', base.skinD),
    hair: c('hair', base.hair),
    top: c('top', base.top),
    bottom: c('bottom', base.bottom),
    sleeve: c('sleeve', base.sleeve),
    accent: c('accent', base.accent),
    accent2: c('accent2', base.accent2),
    jewel: c('jewel', base.jewel),
    glassCol: c('glass', base.glassCol),
    side: side is List && side.length == 2 ? (c3Of(side[0] as String), c3Of(side[1] as String)) : null,
    glasses: (j['glasses'] as bool?) ?? base.glasses,
    bindi: (j['bindi'] as bool?) ?? base.bindi,
    moustache: (j['moustache'] as bool?) ?? base.moustache,
    stick: (j['stick'] as bool?) ?? base.stick,
    hairStyle: (j['hair_style'] as String?) ?? '',
    faceShape: (j['face'] as String?) ?? 'round',
    eyes: (j['eyes'] as String?) ?? 'normal',
    brows: (j['brows'] as String?) ?? 'normal',
    flower: j['flower'] == true,
    earrings: j['earrings'] == true,
    dimples: j['dimples'] == true,
    noShadow: j['no_shadow'] == true,
    stare: j['stare'] == true,
  );
}

/// A new look on a body, with the user's colours. Side-view clothes follow.
CharLook recolour(CharLook b,
    {C3? skin,
    C3? hair,
    C3? top,
    C3? bottom,
    C3? accent,
    bool? glasses,
    bool? bindi,
    bool? moustache,
    bool? stick,
    String? hairStyle,
    String? faceShape,
    String? eyes,
    String? brows,
    bool? flower,
    bool? earrings,
    bool? dimples}) {
  if (b.creature != null) return b;
  final nt = top ?? b.top, nb = bottom ?? b.bottom;
  final changedClothes = top != null || bottom != null;
  final sk = skin ?? b.skin;
  return CharLook(
    body: b.body,
    skin: sk,
    skinD: skin != null ? sk * 0.79 : b.skinD,
    hair: hair ?? b.hair,
    top: nt,
    bottom: nb,
    sleeve: changedClothes ? (b.body == 'malli' ? nb : nt) : b.sleeve,
    accent: accent ?? b.accent,
    accent2: b.accent2,
    jewel: b.jewel,
    glassCol: b.glassCol,
    side: changedClothes ? (b.body == 'malli' ? nt : nt, nb) : b.side,
    glasses: glasses ?? b.glasses,
    bindi: bindi ?? b.bindi,
    moustache: moustache ?? b.moustache,
    stick: stick ?? b.stick,
    hairStyle: hairStyle ?? b.hairStyle,
    faceShape: faceShape ?? b.faceShape,
    eyes: eyes ?? b.eyes,
    brows: brows ?? b.brows,
    flower: flower ?? b.flower,
    earrings: earrings ?? b.earrings,
    dimples: dimples ?? b.dimples,
  );
}

class GoldenCharacter {
  String name; // as written in the script ("Malli")
  String kind; // 'person' | 'crow' | 'voice' (narrator, the Tree: no body)
  CharLook look;
  String expr; // usual face when talking
  String enVoice;
  double enSpeed;
  String taVoice;
  String taStyle; // how Gemini should speak the Tamil lines
  String sayAs; // English spelling that Kokoro pronounces right ("Mully")
  String voiceFx; // '' | 'tree' | 'room'
  bool builtIn;

  GoldenCharacter({
    required this.name,
    this.kind = 'person',
    this.look = CharLook.malli,
    this.expr = 'smile',
    this.enVoice = 'af_sky',
    this.enSpeed = 1.0,
    this.taVoice = 'Leda',
    this.taStyle = '',
    this.sayAs = '',
    this.voiceFx = '',
    this.builtIn = false,
  });

  String get enLang => enVoice.startsWith('b') ? 'en-gb' : 'en-us';

  Map<String, Object> toJson() => {
        'name': name,
        'kind': kind,
        'look': lookToJson(look),
        'expr': expr,
        'en_voice': enVoice,
        'en_speed': enSpeed,
        'ta_voice': taVoice,
        'ta_style': taStyle,
        'say_as': sayAs,
        'voice_fx': voiceFx,
        'built_in': builtIn,
      };

  static GoldenCharacter fromJson(Map j) => GoldenCharacter(
        name: (j['name'] as String?)?.trim() ?? 'Someone',
        kind: (j['kind'] as String?) ?? 'person',
        look: j['look'] is Map ? lookFromJson(j['look'] as Map) : CharLook.malli,
        expr: (j['expr'] as String?) ?? 'smile',
        enVoice: (j['en_voice'] as String?) ?? 'af_sky',
        enSpeed: ((j['en_speed'] as num?) ?? 1.0).toDouble(),
        taVoice: (j['ta_voice'] as String?) ?? 'Leda',
        taStyle: (j['ta_style'] as String?) ?? '',
        sayAs: (j['say_as'] as String?) ?? '',
        voiceFx: (j['voice_fx'] as String?) ?? '',
        builtIn: j['built_in'] == true,
      );
}

/// The approved Golden Seed cast (Episode 1 looks and voices). The Tamil voice and
/// style are exactly the ones Episode 1 was made with; they never change.
List<GoldenCharacter> builtInCast() => [
      GoldenCharacter(
          name: 'Malli', look: CharLook.malli, expr: 'surprised', enVoice: 'af_sky', enSpeed: 1.0,
          taVoice: 'Leda', taStyle: 'a curious, brave 9-year-old Tamil village girl, natural and expressive', sayAs: 'Mully', builtIn: true),
      GoldenCharacter(
          name: 'Bala', look: CharLook.bala, expr: 'surprised', enVoice: 'am_puck', enSpeed: 1.08,
          taVoice: 'Achird', taStyle: 'a friendly young Tamil boy with a high childlike voice, excited and a bit scared', builtIn: true),
      GoldenCharacter(
          name: 'Grandma', look: CharLook.grandma, expr: 'worried', enVoice: 'bf_emma', enSpeed: 0.86,
          taVoice: 'Gacrux', taStyle: 'an old Tamil grandmother, slow, warm but worried, hiding a secret', builtIn: true),
      GoldenCharacter(
          name: 'Murugan', look: CharLook.murugan, expr: 'angry', enVoice: 'am_fenrir', enSpeed: 1.0,
          taVoice: 'Fenrir', taStyle: 'a loud, bossy but forgetful Tamil village headman, comic', sayAs: 'Moorugan', builtIn: true),
      GoldenCharacter(
          name: 'Kaakai', kind: 'crow', expr: 'smile', enVoice: 'bm_fable', enSpeed: 0.98,
          taVoice: 'Algenib', taStyle: 'a dry, sarcastic, gravelly talking crow, deadpan', builtIn: true),
      GoldenCharacter(
          name: 'Tree', kind: 'voice', enVoice: 'bm_george', enSpeed: 0.72, taVoice: 'Algieba',
          taStyle: 'an ancient magical tree speaking slowly in a deep, calm, eerie voice, every word clear, not whispering', voiceFx: 'tree', builtIn: true),
      GoldenCharacter(
          name: 'Narrator', kind: 'voice', enVoice: 'am_onyx', enSpeed: 0.92, taVoice: 'Charon',
          taStyle: 'a deep, calm, mysterious Tamil storyteller narrating a thriller, natural spoken Tamil', voiceFx: 'room', builtIn: true),
    ];

class CastBook {
  final List<GoldenCharacter> all;
  CastBook(this.all);
  factory CastBook.builtIn() => CastBook(builtInCast());

  GoldenCharacter? byName(String? name) {
    if (name == null) return null;
    final n = name.trim().toLowerCase();
    for (final c in all) {
      if (c.name.toLowerCase() == n) return c;
    }
    return null;
  }

  /// English text as Kokoro should read it (names respelled for pronunciation).
  String sayEnglish(String line) {
    var out = line;
    for (final c in all) {
      if (c.sayAs.trim().isEmpty) continue;
      out = out.replaceAll(RegExp('\\b${RegExp.escape(c.name)}\\b'), c.sayAs.trim());
    }
    return out;
  }

  Map<String, String> get voiceFx => {for (final c in all) if (c.voiceFx.isNotEmpty) c.name: c.voiceFx};
}
