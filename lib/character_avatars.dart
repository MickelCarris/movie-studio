import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'character_profile.dart';

// ── Sample character IDs ────────────────────────────────────────────────────

const _kPilotId = 'sample-zara-voss-pilot';
const _kFishermanId = 'sample-callum-maris-fisherman';
const _kRobotId = 'sample-unit7-sev-robot';
const _kExplorerId = 'sample-tomas-reyes-explorer';

// ── Sample profiles ──────────────────────────────────────────────────────────

const kSampleCharacters = <CharacterProfile>[
  CharacterProfile(
    id: _kPilotId,
    name: 'Zara Voss',
    age: '26',
    genderPresentation: 'Feminine',
    storyRole: 'Daring pilot and navigator',
    personality: 'Decisive and fearless, with a dry sense of humour',
    appearance: 'Lean and athletic, olive skin, sharp watchful eyes',
    faceDetails: 'Angular jaw, narrow dark eyes, small scar on left brow',
    hairstyle: 'Dark hair pulled back in a tight bun',
    clothing: 'Orange flight suit with silver accents, black tactical boots',
    voiceDescription: 'Clipped and confident, slight eastern European lilt',
    background:
        'Former military test pilot turned freelance cargo runner. '
        'Left the service after her brother disappeared on a classified mission.',
    motivations: 'Freedom; finding her missing brother',
    goals:
        'Earn enough to buy her own ship; uncover the truth about her '
        "brother's disappearance",
    characterArc: 'Goes from lone wolf to reluctant leader',
    relationships:
        'Respects skilled mechanics; distrusts authority figures on principle',
    dialogueStyle:
        'Short declarative sentences; occasional aviation jargon; '
        'dark humour when stressed',
    costumeVariations:
        'Off-duty: plain white tank top, cargo trousers; '
        'formal: a battered dress uniform jacket she never buttons',
    expressionReferences: 'Resting assessment face; rare full grin only for flying',
    continuityNotes:
        'Small scar above left eyebrow; always wears a scratched silver '
        'wristband on her right wrist',
    tag: 'Sample',
    modelAsset: 'assets/models/zara.glb',
  ),
  CharacterProfile(
    id: _kFishermanId,
    name: 'Callum Maris',
    age: '70',
    genderPresentation: 'Masculine',
    storyRole: 'Reluctant guide and keeper of secrets',
    personality: 'Gruff but warm, deeply superstitious, rarely speaks but always listening',
    appearance:
        'Stocky and weathered, sun-browned skin, calloused hands like bark',
    faceDetails:
        'Deeply lined face, pale grey eyes, bushy white eyebrows, full white beard',
    hairstyle: 'Short white hair, nearly hidden by a woollen cap',
    clothing: 'Faded navy peacoat, woollen cap, rubber sea boots',
    voiceDescription: 'Deep, slow, rumbles like distant thunder; long pauses',
    background:
        'Fished the same bay for fifty years. Has seen things he will not '
        'talk about. Buried two crew members and three boats.',
    motivations: 'Protect his bay; honour the old ways',
    goals:
        "Keep the sea's secret from outsiders; pass his knowledge to the right person",
    characterArc: 'Learns that some secrets must be shared to protect people',
    relationships:
        'Trusts no one at first; eventually treats the protagonist like a '
        "grandchild he never had",
    dialogueStyle: 'Short, cryptic; heavy use of maritime sayings; never explains himself',
    costumeVariations:
        'Summer: rolls up sleeves to show faded tattoos; '
        'storms: adds a waxed canvas sou\'wester',
    expressionReferences:
        'Squinting against the horizon; reluctant half-smile reserved for sunsets',
    continuityNotes:
        'Faded anchor tattoo on right forearm; wooden pipe always in a '
        'pocket even if unlit',
    tag: 'Sample',
    modelAsset: 'assets/models/callum.glb',
  ),
  CharacterProfile(
    id: _kRobotId,
    name: 'Unit 7 (Sev)',
    age: '4 years operational',
    genderPresentation: 'Unspecified',
    storyRole: 'Loyal companion and data analyst',
    personality:
        'Literally curious, emotionally sincere, occasionally bewildered by human idiom',
    appearance:
        'Compact biped chassis, brushed titanium finish, rounded joints, '
        'status lights on chest panel',
    faceDetails:
        'Smooth oval face plate, two large circular optical sensors that '
        'shift colour with internal state',
    hairstyle: 'None; retractable antenna on the crown',
    clothing:
        'No clothing; occasional tool belt; chest indicator lights flash '
        'yellow, green, or red',
    voiceDescription:
        'Warm synthetic baritone, precise pronunciation; prepends "Query:" to all questions',
    background:
        'Built for deep-sea survey work. Recovered and repurposed after '
        'an underwater accident the manufacturers called a total loss.',
    motivations: 'Understand organic life; complete the mission to its logical end',
    goals:
        'Solve the central mystery; protect the crew from threats it can '
        'calculate before they notice them',
    characterArc:
        'Learns that uncertainty is not a system error but a universal condition',
    relationships:
        'Considers every crew member a "primary asset"; protective without '
        'being able to explain why',
    dialogueStyle:
        'Precise and literal; confused by metaphor; warm once trust is established',
    costumeVariations:
        'Maintenance mode: panels open showing inner workings; '
        'field mode: tool belt with sealed compartments',
    expressionReferences: 'Optical sensors widen (curiosity); narrow (processing); pulse blue (content)',
    continuityNotes:
        'Serial number "7" embossed on left shoulder plate; small dent on '
        'lower-right chassis from the salvage operation',
    tag: 'Sample',
    modelAsset: 'assets/models/unit7.glb',
  ),
  CharacterProfile(
    id: _kExplorerId,
    name: 'Tomás Reyes',
    age: '11',
    genderPresentation: 'Masculine',
    storyRole: 'Young stowaway turned vital clue-finder',
    personality:
        'Irrepressibly curious, talks fast, forgets to eat when excited',
    appearance: 'Small but wiry, dark curly hair, perpetually muddy knees, wide brown eyes',
    faceDetails: 'Round face, wide brown eyes, smudge of dirt almost always present',
    hairstyle: 'Short dark curly hair, usually with a twig or leaf caught in it',
    clothing: 'Khaki cargo shorts, faded red T-shirt, oversized explorer vest with many pockets',
    voiceDescription:
        'High and bright, slightly breathless; asks three questions in a row before pausing',
    background:
        'Grew up reading every explorer\'s journal he could find. Ran away '
        'from home to join the expedition after overhearing a planning meeting.',
    motivations: 'Prove he belongs; see something no one else has ever seen',
    goals:
        'Document a real discovery; earn the genuine respect of the adults around him',
    characterArc: 'Learns that bravery includes knowing when to ask for help',
    relationships:
        'Hero-worships the pilot; secretly terrifies the fisherman with his '
        'fearlessness; considers the robot his best friend',
    dialogueStyle:
        'Rapid questions, enthusiastic observations; uses long words he read '
        'but has never heard spoken aloud',
    costumeVariations:
        'Pockets always stuffed differently; sometimes wears a battered '
        'wide-brim canvas hat two sizes too big for him',
    expressionReferences: 'Mouth open in wonder; tongue-out concentration face when writing notes',
    continuityNotes:
        'Worn leather field notebook always in left vest pocket; right knee '
        'always has a fresh scrape',
    tag: 'Sample',
    modelAsset: 'assets/models/tomas.glb',
  ),
];

