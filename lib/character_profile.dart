class CharacterProfile {
  const CharacterProfile({
    required this.id,
    required this.name,
    required this.age,
    required this.genderPresentation,
    required this.storyRole,
    required this.personality,
    required this.appearance,
    required this.faceDetails,
    required this.hairstyle,
    required this.clothing,
    required this.voiceDescription,
    required this.background,
    this.referencePhotoPath,
    this.additionalPhotoPaths = const [],
    this.motivations = '',
    this.goals = '',
    this.characterArc = '',
    this.relationships = '',
    this.dialogueStyle = '',
    this.costumeVariations = '',
    this.expressionReferences = '',
    this.continuityNotes = '',
    this.tag = '',
    this.modelAsset = '',
  });

  final String id;
  final String name;
  final String age;
  final String genderPresentation;
  final String storyRole;
  final String personality;
  final String appearance;
  final String faceDetails;
  final String hairstyle;
  final String clothing;
  final String voiceDescription;
  final String background;
  final String? referencePhotoPath;
  // Additional reference photos beyond the primary one.
  final List<String> additionalPhotoPaths;
  final String motivations;
  final String goals;
  final String characterArc;
  final String relationships;
  final String dialogueStyle;
  final String costumeVariations;
  final String expressionReferences;
  final String continuityNotes;
  // 'Sample' for built-in sample characters; empty for user-created ones.
  final String tag;
  // Asset path of the bundled .glb model, e.g. 'assets/models/zara.glb'.
  // Empty for characters without a 3D model.
  final String modelAsset;

  /// All reference photos: primary first, then additional ones.
  List<String> get referencePhotoPaths => [
    ?referencePhotoPath,
    ...additionalPhotoPaths,
  ];

  /// Compact character sheet for shot prompts and render packages.
  /// Covers appearance, outfit, age, personality and voice.
  String get characterSheet {
    final parts = [
      '$name ($age, $genderPresentation)',
      if (storyRole.isNotEmpty) storyRole,
      'Appearance: $appearance',
      if (clothing.isNotEmpty) 'Outfit: $clothing',
      if (hairstyle.isNotEmpty) 'Hair: $hairstyle',
      if (personality.isNotEmpty) 'Personality: $personality',
      if (voiceDescription.isNotEmpty) 'Voice: $voiceDescription',
    ];
    return parts.join('. ');
  }

  String get visualDescription => [
    '$name is a $age-year-old $genderPresentation, portrayed as $storyRole.',
    'Personality: $personality.',
    'Appearance: $appearance.',
    'Face: $faceDetails.',
    'Hair: $hairstyle.',
    'Clothing: $clothing.',
    'Background: $background.',
    'Voice: $voiceDescription.',
    if (motivations.isNotEmpty) 'Motivations: $motivations.',
    if (goals.isNotEmpty) 'Goals: $goals.',
    if (characterArc.isNotEmpty) 'Character arc: $characterArc.',
    if (relationships.isNotEmpty) 'Relationships: $relationships.',
    if (dialogueStyle.isNotEmpty) 'Dialogue style: $dialogueStyle.',
    if (costumeVariations.isNotEmpty) 'Costume variations: $costumeVariations.',
    if (continuityNotes.isNotEmpty) 'Continuity: $continuityNotes.',
  ].join(' ');

  String get imagePrompt =>
      'Cinematic character concept art of $name, $age-year-old '
      '$genderPresentation, $storyRole. $appearance Face: $faceDetails. '
      'Hair: $hairstyle. Clothing: $clothing. Personality: $personality. '
      'Maintain a consistent recognizable design, expressive face, '
      'dramatic film lighting, detailed materials, professional movie '
      'production concept art. Do not add text or watermarks.';

  CharacterProfile copyWith({
    String? name,
    String? age,
    String? genderPresentation,
    String? storyRole,
    String? personality,
    String? appearance,
    String? faceDetails,
    String? hairstyle,
    String? clothing,
    String? voiceDescription,
    String? background,
    String? referencePhotoPath,
    List<String>? additionalPhotoPaths,
    // Convenience: set the full list (primary = first, rest = additional).
    List<String>? referencePhotoPaths,
    String? motivations,
    String? goals,
    String? characterArc,
    String? relationships,
    String? dialogueStyle,
    String? costumeVariations,
    String? expressionReferences,
    String? continuityNotes,
    bool clearReferencePhoto = false,
    String? tag,
    String? modelAsset,
  }) {
    final String? newPrimary;
    final List<String> newAdditional;
    if (clearReferencePhoto) {
      newPrimary = null;
      newAdditional = const [];
    } else if (referencePhotoPaths != null) {
      newPrimary =
          referencePhotoPaths.isNotEmpty ? referencePhotoPaths.first : null;
      newAdditional = referencePhotoPaths.length > 1
          ? referencePhotoPaths.sublist(1)
          : const [];
    } else {
      newPrimary = referencePhotoPath ?? this.referencePhotoPath;
      newAdditional = additionalPhotoPaths ?? this.additionalPhotoPaths;
    }
    return CharacterProfile(
      id: id,
      name: name ?? this.name,
      age: age ?? this.age,
      genderPresentation: genderPresentation ?? this.genderPresentation,
      storyRole: storyRole ?? this.storyRole,
      personality: personality ?? this.personality,
      appearance: appearance ?? this.appearance,
      faceDetails: faceDetails ?? this.faceDetails,
      hairstyle: hairstyle ?? this.hairstyle,
      clothing: clothing ?? this.clothing,
      voiceDescription: voiceDescription ?? this.voiceDescription,
      background: background ?? this.background,
      referencePhotoPath: newPrimary,
      additionalPhotoPaths: newAdditional,
      motivations: motivations ?? this.motivations,
      goals: goals ?? this.goals,
      characterArc: characterArc ?? this.characterArc,
      relationships: relationships ?? this.relationships,
      dialogueStyle: dialogueStyle ?? this.dialogueStyle,
      costumeVariations: costumeVariations ?? this.costumeVariations,
      expressionReferences: expressionReferences ?? this.expressionReferences,
      continuityNotes: continuityNotes ?? this.continuityNotes,
      tag: tag ?? this.tag,
      modelAsset: modelAsset ?? this.modelAsset,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'age': age,
    'genderPresentation': genderPresentation,
    'storyRole': storyRole,
    'personality': personality,
    'appearance': appearance,
    'faceDetails': faceDetails,
    'hairstyle': hairstyle,
    'clothing': clothing,
    'voiceDescription': voiceDescription,
    'background': background,
    'referencePhotoPath': referencePhotoPath,
    if (additionalPhotoPaths.isNotEmpty)
      'additionalPhotoPaths': additionalPhotoPaths,
    'motivations': motivations,
    'goals': goals,
    'characterArc': characterArc,
    'relationships': relationships,
    'dialogueStyle': dialogueStyle,
    'costumeVariations': costumeVariations,
    'expressionReferences': expressionReferences,
    'continuityNotes': continuityNotes,
    if (tag.isNotEmpty) 'tag': tag,
    if (modelAsset.isNotEmpty) 'modelAsset': modelAsset,
  };

  factory CharacterProfile.fromJson(Map<String, Object?> json) =>
      CharacterProfile(
        id: json['id']! as String,
        name: json['name']! as String,
        age: json['age']! as String,
        genderPresentation: json['genderPresentation']! as String,
        storyRole: json['storyRole']! as String,
        personality: json['personality']! as String,
        appearance: json['appearance']! as String,
        faceDetails: json['faceDetails']! as String,
        hairstyle: json['hairstyle']! as String,
        clothing: json['clothing']! as String,
        voiceDescription: json['voiceDescription']! as String,
        background: json['background']! as String,
        referencePhotoPath: json['referencePhotoPath'] as String?,
        additionalPhotoPaths:
            (json['additionalPhotoPaths'] as List?)
                ?.whereType<String>()
                .toList() ??
            const [],
        motivations: json['motivations'] as String? ?? '',
        goals: json['goals'] as String? ?? '',
        characterArc: json['characterArc'] as String? ?? '',
        relationships: json['relationships'] as String? ?? '',
        dialogueStyle: json['dialogueStyle'] as String? ?? '',
        costumeVariations: json['costumeVariations'] as String? ?? '',
        expressionReferences: json['expressionReferences'] as String? ?? '',
        continuityNotes: json['continuityNotes'] as String? ?? '',
        tag: json['tag'] as String? ?? '',
        modelAsset: json['modelAsset'] as String? ?? '',
      );
}
