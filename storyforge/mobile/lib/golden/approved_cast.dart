// Characters Karthik approved after Episode 4 (2026-12-27). Looks and voices are
// written out in full, so they never change when the design rules do.
// (Kutti, the baby crow, was taken out of the series on 2026-12-28.)
import 'dart:convert';

import 'cast.dart';

List<GoldenCharacter> approvedCharacters() =>
    [for (final j in jsonDecode(_approved) as List) GoldenCharacter.fromJson(j as Map)..builtIn = true];

const _approved = r'''
[
  {
    "name": "Zyn",
    "kind": "person",
    "look": {
      "creature": {
        "plan": "biped",
        "head": "wide",
        "ears": "none",
        "top": "antennae",
        "tail": "none",
        "pattern": "none",
        "mouth": "mouth",
        "size": 0.82,
        "head_size": 1.2,
        "body": "#33b3ad",
        "belly": "#a3d7c9",
        "accent": "#ed85a8",
        "eyes": [
          {
            "kind": "round",
            "color": "#8047ad",
            "size": 1.0
          },
          {
            "kind": "round",
            "color": "#8047ad",
            "size": 1.0
          },
          {
            "kind": "round",
            "color": "#8047ad",
            "size": 1.0
          }
        ],
        "wings": false,
        "glow": false
      }
    },
    "expr": "surprised",
    "en_voice": "af_heart",
    "en_speed": 1.0,
    "ta_voice": "Kore",
    "ta_style": "a curious alien woman, soft and gentle, amazed by everything, speaking natural Tamil",
    "say_as": "",
    "voice_fx": ""
  }
]
''';