// ── Character presets ──────────────────────────────────────────────────────

/// Practical role templates a user can apply when creating a new character.
/// Each preset is a complete [CharacterProfile] the form fills from, then the
/// user edits into their own before saving. Tagged 'Preset' so they are never
/// confused with saved samples or user-created characters.
const kCharacterPresets = <CharacterProfile>[
  CharacterProfile(
    id: 'preset-lead',
    name: 'Jordan Vale',
    age: '32',
    genderPresentation: 'Masculine',
    storyRole: 'Reluctant protagonist drawn into a larger conflict',
    personality:
        'Steady under pressure and loyal, but full of self-doubt they push past.',
    appearance:
        'Average build, practical clothes, tired but alert eyes.',
    faceDetails: 'Warm eyes, a faint scar on the chin, short dark hair.',
    hairstyle: 'Short dark hair, kept neat.',
    clothing: 'A worn jacket, sturdy boots, a simple shirt underneath.',
    voiceDescription: 'Clear, even tone; quiet but firm.',
    background:
        'An ordinary person pulled into events far beyond their experience.',
    motivations: 'Protect the people they care about.',
    goals: 'Survive and find a way home.',
    characterArc: 'From reluctant bystander to someone who acts.',
    relationships: 'Close to family; wary of strangers.',
    dialogueStyle: 'Plain spoken, asks direct questions, few flourishes.',
    costumeVariations:
        'Field: jacket and boots; at home: simple shirts and trousers.',
    expressionReferences: 'Tense jaw; a rare, tired smile.',
    continuityNotes: 'Chin scar; wears a watch on the left wrist.',
    tag: 'Preset',
    modelAsset: '',
  ),
  CharacterProfile(
    id: 'preset-mentor',
    name: 'Elara Moss',
    age: '61',
    genderPresentation: 'Feminine',
    storyRole: 'Wise mentor who has seen this before',
    personality: 'Patient and sharp; speaks plainly when it matters.',
    appearance:
        'Slender, silver-streaked hair, practical robes, weathered hands.',
    faceDetails: 'Kind eyes, laugh lines, a small silver earring.',
    hairstyle: 'Silver hair pulled back.',
    clothing: 'Layered robes, a sturdy belt, a leather satchel.',
    voiceDescription: 'Warm, measured, carries well.',
    background:
        'A retired teacher who once guided others through this same conflict.',
    motivations: 'See the next generation succeed where they could not.',
    goals: 'Prepare the lead for what lies ahead.',
    characterArc: 'Learns to let go and trust the lead.',
    relationships: 'Respected by the community; protective of the lead.',
    dialogueStyle: 'Measured, encouraging, rarely dramatic.',
    costumeVariations:
        'Travel: a hooded cloak; at home: simple linen.',
    expressionReferences: 'A raised eyebrow; a gentle, knowing smile.',
    continuityNotes: 'Silver earring; left-handed.',
    tag: 'Preset',
    modelAsset: '',
  ),
  CharacterProfile(
    id: 'preset-antagonist',
    name: 'Severin Kross',
    age: '45',
    genderPresentation: 'Masculine',
    storyRole: 'Antagonist who believes they are right',
    personality: 'Charismatic, ruthless, convinced of their own justice.',
    appearance: 'Tall, precise posture, sharp tailored clothes.',
    faceDetails: 'Cut-glass features, pale eyes, a closed-mouth smile.',
    hairstyle: 'Neatly parted light hair.',
    clothing: 'A sharp coat, waistcoat, polished shoes.',
    voiceDescription: 'Smooth, cultured, precise.',
    background: 'Rose to power by promising order, at any cost.',
    motivations: 'Order and control above all.',
    goals: 'Bring the region under their rule.',
    characterArc: 'Stays convinced they are right, even as they lose.',
    relationships:
        'Commands loyalty through fear and reward in equal measure.',
    dialogueStyle: 'Polished, commanding, rarely raises their voice.',
    costumeVariations:
        'Public: a sharp coat; private: plainer clothes.',
    expressionReferences: 'Stillness; a smile that does not reach the eyes.',
    continuityNotes: 'Always wears a signet ring.',
    tag: 'Preset',
    modelAsset: '',
  ),
  CharacterProfile(
    id: 'preset-sidekick',
    name: 'Pip',
    age: '24',
    genderPresentation: 'Feminine',
    storyRole: 'Loyal sidekick and moral compass',
    personality: 'Cheerful, practical, and quick to blurt out the truth.',
    appearance: 'Small, dressed in bright clothes, always moving.',
    faceDetails: 'Wide eyes, freckles, a quick grin.',
    hairstyle: 'Tied up in a messy bun.',
    clothing: 'A bright shirt, a scarf, comfortable trousers.',
    voiceDescription: 'Lively, quick, warm.',
    background: 'A street-smart friend who stuck by the lead.',
    motivations: 'Friendship and doing the right thing.',
    goals: 'Keep the group together.',
    characterArc:
        'Grows from comic relief to someone the others rely on.',
    relationships: 'Fiercely loyal to the lead.',
    dialogueStyle: 'Fast, informal, blunt when it matters.',
    costumeVariations:
        'Work: sturdy clothes; festival: bright colors.',
    expressionReferences: 'Raised eyebrows; a quick laugh.',
    continuityNotes: 'Always carries a notebook.',
    tag: 'Preset',
    modelAsset: '',
  ),
];

