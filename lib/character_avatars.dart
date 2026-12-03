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
// Orange circle background, flight suit collar, tight bun hair.

class _PilotPainter extends CustomPainter {
  const _PilotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;

    // Background circle
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()..color = const Color(0xFFE07020),
    );

    // Flight suit body (lower half)
    final suitPaint = Paint()..color = const Color(0xFF7A3800);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      math.pi * 0.15,
      math.pi * 0.7,
      true,
      suitPaint,
    );

    // Face (skin circle)
    final skinPaint = Paint()..color = const Color(0xFFD4956A);
    canvas.drawCircle(Offset(cx, cy * 0.78), r * 0.34, skinPaint);

    // Hair bun (dark circle above head)
    final hairPaint = Paint()..color = const Color(0xFF1A0A00);
    canvas.drawCircle(Offset(cx, cy * 0.44), r * 0.14, hairPaint);

    // Neck
    final neckPaint = Paint()..color = const Color(0xFFD4956A);
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy * 0.96), width: r * 0.2, height: r * 0.18),
      neckPaint,
    );

    // Silver wristband hint (small arc)
    final bandPaint = Paint()
      ..color = const Color(0xFFCCCCCC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.04;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx + r * 0.38, cy + r * 0.3), radius: r * 0.09),
      math.pi * 0.4,
      math.pi * 1.2,
      false,
      bandPaint,
    );
  }

  @override
  bool shouldRepaint(_PilotPainter old) => false;
}

// ── Fisherman: Callum Maris ───────────────────────────────────────────────────
// Deep blue background, white beard, woollen cap.

class _FishermanPainter extends CustomPainter {
  const _FishermanPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;

    // Background circle
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()..color = const Color(0xFF1A3A6A),
    );

    // Peacoat body (lower)
    final coatPaint = Paint()..color = const Color(0xFF0D2244);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      math.pi * 0.12,
      math.pi * 0.76,
      true,
      coatPaint,
    );

    // Face
    final skinPaint = Paint()..color = const Color(0xFFB87850);
    canvas.drawCircle(Offset(cx, cy * 0.75), r * 0.3, skinPaint);

    // White beard (rounded rect below face)
    final beardPaint = Paint()..color = Colors.white.withValues(alpha: 0.9);
    final beardRect = Rect.fromCenter(
      center: Offset(cx, cy * 0.92),
      width: r * 0.52,
      height: r * 0.3,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(beardRect, Radius.circular(r * 0.15)),
      beardPaint,
    );

    // Woollen cap
    final capPaint = Paint()..color = const Color(0xFF2244AA);
    final capRect = Rect.fromCenter(
      center: Offset(cx, cy * 0.52),
      width: r * 0.72,
      height: r * 0.32,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(capRect, Radius.circular(r * 0.14)),
      capPaint,
    );
    // Cap brim
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy * 0.62), width: r * 0.78, height: r * 0.08),
      capPaint,
    );

    // Grey eyes (two small circles)
    final eyePaint = Paint()..color = const Color(0xFFCCCCCC);
    canvas.drawCircle(Offset(cx - r * 0.1, cy * 0.74), r * 0.05, eyePaint);
    canvas.drawCircle(Offset(cx + r * 0.1, cy * 0.74), r * 0.05, eyePaint);
  }

  @override
  bool shouldRepaint(_FishermanPainter old) => false;
}

// ── Robot: Unit 7 (Sev) ──────────────────────────────────────────────────────
// Slate grey background, rectangular head, circular optical sensors, antenna.

class _RobotPainter extends CustomPainter {
  const _RobotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;

    // Background circle
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()..color = const Color(0xFF3A4A5A),
    );

    // Body panel (lower)
    final bodyPaint = Paint()..color = const Color(0xFF1E2A36);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      math.pi * 0.1,
      math.pi * 0.8,
      true,
      bodyPaint,
    );

    // Head rectangle
    final headPaint = Paint()..color = const Color(0xFF607888);
    final headRect = Rect.fromCenter(
      center: Offset(cx, cy * 0.7),
      width: r * 0.72,
      height: r * 0.56,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(headRect, Radius.circular(r * 0.1)),
      headPaint,
    );

    // Optical sensors (two large circles)
    final leftEye = Offset(cx - r * 0.16, cy * 0.69);
    final rightEye = Offset(cx + r * 0.16, cy * 0.69);
    final eyeRingPaint = Paint()
      ..color = const Color(0xFF1A2530)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(leftEye, r * 0.1, eyeRingPaint);
    canvas.drawCircle(rightEye, r * 0.1, eyeRingPaint);
    // Glow (teal)
    final glowPaint = Paint()..color = const Color(0xFF00CCBB);
    canvas.drawCircle(leftEye, r * 0.06, glowPaint);
    canvas.drawCircle(rightEye, r * 0.06, glowPaint);

    // Antenna
    final antennaPaint = Paint()
      ..color = const Color(0xFF8899AA)
      ..strokeWidth = r * 0.04
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(cx, cy * 0.44),
      Offset(cx, cy * 0.3),
      antennaPaint,
    );
    canvas.drawCircle(
      Offset(cx, cy * 0.28),
      r * 0.05,
      Paint()..color = const Color(0xFFFFDD44),
    );

    // Chest status light strip
    final lightPaint = Paint()..color = const Color(0xFF44DD44);
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(cx - r * 0.12 + i * r * 0.12, cy + r * 0.1),
        r * 0.03,
        lightPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RobotPainter old) => false;
}

// ── Explorer: Tomás Reyes ─────────────────────────────────────────────────────
// Forest green background, wide-brim hat, curly hair.

class _ExplorerPainter extends CustomPainter {
  const _ExplorerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final cx = r;
    final cy = r;

    // Background circle
    canvas.drawCircle(
      Offset(cx, cy),
      r,
      Paint()..color = const Color(0xFF2A6A2A),
    );

    // Explorer vest body (lower)
    final vestPaint = Paint()..color = const Color(0xFF5A4A20);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: r),
      math.pi * 0.12,
      math.pi * 0.76,
      true,
      vestPaint,
    );

    // Face
    final skinPaint = Paint()..color = const Color(0xFFC07840);
    canvas.drawCircle(Offset(cx, cy * 0.76), r * 0.3, skinPaint);

    // Wide-brim hat
    final hatPaint = Paint()..color = const Color(0xFF7A5A18);
    // Crown
    final crownRect = Rect.fromCenter(
      center: Offset(cx, cy * 0.52),
      width: r * 0.52,
      height: r * 0.28,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(crownRect, Radius.circular(r * 0.12)),
      hatPaint,
    );
    // Brim
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy * 0.63), width: r * 1.3, height: r * 0.1),
        Radius.circular(r * 0.05),
      ),
      hatPaint,
    );

    // Dark curly hair visible under hat
    final hairPaint = Paint()..color = const Color(0xFF1A0A00);
    for (var i = 0; i < 5; i++) {
      final angle = math.pi * 0.65 + i * math.pi * 0.14;
      canvas.drawCircle(
        Offset(
          cx + math.cos(angle) * r * 0.28,
          cy * 0.7 + math.sin(angle) * r * 0.1,
        ),
        r * 0.07,
        hairPaint,
      );
    }

    // Eyes (wide brown)
    final eyePaint = Paint()..color = const Color(0xFF4A2800);
    canvas.drawCircle(Offset(cx - r * 0.1, cy * 0.75), r * 0.05, eyePaint);
    canvas.drawCircle(Offset(cx + r * 0.1, cy * 0.75), r * 0.05, eyePaint);
  }

  @override
  bool shouldRepaint(_ExplorerPainter old) => false;
}
