// Scene planning inside the app (no backend, no Termux): the dialogue-script
// parser, character/voice assignment, mood detection and the plain-story
// sentence split -- ported line for line from backend/app/planner.py, so a
// story is split exactly the way the old backend split it.

class LocalCharacter {
  final String name;
  final String? role;
  final String voiceId;
  final String voiceRate;
  final String voicePitch;
  final String description;

  LocalCharacter({
    required this.name,
    required this.role,
    required this.voiceId,
    required this.voiceRate,
    required this.voicePitch,
    required this.description,
  });
}

class LocalScene {
  final int sceneNumber;
  final String narration;
  final String visualPrompt;
  final String mood;
  final double durationSeconds;
  final String? character;
  final String expression;

  LocalScene({
    required this.sceneNumber,
    required this.narration,
    required this.visualPrompt,
    required this.mood,
    required this.durationSeconds,
    required this.character,
    required this.expression,
  });
}

class LocalPlanResult {
  final List<LocalScene> scenes;
  final List<LocalCharacter> characters;
  LocalPlanResult(this.scenes, this.characters);
}

// "Name(Role): line text" -- role required so plain sentences with a colon
// aren't misread as dialogue.
// Names may be in any script (Tamil "அப்பா(தந்தை): ..." too).
final RegExp _dialogueLineRe = RegExp(
    r"^\s*(\p{L}[\p{L}\p{M}'\- ]{0,30}?)\s*\(([^)]{1,40})\)\s*:\s*(.+?)\s*$",
    unicode: true);
final RegExp _trailingParenRe = RegExp(r"\(([^)]{1,40})\)\s*$");

const Map<String, String> _expressionWords = {
  'angry': 'angry', 'angrily': 'angry', 'anger': 'angry', 'furious': 'angry',
  'furiously': 'angry', 'shouting': 'angry', 'yelling': 'angry', 'snapping': 'angry',
  'sad': 'sad', 'sadly': 'sad', 'crying': 'sad', 'tearfully': 'sad', 'sobbing': 'sad',
  'happy': 'happy', 'happily': 'happy', 'joyfully': 'happy', 'cheerfully': 'happy',
  'laughing': 'happy', 'smiling': 'happy', 'warmly': 'happy',
  'scared': 'afraid', 'afraid': 'afraid', 'fearfully': 'afraid', 'nervously': 'afraid',
  'nervous': 'afraid', 'anxiously': 'afraid', 'worried': 'afraid',
  'surprised': 'surprised', 'shocked': 'surprised', 'astonished': 'surprised',
  'startled': 'surprised',
  'calm': 'calm', 'calmly': 'calm', 'gently': 'calm', 'softly': 'calm',
  'quietly': 'calm', 'whispering': 'calm',
  'confident': 'determined', 'confidently': 'determined', 'determined': 'determined',
  'firmly': 'determined', 'sternly': 'determined', 'seriously': 'determined',
  'excited': 'excited', 'excitedly': 'excited',
  'sarcastically': 'sarcastic', 'sarcastic': 'sarcastic', 'mockingly': 'sarcastic',
  'கோபமாக': 'angry', 'கோபம்': 'angry', 'சோகமாக': 'sad', 'அழுதபடி': 'sad',
  'மகிழ்ச்சியாக': 'happy', 'சிரித்தபடி': 'happy', 'பயத்துடன்': 'afraid', 'பயந்து': 'afraid',
  'அமைதியாக': 'calm', 'மெதுவாக': 'calm', 'ஆச்சரியமாக': 'surprised', 'அதிர்ச்சியுடன்': 'surprised',
  'உற்சாகமாக': 'excited', 'உறுதியாக': 'determined',
};

const Map<String, String> _moodToExpression = {
  'sad': 'sad', 'action': 'determined', 'suspense': 'afraid',
  'happy': 'happy', 'surprise': 'surprised', 'calm': 'calm',
};

const Set<String> _maleHints = {
  'father', 'dad', 'son', 'brother', 'uncle', 'grandpa', 'grandfather',
  'man', 'boy', 'husband', 'king', 'prince', 'mr', 'sir', 'boyfriend',
};
const Set<String> _femaleHints = {
  'mother', 'mom', 'daughter', 'sister', 'aunt', 'grandma',
  'grandmother', 'woman', 'girl', 'wife', 'queen', 'princess',
  'mrs', 'miss', 'madam', 'girlfriend',
};

const List<List<String>> _pitchRateVariants = [
  ['+0%', '+0Hz'], ['-6%', '-20Hz'], ['+6%', '+20Hz'],
  ['-10%', '+15Hz'], ['+10%', '-15Hz'], ['-4%', '+30Hz'],
];

const Map<String, Map<String, String>> voiceMap = {
  'ta': {'female': 'ta-IN-PallaviNeural', 'male': 'ta-IN-ValluvarNeural'},
  'en': {'female': 'en-US-AriaNeural', 'male': 'en-US-GuyNeural'},
  'hi': {'female': 'hi-IN-SwaraNeural', 'male': 'hi-IN-MadhurNeural'},
  'ml': {'female': 'ml-IN-SobhanaNeural', 'male': 'ml-IN-MidhunNeural'},
  'te': {'female': 'te-IN-ShrutiNeural', 'male': 'te-IN-MohanNeural'},
  'kn': {'female': 'kn-IN-SapnaNeural', 'male': 'kn-IN-GaganNeural'},
};