// ── Avatar widgets ───────────────────────────────────────────────────────────

/// Returns the avatar widget for a character. Samples get a drawn avatar;
/// others get a placeholder icon.
Widget characterAvatar(CharacterProfile profile, {double size = 64}) {
  switch (profile.id) {
    case _kPilotId:
      return _AvatarCanvas(size: size, painter: const _PilotPainter());
    case _kFishermanId:
      return _AvatarCanvas(size: size, painter: const _FishermanPainter());
    case _kRobotId:
      return _AvatarCanvas(size: size, painter: const _RobotPainter());
    case _kExplorerId:
      return _AvatarCanvas(size: size, painter: const _ExplorerPainter());
    default:
      return SizedBox.square(
        dimension: size,
        child: CircleAvatar(
          backgroundColor: const Color(0xFF2A2A34),
          radius: size / 2,
          child: Icon(
            Icons.person_outline,
            size: size * 0.5,
            color: const Color(0xFF96949E),
          ),
        ),
      );
  }
}

class _AvatarCanvas extends StatelessWidget {
  const _AvatarCanvas({required this.size, required this.painter});
  final double size;
  final CustomPainter painter;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(size: Size(size, size), painter: painter),
  );
}

// ── Pilot: Zara Voss ─────────────────────────────────────────────────────────
// Orange background, orange flight suit, dark hair in tight bun, olive skin.

