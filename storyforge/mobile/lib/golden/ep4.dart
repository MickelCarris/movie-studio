// Golden Seed Episode 4 "The Tree World": the new characters (saved once,
// same look and voice in every shot and every later episode).
import 'art.dart';
import 'cast.dart';
import 'cx.dart';
import 'ep2.dart' show ep2Characters;

List<GoldenCharacter> ep4Characters() => [
      ...ep2Characters().where((c) => c.name == 'Young Grandma'),
      GoldenCharacter(
          name: 'Valli',
          look: const CharLook(
            body: 'grandma',
            hair: C3(0.07, 0.05, 0.05),
            skin: C3(0.62, 0.42, 0.30),
            skinD: C3(0.49, 0.32, 0.22),
            top: C3(0.16, 0.52, 0.32),
            bottom: C3(0.13, 0.45, 0.28),
            sleeve: C3(0.18, 0.56, 0.35),
            accent: C3(0.85, 0.62, 0.15),
            accent2: C3(0.9, 0.7, 0.2),
            side: (C3(0.18, 0.56, 0.35), C3(0.13, 0.45, 0.28)),
            bindi: true,
            flower: true,
            earrings: true,
          ),
          expr: 'angry',
          enVoice: 'af_bella',
          taVoice: 'Pulcherrima',
          taStyle: 'a sharp, bossy but loving Tamil village wife, comic, quick tongue',
          builtIn: true),
      GoldenCharacter(
          name: 'Kandasamy',
          look: const CharLook(
            body: 'murugan',
            hair: C3(0.30, 0.29, 0.28),
            skin: C3(0.70, 0.50, 0.36),
            skinD: C3(0.55, 0.37, 0.26),
            top: C3(0.50, 0.10, 0.14),
            bottom: C3(0.97, 0.96, 0.92),
            sleeve: C3(0.98, 0.98, 0.96),
            accent: C3(0.88, 0.70, 0.22),
            glassCol: C3(0.80, 0.62, 0.20),
            side: (C3(0.50, 0.10, 0.14), C3(0.97, 0.96, 0.92)),
            hairStyle: 'full',
            glasses: true,
            moustache: true,
            bindi: true,
          ),
          expr: 'smug',
          enVoice: 'am_santa',
          enSpeed: 0.97,
          taVoice: 'Sadachbia',
          taStyle: 'a greedy but funny old Tamil moneylender, nasal and fussy',
          builtIn: true),
    ];