const Map<String, List<String>> enVoicePool = {
  'female': ['en-US-AriaNeural', 'en-US-JennyNeural', 'en-US-SaraNeural',
      'en-US-NancyNeural', 'en-US-MichelleNeural', 'en-US-AmberNeural'],
  'male': ['en-US-GuyNeural', 'en-US-DavisNeural', 'en-US-TonyNeural',
      'en-US-JasonNeural', 'en-US-EricNeural', 'en-US-BrandonNeural'],
};

String _normalizeName(String name) => name.replaceAll(RegExp(r'\s+'), ' ').trim();

String? guessGender(String? role) {
  if (role == null) return null;
  final low = role.toLowerCase();
  if (_maleHints.any(low.contains)) return 'male';
  if (_femaleHints.any(low.contains)) return 'female';
  return null;
}

/// Returns (cleanText, expressionOrNull).
(String, String?) _extractExpression(String text) {
  final m = _trailingParenRe.firstMatch(text);
  if (m != null) {
    final tag = m.group(1)!.trim().toLowerCase();
    if (_expressionWords.containsKey(tag)) {
      return (text.substring(0, m.start).trimRight(), _expressionWords[tag]);
    }
  }
  return (text, null);
}

String characterDescription(String name, String? role) {
  final who = role != null ? '$name, the $role' : name;
  return '$who -- wearing a visible name tag/badge pinned to their chest '
      'reading "$name" in clear bold letters; keep this character\'s '
      'face, hairstyle, build and outfit the same as in this '
      'character\'s other shots';
}

List<LocalCharacter> assignCharacterVoices(
    List<({String name, String? role, String? description})> characters,
    String language) {
  final pool = voiceMap[language] ?? voiceMap['en']!;
  final enPool = language == 'en' ? enVoicePool : null;
  final usedEn = {'female': 0, 'male': 0};
  final usedVariant = {'female': 0, 'male': 0};
  const nextDefault = ['female', 'male'];
  var i = 0;
  final out = <LocalCharacter>[];
  for (final c in characters) {
    final gender = guessGender(c.role) ?? nextDefault[i % 2];
    i++;
    String voiceId, rate, pitch;
    if (enPool != null) {
      final idx = usedEn[gender]! % enPool[gender]!.length;
      voiceId = enPool[gender]![idx];
      usedEn[gender] = usedEn[gender]! + 1;
      rate = '+0%';
      pitch = '+0Hz';
    } else {
      voiceId = pool[gender]!;
      final idx = usedVariant[gender]! % _pitchRateVariants.length;
      rate = _pitchRateVariants[idx][0];
      pitch = _pitchRateVariants[idx][1];
      usedVariant[gender] = usedVariant[gender]! + 1;
    }
    out.add(LocalCharacter(
      name: c.name,
      role: c.role,
      voiceId: voiceId,
      voiceRate: rate,
      voicePitch: pitch,
      description: c.description ?? characterDescription(c.name, c.role),
    ));
  }
  return out;
}

String detectMood(String text) {
  final low = text.toLowerCase();
  const moods = [
    ('sad', ['sad', 'cry', 'loss', 'grief', 'tears', 'alone', 'வலி', 'கண்ணீர்']),
    ('action', ['fight', 'run', 'chase', 'battle', 'danger', 'fast', 'போர்', 'ஓட்டம்']),
    ('suspense', ['mystery', 'dark', 'shadow', 'fear', 'horror', 'unknown', 'இருள்']),
    ('happy', ['happy', 'joy', 'laugh', 'celebrate', 'fun', 'smile', 'மகிழ்', 'சிரி']),
    ('surprise', ['surprise', 'shock', 'reveal', 'sudden', 'twist', 'அதிர்ச்சி']),
  ];
  for (final (mood, words) in moods) {
    if (words.any(low.contains)) return mood;
  }
  return 'calm';
}