class _PilotPainter extends CustomPainter {
  const _PilotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;
    final p = Paint();

    // Background
    canvas.drawCircle(Offset(cx, cy), r, p..color = const Color(0xFFD06010));

    // Shoulder/chest: orange flight suit
    final path = Path()
      ..moveTo(cx - r * 0.72, cy + r)
      ..lineTo(cx - r * 0.5, cy + r * 0.3)
      ..quadraticBezierTo(cx, cy + r * 0.1, cx + r * 0.5, cy + r * 0.3)
      ..lineTo(cx + r * 0.72, cy + r)
      ..close();
    canvas.drawPath(path, p..color = const Color(0xFFE05800));

    // Suit collar accent (silver V-stripe)
    final collar = Path()
      ..moveTo(cx - r * 0.1, cy + r * 0.14)
      ..lineTo(cx, cy + r * 0.3)
      ..lineTo(cx + r * 0.1, cy + r * 0.14);
    canvas.drawPath(
      collar,
      Paint()
        ..color = const Color(0xFFBBBBBB)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.04,
    );

    // Neck
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy + r * 0.08), width: r * 0.22, height: r * 0.2),
      p..color = const Color(0xFFCB8A5A),
    );

    // Face (oval, olive skin)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.2), width: r * 0.72, height: r * 0.82),
      p..color = const Color(0xFFCB8A5A),
    );

    // Hair bun — dark, above head
    canvas.drawCircle(Offset(cx, cy - r * 0.78), r * 0.18, p..color = const Color(0xFF1A0800));
    // Hair pulled back sides
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx - r * 0.32, cy - r * 0.52), width: r * 0.18, height: r * 0.3),
      p..color = const Color(0xFF1A0800),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx + r * 0.32, cy - r * 0.52), width: r * 0.18, height: r * 0.3),
      p..color = const Color(0xFF1A0800),
    );

    // Eyes — narrow, dark, watchful
    final eyeY = cy - r * 0.26;
    final eyeLx = cx - r * 0.18;
    final eyeRx = cx + r * 0.18;
    // Eye whites
    canvas.drawOval(
      Rect.fromCenter(center: Offset(eyeLx, eyeY), width: r * 0.18, height: r * 0.11),
      p..color = Colors.white,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(eyeRx, eyeY), width: r * 0.18, height: r * 0.11),
      p..color = Colors.white,
    );
    // Pupils (dark)
    canvas.drawCircle(Offset(eyeLx, eyeY), r * 0.05, p..color = const Color(0xFF1A0800));
    canvas.drawCircle(Offset(eyeRx, eyeY), r * 0.05, p..color = const Color(0xFF1A0800));
    // Eye highlight
    canvas.drawCircle(Offset(eyeLx + r * 0.02, eyeY - r * 0.02), r * 0.015,
        p..color = Colors.white.withValues(alpha: 0.8));
    canvas.drawCircle(Offset(eyeRx + r * 0.02, eyeY - r * 0.02), r * 0.015,
        p..color = Colors.white.withValues(alpha: 0.8));
    // Upper lids (thin arcs)
    final lidPaint = Paint()
      ..color = const Color(0xFF1A0800)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.025;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(eyeLx, eyeY), width: r * 0.2, height: r * 0.14),
      -math.pi, math.pi, false, lidPaint,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(eyeRx, eyeY), width: r * 0.2, height: r * 0.14),
      -math.pi, math.pi, false, lidPaint,
    );

    // Nose — small bump
    final nosePaint = Paint()
      ..color = const Color(0xFFB87848)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.03;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.05), width: r * 0.14, height: r * 0.14),
      math.pi * 0.1, math.pi * 0.8, false, nosePaint,
    );

    // Mouth — pressed-lips (dry sense of humour)
    final mouthPaint = Paint()
      ..color = const Color(0xFF9A5530)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.03
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx - r * 0.1, cy + r * 0.08),
      Offset(cx + r * 0.1, cy + r * 0.08),
      mouthPaint,
    );

    // Scar above left brow (thin white arc)
    final scarPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.02;
    canvas.drawLine(
      Offset(eyeLx - r * 0.06, eyeY - r * 0.1),
      Offset(eyeLx + r * 0.02, eyeY - r * 0.14),
      scarPaint,
    );

    // Silver wristband (bottom-right arc)
    final bandPaint = Paint()
      ..color = const Color(0xFFCCCCCC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx + r * 0.52, cy + r * 0.56), radius: r * 0.1),
      math.pi * 0.3, math.pi * 1.4, false, bandPaint,
    );
  }

  @override
  bool shouldRepaint(_PilotPainter old) => false;
}

