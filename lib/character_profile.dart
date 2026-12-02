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
    this.motivations = '',
    this.goals = '',
    this.characterArc = '',
    this.relationships = '',
    this.dialogueStyle = '',
    this.costumeVariations = '',
    this.expressionReferences = '',
    this.continuityNotes = '',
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
  final String motivations;
  final String goals;
  final String characterArc;
  final String relationships;
  final String dialogueStyle;
  final String costumeVariations;
  final String expressionReferences;
  final String continuityNotes;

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
    String? motivations,
    String? goals,
    String? characterArc,
    String? relationships,
    String? dialogueStyle,
    String? costumeVariations,
    String? expressionReferences,
    String? continuityNotes,
    bool clearReferencePhoto = false,
  }) => CharacterProfile(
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
    referencePhotoPath: clearReferencePhoto
        ? null
        : referencePhotoPath ?? this.referencePhotoPath,
    motivations: motivations ?? this.motivations,
    goals: goals ?? this.goals,
    characterArc: characterArc ?? this.characterArc,
    relationships: relationships ?? this.relationships,
    dialogueStyle: dialogueStyle ?? this.dialogueStyle,
    costumeVariations: costumeVariations ?? this.costumeVariations,
    expressionReferences: expressionReferences ?? this.expressionReferences,
    continuityNotes: continuityNotes ?? this.continuityNotes,
  );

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
    'motivations': motivations,
    'goals': goals,
    'characterArc': characterArc,
    'relationships': relationships,
    'dialogueStyle': dialogueStyle,
    'costumeVariations': costumeVariations,
    'expressionReferences': expressionReferences,
    'continuityNotes': continuityNotes,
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
        motivations: json['motivations'] as String? ?? '',
        goals: json['goals'] as String? ?? '',
        characterArc: json['characterArc'] as String? ?? '',
        relationships: json['relationships'] as String? ?? '',
        dialogueStyle: json['dialogueStyle'] as String? ?? '',
        costumeVariations: json['costumeVariations'] as String? ?? '',
        expressionReferences: json['expressionReferences'] as String? ?? '',
        continuityNotes: json['continuityNotes'] as String? ?? '',
      );
}