/// Returns null if the story has no "Name(Role): line" dialogue lines at
/// all, so the caller can fall through to whatever non-dialogue handling it
/// has (plain sentence split, or the backend's Ollama path).
LocalPlanResult? parseDialogueScript(String story, String language) {
  final rawLines = story.split('\n').map((l) => l).where((l) => l.trim().isNotEmpty).toList();
  if (rawLines.isEmpty) return null;

  final registry = <String, ({String name, String? role})>{};
  final rows = <({String? character, String text, String? expression})>[];
  for (final line in rawLines) {
    final m = _dialogueLineRe.firstMatch(line);
    if (m == null) {
      rows.add((character: null, text: line.trim(), expression: null));
      continue;
    }
    final name = _normalizeName(m.group(1)!);
    final role = m.group(2)!.trim();
    final (cleanText, expression) = _extractExpression(m.group(3)!.trim());
    registry.putIfAbsent(name, () => (name: name, role: role.isEmpty ? null : role));
    rows.add((character: name, text: cleanText, expression: expression));
  }
  if (registry.isEmpty) return null;

  final characters = assignCharacterVoices(
      registry.values.map((r) => (name: r.name, role: r.role, description: null)).toList(),
      language);
  final charByName = {for (final c in characters) c.name: c};

  final scenes = <LocalScene>[];
  var sceneNumber = 1;
  for (final row in rows) {
    final text = row.text;
    final expression = row.expression ??
        (row.character != null ? (_moodToExpression[detectMood(text)] ?? 'neutral') : 'neutral');
    // Python's str.split() (no args) splits on any whitespace run and drops
    // empties; text.split(' ') would count double-spaces wrong, so match
    // that behaviour exactly instead.
    final wordCount = text.trim().isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;
    final dur = (3.0 + wordCount / 2.5).clamp(3.0, 10.0);
    String prompt;
    if (row.character != null) {
      final c = charByName[row.character]!;
      final other = charByName.keys.firstWhere(
          (n) => n != c.name && text.toLowerCase().contains(n.toLowerCase()),
          orElse: () => '');
      prompt = '${c.description}. ${c.name} speaking with a $expression expression'
          '${other.isNotEmpty ? ", ${charByName[other]!.description} also present in the scene" : ""}'
          '. Scene: "$text". Animated short film style, expressive characters, '
          'coherent background, studio Ghibli-inspired lighting, smooth animation, 2D cinematic look.';
    } else {
      final mood = detectMood(text);
      prompt = 'Cinematic animated scene, $mood mood. Scene: $text. '
          'Expressive characters, coherent background, studio Ghibli-inspired lighting, '
          'smooth animation, 2D cinematic look.';
    }
    scenes.add(LocalScene(
      sceneNumber: sceneNumber++,
      narration: text,
      visualPrompt: prompt,
      mood: detectMood(text),
      durationSeconds: double.parse(dur.toStringAsFixed(1)),
      character: row.character,
      expression: expression,
    ));
  }
  return LocalPlanResult(scenes, characters);
}

const Map<String, String> _moodStyle = {
  'sad': 'Melancholic soft-light animated scene',
  'action': 'High-energy dynamic animated shot',
  'suspense': 'Tense atmospheric animated scene with dramatic shadows',
  'happy': 'Warm bright cheerful animated scene',
  'surprise': 'Dramatic reveal animated shot',
  'calm': 'Serene natural-light animated scene',
};

/// Plain (non-dialogue) story: one scene per sentence, at most 20 --
/// backend/app/planner.py `_split_fallback`.
List<LocalScene> splitStory(String story) {
  var sentences = story
      .split(RegExp(r'(?<=[.!?।\n])\s*'))
      .map((s) => s.trim())
      .where((s) => s.length >= 3)
      .toList();
  if (sentences.isEmpty) sentences = [story.trim()];
  final out = <LocalScene>[];
  var i = 1;
  for (final s in sentences.take(20)) {
    final mood = detectMood(s);
    final style = _moodStyle[mood] ?? 'Cinematic animated scene';
    final words = s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final dur = (3.0 + words / 2.5).clamp(3.0, 10.0);
    out.add(LocalScene(
      sceneNumber: i++,
      narration: s,
      visualPrompt: '$style, animated short film style. Scene: $s. '
          'Expressive characters, coherent background, studio Ghibli-inspired lighting, '
          'smooth animation, 2D cinematic look.',
      mood: mood,
      durationSeconds: double.parse(dur.toStringAsFixed(1)),
      character: null,
      expression: 'neutral',
    ));
  }
  return out;
}

/// Same order as the old backend's make_scenes(): a dialogue script is
/// parsed exactly; anything else is split into sentences. (The backend's
/// Ollama step never ran on the phone -- there was no Ollama in Termux -- so
/// the sentence split is what phone projects always got.)
({List<Map<String, dynamic>> scenes, List<Map<String, dynamic>> characters, String engine})
    planScenes(String story, String language) {
  final dialogue = parseDialogueScript(story, language);
  if (dialogue != null) {
    return (
      scenes: dialogue.scenes.map(sceneToJson).toList(),
      characters: dialogue.characters.map(characterToJson).toList(),
      engine: 'dialogue-script',
    );
  }
  return (
    scenes: splitStory(story).map(sceneToJson).toList(),
    characters: <Map<String, dynamic>>[],
    engine: 'sentence-split',
  );
}

Map<String, dynamic> sceneToJson(LocalScene s) => {
      'scene_number': s.sceneNumber,
      'narration': s.narration,
      'visual_prompt': s.visualPrompt,
      'mood': s.mood,
      'duration_seconds': s.durationSeconds,
      'character': s.character,
      'expression': s.expression,
    };

Map<String, dynamic> characterToJson(LocalCharacter c) => {
      'name': c.name,
      'role': c.role,
      'voice_id': c.voiceId,
      'voice_rate': c.voiceRate,
      'voice_pitch': c.voicePitch,
      'description': c.description,
    };