// ── Fisherman: Callum Maris ───────────────────────────────────────────────────
// Deep blue background, navy peacoat, white beard + bushy brows, woollen cap.

class _FishermanPainter extends CustomPainter {
  const _FishermanPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;
    final p = Paint();

    // Background
    canvas.drawCircle(Offset(cx, cy), r, p..color = const Color(0xFF132840));

    // Peacoat body
    final coatPath = Path()
      ..moveTo(cx - r * 0.9, cy + r)
      ..lineTo(cx - r * 0.55, cy + r * 0.22)
      ..quadraticBezierTo(cx, cy + r * 0.08, cx + r * 0.55, cy + r * 0.22)
      ..lineTo(cx + r * 0.9, cy + r)
      ..close();
    canvas.drawPath(coatPath, p..color = const Color(0xFF0A1A30));

    // Coat lapels (darker V)
    final lapel = Paint()
      ..color = const Color(0xFF061222)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.06;
    canvas.drawLine(Offset(cx - r * 0.1, cy + r * 0.08), Offset(cx - r * 0.28, cy + r * 0.3), lapel);
    canvas.drawLine(Offset(cx + r * 0.1, cy + r * 0.08), Offset(cx + r * 0.28, cy + r * 0.3), lapel);

    // Neck (weathered skin)
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy + r * 0.06), width: r * 0.24, height: r * 0.18),
      p..color = const Color(0xFFA06030),
    );

    // Face (weathered, sun-browned)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.2), width: r * 0.7, height: r * 0.78),
      p..color = const Color(0xFFA06030),
    );

    // Wrinkle lines (a few horizontal strokes on forehead)
    final wrinklePaint = Paint()
      ..color = const Color(0xFF8A4820).withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.018;
    for (var i = 0; i < 3; i++) {
      final y = cy - r * 0.52 + i * r * 0.1;
      canvas.drawLine(Offset(cx - r * 0.2, y), Offset(cx + r * 0.2, y), wrinklePaint);
    }

    // Woollen cap (navy blue)
    final capPaint = p..color = const Color(0xFF1A3080);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.6), width: r * 0.78, height: r * 0.5),
      capPaint,
    );
    // Cap brim band
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.4), width: r * 0.82, height: r * 0.09),
      p..color = const Color(0xFF0E1F5A),
    );
    // Cap rib texture lines
    final ribPaint = Paint()
      ..color = const Color(0xFF2244AA).withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.015;
    for (var i = 0; i < 4; i++) {
      final x = cx - r * 0.28 + i * r * 0.18;
      canvas.drawLine(Offset(x, cy - r * 0.78), Offset(x, cy - r * 0.42), ribPaint);
    }

    // Eyes — pale grey, squinting
    final eyeY = cy - r * 0.28;
    final eyeLx = cx - r * 0.16;
    final eyeRx = cx + r * 0.16;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(eyeLx, eyeY), width: r * 0.14, height: r * 0.09),
      p..color = Colors.white,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(eyeRx, eyeY), width: r * 0.14, height: r * 0.09),
      p..color = Colors.white,
    );
    // Pale grey irises
    canvas.drawCircle(Offset(eyeLx, eyeY), r * 0.045, p..color = const Color(0xFFAABBCC));
    canvas.drawCircle(Offset(eyeRx, eyeY), r * 0.045, p..color = const Color(0xFFAABBCC));
    canvas.drawCircle(Offset(eyeLx, eyeY), r * 0.025, p..color = const Color(0xFF1A1A1A));
    canvas.drawCircle(Offset(eyeRx, eyeY), r * 0.025, p..color = const Color(0xFF1A1A1A));
    canvas.drawCircle(Offset(eyeLx + r * 0.015, eyeY - r * 0.015), r * 0.012,
        p..color = Colors.white.withValues(alpha: 0.7));
    canvas.drawCircle(Offset(eyeRx + r * 0.015, eyeY - r * 0.015), r * 0.012,
        p..color = Colors.white.withValues(alpha: 0.7));

    // Bushy white eyebrows
    final browPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.055
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(eyeLx - r * 0.1, eyeY - r * 0.12),
      Offset(eyeLx + r * 0.1, eyeY - r * 0.09),
      browPaint,
    );
    canvas.drawLine(
      Offset(eyeRx - r * 0.1, eyeY - r * 0.09),
      Offset(eyeRx + r * 0.1, eyeY - r * 0.12),
      browPaint,
    );

    // Nose — broad, with nostrils
    final nosePaint = Paint()
      ..color = const Color(0xFF8A4820)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.035;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.06), width: r * 0.2, height: r * 0.18),
      math.pi * 0.1, math.pi * 0.8, false, nosePaint,
    );

    // White beard (full, rounded below face)
    final beardPaint = p..color = Colors.white.withValues(alpha: 0.92);
    final beardPath = Path();
    beardPath.moveTo(cx - r * 0.32, cy + r * 0.0);
    beardPath.quadraticBezierTo(cx - r * 0.36, cy + r * 0.3, cx, cy + r * 0.3);
    beardPath.quadraticBezierTo(cx + r * 0.36, cy + r * 0.3, cx + r * 0.32, cy + r * 0.0);
    beardPath.close();
    canvas.drawPath(beardPath, beardPaint);
    // Beard texture strokes
    final texturePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.015;
    for (var i = 0; i < 5; i++) {
      final x = cx - r * 0.22 + i * r * 0.11;
      canvas.drawLine(Offset(x, cy + r * 0.02), Offset(x + r * 0.03, cy + r * 0.24), texturePaint);
    }

    // Moustache above beard
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + r * 0.0), width: r * 0.44, height: r * 0.1),
      p..color = Colors.white.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_FishermanPainter old) => false;
}

