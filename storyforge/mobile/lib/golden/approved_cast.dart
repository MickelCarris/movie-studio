// Characters Karthik approved after Episode 4 (2026-12-27). Looks and voices are
// written out in full, so they never change when the design rules do.
import 'dart:convert';

import 'cast.dart';

List<GoldenCharacter> approvedCharacters() =>
    [for (final j in jsonDecode(_approved) as List) GoldenCharacter.fromJson(j as Map)..builtIn = true];

const _approved = r'''
[
  {
    "name": "Kutti",
    "kind": "person",
    "look": {
      "creature": {
        "plan": "bird",
        "head": "round",
        "ears": "none",
        "top": "tuft",
        "tail": "feather",
        "pattern": "none",
        "mouth": "beak",
        "size": 0.4,
        "head_size": 1.35,
        "body": "#212133",
        "belly": "#4e4b56",
        "accent": "#e09433",
        "eyes": [
          {
            "kind": "round",
            "color": "#b3cce0",
            "size": 1.3
          },
          {
            "kind": "star",
            "color": "#f2b829",
            "size": 1.0
          }
        ],
        "wings": true,
        "glow": false
      }
    },
    "expr": "smug",
    "en_voice": "am_liam",
    "en_speed": 1.14,
    "ta_voice": "Sadachbia",
    "ta_style": "a tiny, naughty talking baby crow, high childlike voice, playful and quick",
    "say_as": "",
    "voice_fx": ""
  },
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