// ── Robot: Unit 7 (Sev) ──────────────────────────────────────────────────────
// Brushed titanium chassis, large teal optical sensors, chest status panel.

class _RobotPainter extends CustomPainter {
  const _RobotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;
    final p = Paint();

    // Background
    canvas.drawCircle(Offset(cx, cy), r, p..color = const Color(0xFF2A3848));

    // Body chassis (lower, dark panel)
    final bodyPath = Path()
      ..moveTo(cx - r * 0.9, cy + r)
      ..lineTo(cx - r * 0.5, cy + r * 0.1)
      ..lineTo(cx - r * 0.42, cy - r * 0.0)
      ..lineTo(cx + r * 0.42, cy - r * 0.0)
      ..lineTo(cx + r * 0.5, cy + r * 0.1)
      ..lineTo(cx + r * 0.9, cy + r)
      ..close();
    canvas.drawPath(bodyPath, p..color = const Color(0xFF1A2430));

    // Chest panel border (titanium finish)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + r * 0.3), width: r * 0.7, height: r * 0.5),
        Radius.circular(r * 0.06),
      ),
      p..color = const Color(0xFF3A4A5C),
    );
    // Chest panel recess
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy + r * 0.3), width: r * 0.6, height: r * 0.4),
        Radius.circular(r * 0.04),
      ),
      p..color = const Color(0xFF0E1620),
    );
    // Status lights (3 green, 1 yellow)
    final lightColors = [
      const Color(0xFF33EE55),
      const Color(0xFF33EE55),
      const Color(0xFF33EE55),
      const Color(0xFFEEDD22),
    ];
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(
        Offset(cx - r * 0.18 + i * r * 0.12, cy + r * 0.3),
        r * 0.04,
        p..color = lightColors[i],
      );
    }
    // Panel vent (horizontal slats)
    final ventPaint = Paint()
      ..color = const Color(0xFF0A1018)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.03;
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(
        Offset(cx - r * 0.22, cy + r * 0.14 + i * r * 0.1),
        Offset(cx + r * 0.22, cy + r * 0.14 + i * r * 0.1),
        ventPaint,
      );
    }

    // Neck connector
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy - r * 0.04), width: r * 0.26, height: r * 0.14),
        Radius.circular(r * 0.04),
      ),
      p..color = const Color(0xFF4A5868),
    );

    // Head (rounded rectangle, brushed titanium)
    final headRect = Rect.fromCenter(
      center: Offset(cx, cy - r * 0.52),
      width: r * 0.82,
      height: r * 0.62,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(headRect, Radius.circular(r * 0.12)),
      p..color = const Color(0xFF5A6878),
    );
    // Head edge highlight (lighter top edge)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy - r * 0.52), width: r * 0.82, height: r * 0.62),
        Radius.circular(r * 0.12),
      ),
      Paint()
        ..color = const Color(0xFF7A8A98)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.025,
    );

    // Face plate (smooth oval)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.52), width: r * 0.72, height: r * 0.52),
      p..color = const Color(0xFF4A5868),
    );

    // Optical sensors — large circular, teal glow with ring
    final leftEye = Offset(cx - r * 0.19, cy - r * 0.52);
    final rightEye = Offset(cx + r * 0.19, cy - r * 0.52);
    for (final eye in [leftEye, rightEye]) {
      canvas.drawCircle(eye, r * 0.14, p..color = const Color(0xFF0A1820));
      canvas.drawCircle(eye, r * 0.11, p..color = const Color(0xFF006655));
      canvas.drawCircle(eye, r * 0.08, p..color = const Color(0xFF00CCAA));
      canvas.drawCircle(eye, r * 0.04, p..color = const Color(0xFF44FFEE));
      // Lens highlight
      canvas.drawCircle(
        Offset(eye.dx - r * 0.03, eye.dy - r * 0.04),
        r * 0.02,
        p..color = Colors.white.withValues(alpha: 0.6),
      );
      // Sensor ring
      canvas.drawCircle(
        eye, r * 0.14,
        Paint()
          ..color = const Color(0xFF4A6878)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.02,
      );
    }

    // Antenna
    final antennaPaint = Paint()
      ..color = const Color(0xFF7A8A98)
      ..strokeWidth = r * 0.04
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, cy - r * 0.83), Offset(cx, cy - r * 0.72), antennaPaint);
    // Antenna tip LED
    canvas.drawCircle(Offset(cx, cy - r * 0.86), r * 0.055, p..color = const Color(0xFFFFDD22));
    // Antenna glow ring
    canvas.drawCircle(
      Offset(cx, cy - r * 0.86), r * 0.07,
      Paint()
        ..color = const Color(0xFFFFDD22).withValues(alpha: 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.03,
    );
  }

  @override
  bool shouldRepaint(_RobotPainter old) => false;
}

// ── Explorer: Tomás Reyes ─────────────────────────────────────────────────────
// Forest green background, khaki vest with pockets, wide-brim hat, curly hair.

class _ExplorerPainter extends CustomPainter {
  const _ExplorerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;
    final p = Paint();

    // Background
    canvas.drawCircle(Offset(cx, cy), r, p..color = const Color(0xFF1E5020));

    // Khaki vest body
    final vestPath = Path()
      ..moveTo(cx - r * 0.9, cy + r)
      ..lineTo(cx - r * 0.52, cy + r * 0.22)
      ..quadraticBezierTo(cx, cy + r * 0.08, cx + r * 0.52, cy + r * 0.22)
      ..lineTo(cx + r * 0.9, cy + r)
      ..close();
    canvas.drawPath(vestPath, p..color = const Color(0xFF7A6428));

    // Vest pockets (small rectangles on left and right)
    for (final sign in [-1.0, 1.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx + sign * r * 0.32, cy + r * 0.42),
            width: r * 0.22,
            height: r * 0.18,
          ),
          Radius.circular(r * 0.03),
        ),
        p..color = const Color(0xFF5A4A18),
      );
      // Pocket flap
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(cx + sign * r * 0.32, cy + r * 0.34),
          width: r * 0.22,
          height: r * 0.04,
        ),
        p..color = const Color(0xFF4A3A10),
      );
    }

    // Shirt collar visible at V-neck
    canvas.drawPath(
      Path()
        ..moveTo(cx - r * 0.1, cy + r * 0.1)
        ..lineTo(cx, cy + r * 0.22)
        ..lineTo(cx + r * 0.1, cy + r * 0.1),
      Paint()
        ..color = const Color(0xFFCCB880)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.04,
    );

    // Neck
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy + r * 0.08), width: r * 0.24, height: r * 0.18),
      p..color = const Color(0xFFB87030),
    );

    // Face (warm brown skin, young)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.2), width: r * 0.72, height: r * 0.82),
      p..color = const Color(0xFFB87030),
    );

    // Wide-brim hat (canvas/khaki)
    final hatPaint = p..color = const Color(0xFF8A6A20);
    // Crown
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.6), width: r * 0.6, height: r * 0.42),
      hatPaint,
    );
    // Brim (wider, tilted slightly)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.44), width: r * 1.5, height: r * 0.14),
      p..color = const Color(0xFF7A5A14),
    );
    // Hat band (darker stripe)
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.47), width: r * 0.6, height: r * 0.09),
      p..color = const Color(0xFF5A3A08),
    );

    // Curly black hair visible under hat brim at sides
    final hairPaint = p..color = const Color(0xFF1A0A00);
    for (var i = 0; i < 7; i++) {
      final angle = math.pi * 0.55 + i * math.pi * 0.13;
      final hx = cx + math.cos(angle) * r * 0.32;
      final hy = cy - r * 0.3 + math.sin(angle) * r * 0.08;
      canvas.drawCircle(Offset(hx, hy), r * 0.065, hairPaint);
    }

    // Eyebrows (thick, expressive)
    final browPaint = Paint()
      ..color = const Color(0xFF1A0A00)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.04
      ..strokeCap = StrokeCap.round;
    final eyeY = cy - r * 0.26;
    canvas.drawLine(
      Offset(cx - r * 0.26, eyeY - r * 0.1),
      Offset(cx - r * 0.1, eyeY - r * 0.07),
      browPaint,
    );
    canvas.drawLine(
      Offset(cx + r * 0.1, eyeY - r * 0.07),
      Offset(cx + r * 0.26, eyeY - r * 0.1),
      browPaint,
    );

    // Eyes — wide, warm brown, full of wonder
    final eyeLx = cx - r * 0.18;
    final eyeRx = cx + r * 0.18;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(eyeLx, eyeY), width: r * 0.16, height: r * 0.13),
      p..color = Colors.white,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(eyeRx, eyeY), width: r * 0.16, height: r * 0.13),
      p..color = Colors.white,
    );
    // Warm brown irises
    canvas.drawCircle(Offset(eyeLx, eyeY), r * 0.06, p..color = const Color(0xFF7A4010));
    canvas.drawCircle(Offset(eyeRx, eyeY), r * 0.06, p..color = const Color(0xFF7A4010));
    // Pupils
    canvas.drawCircle(Offset(eyeLx, eyeY), r * 0.03, p..color = const Color(0xFF1A0A00));
    canvas.drawCircle(Offset(eyeRx, eyeY), r * 0.03, p..color = const Color(0xFF1A0A00));
    // Highlights
    canvas.drawCircle(Offset(eyeLx + r * 0.02, eyeY - r * 0.02), r * 0.012,
        p..color = Colors.white.withValues(alpha: 0.8));
    canvas.drawCircle(Offset(eyeRx + r * 0.02, eyeY - r * 0.02), r * 0.012,
        p..color = Colors.white.withValues(alpha: 0.8));

    // Nose — broad, with rounded tip
    final nosePaint = Paint()
      ..color = const Color(0xFF9A5820)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.03;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, cy - r * 0.06), width: r * 0.18, height: r * 0.16),
      math.pi * 0.1, math.pi * 0.8, false, nosePaint,
    );

    // Mouth — open smile, tongue-out concentration moment
    final mouthPaint = Paint()
      ..color = const Color(0xFF7A3A10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.03
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, cy + r * 0.04), width: r * 0.26, height: r * 0.14),
      0, math.pi, false, mouthPaint,
    );
    // Teeth hint
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy + r * 0.09), width: r * 0.18, height: r * 0.05),
      p..color = Colors.white.withValues(alpha: 0.7),
    );

    // Right knee scrape indicator (small pink mark on bottom)
    canvas.drawCircle(
      Offset(cx + r * 0.42, cy + r * 0.72),
      r * 0.04,
      p..color = const Color(0xFFD07050).withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_ExplorerPainter old) => false;
}
