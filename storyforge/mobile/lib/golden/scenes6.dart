// Acting that follows the script exactly:
// - talk: two people face each other, the speaker's hands move, the other listens;
// - act: up to four people, each doing their own thing, or one thing after another;
// - eat: a real bite - the food goes to the mouth and comes away smaller;
// - scuffle: a comic fight inside a cloud of dust (nobody gets hurt).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'bgs.dart' show drawPlace;
import 'cast.dart';
import 'cx.dart';
import 'gestures.dart';
import 'places4.dart' show paintChart, shopCounter;
import 'scenes.dart';
import 'scenes4.dart' show bentArm;
import 'scenes5.dart' show handedThing;
import 'stage.dart' show stageThing;

const scenes6Kinds = {'talk', 'act', 'eat', 'scuffle', 'embrace', 'pull', 'twin', 'cuddle', 'wall_cu'};

Set<(String, bool)> placesFor6(Shot s) =>
    scenes6Kinds.contains(s.kind) ? {((s.ex['place'] as String?) ?? 'square', false)} : const {};

GestureDef _g(String name, double len, bool loop, List<Map<String, Object>> keys) =>
    GestureDef.fromJson({'name': name, 'length': len, 'loop': loop, 'keys': keys});

/// Actions every script can use without teaching the app.
final Map<String, GestureDef> builtInGestures = {
  for (final g in [
    _g('laughs', 1.1, true, [{'t': 0, 'right_hand': 'belly', 'left': 14, 'lean': -5, 'mouth': 0.7, 'expr': 'laugh', 'look_up': 0.35, 'crouch': 0.06, 'eyes': 1, 'tilt': -4}, {'t': 0.14, 'crouch': 0.13, 'mouth': 0.5}, {'t': 0.28, 'crouch': 0.04, 'mouth': 0.75}, {'t': 0.42, 'crouch': 0.14, 'mouth': 0.5, 'lean': -1}, {'t': 0.56, 'crouch': 0.06, 'mouth': 0.8, 'tilt': 3}, {'t': 0.7, 'eyes': 1, 'crouch': 0.15, 'mouth': 0.5, 'lean': 4, 'look_up': -0.1}, {'t': 0.84, 'eyes': 0.0, 'crouch': 0.08, 'mouth': 0.7}, {'t': 1.1, 'eyes': 1, 'crouch': 0.06, 'lean': -5, 'tilt': -4, 'look_up': 0.35}]),
    _g('nods', 1.5, true, [{'t': 0, 'look_up': 0.05}, {'t': 0.22, 'look_up': -0.85}, {'t': 0.46, 'look_up': 0.12}, {'t': 0.66, 'look_up': -0.55}, {'t': 0.88, 'look_up': 0.05}, {'t': 1.5, 'look_up': 0.05}]),
    _g('shakes', 1.3, true, [{'t': 0, 'turn': 0, 'expr': 'worried', 'right': 12, 'left': 12}, {'t': 0.2, 'turn': -0.6, 'tilt': -2}, {'t': 0.52, 'turn': 0.6, 'tilt': 2}, {'t': 0.82, 'turn': -0.42, 'tilt': -1}, {'t': 1.08, 'turn': 0.25}, {'t': 1.3, 'turn': 0, 'tilt': 0}]),
    _g('points', 2.6, false, [{'t': 0, 'right': 10, 'turn': 0.2}, {'t': 0.22, 'right_hand': 'chest', 'turn': 0.6, 'lean': -3}, {'t': 0.5, 'right_hand': 'none', 'right': 88, 'lean': 5, 'expr': 'surprised', 'mouth': 0.35}, {'t': 1.2, 'right': 84, 'lean': 4, 'mouth': 0.1}, {'t': 1.4, 'right': 90, 'lean': 6}, {'t': 1.65, 'right': 84, 'lean': 4}, {'t': 2.6, 'right': 82, 'lean': 3}]),
    _g('points up', 2.4, false, [{'t': 0, 'right': 10, 'look_up': 0}, {'t': 0.5, 'right': 152, 'look_up': 0.8, 'lean': -4, 'expr': 'surprised', 'mouth': 0.5, 'turn': 0.2}, {'t': 1.1, 'right': 146, 'mouth': 0.2}, {'t': 1.3, 'right': 153}, {'t': 2.4, 'right': 148, 'look_up': 0.7, 'lean': -3, 'mouth': 0.1}]),
    _g('yawns', 3.0, false, [{'t': 0, 'right': 10, 'left': 10}, {'t': 0.5, 'look_up': 0.2, 'expr': 'dazed', 'mouth': 0.15, 'crouch': 0.1}, {'t': 1.0, 'right_hand': 'mouth', 'mouth': 0.9, 'look_up': 0.65, 'lean': -5, 'left': 30, 'eyes': 1, 'tilt': 5, 'crouch': 0}, {'t': 1.9, 'mouth': 1, 'look_up': 0.75, 'lean': -7, 'left': 42, 'eyes': 1}, {'t': 2.4, 'mouth': 0.1, 'look_up': -0.3, 'lean': 0, 'left': 12, 'eyes': 0.6}, {'t': 3.0, 'right_hand': 'none', 'right': 10, 'look_up': -0.15, 'eyes': 0.3, 'crouch': 0.12, 'tilt': 0}]),
    _g('stretches', 2.8, false, [{'t': 0, 'right': 10, 'left': 10, 'crouch': 0.15}, {'t': 0.9, 'right': 160, 'left': 158, 'lean': -3, 'mouth': 0.3, 'crouch': 0, 'look_up': 0.5, 'eyes': 1}, {'t': 1.5, 'right': 164, 'left': 150, 'lean': 9, 'tilt': -4}, {'t': 2.0, 'right': 150, 'left': 164, 'lean': -8, 'tilt': 4}, {'t': 2.8, 'right': 12, 'left': 12, 'lean': 0, 'tilt': 0, 'mouth': 0, 'eyes': 0, 'look_up': 0, 'crouch': 0.08, 'expr': 'smile'}]),
    _g('sneezes', 2.4, false, [{'t': 0, 'turn': 0.4}, {'t': 0.5, 'right_hand': 'chin', 'look_up': 0.4, 'mouth': 0.25, 'eyes': 0.6, 'expr': 'dazed', 'lean': -3}, {'t': 0.95, 'look_up': 0.9, 'lean': -9, 'mouth': 0.75, 'eyes': 1, 'crouch': 0}, {'t': 1.1, 'right_hand': 'mouth', 'look_up': -1, 'lean': 20, 'mouth': 0.9, 'crouch': 0.55}, {'t': 1.35, 'lean': 15, 'mouth': 0.1, 'crouch': 0.4}, {'t': 1.8, 'lean': 3, 'crouch': 0.05, 'look_up': -0.1, 'eyes': 0, 'expr': 'confused'}, {'t': 2.4, 'right_hand': 'none', 'right': 12, 'lean': 0, 'look_up': 0, 'crouch': 0}]),
    _g('coughs', 1.7, true, [{'t': 0, 'right_hand': 'mouth', 'left_hand': 'chest', 'lean': 6, 'turn': 0.35, 'expr': 'worried', 'look_up': -0.3}, {'t': 0.16, 'lean': 13, 'mouth': 0.65, 'look_up': -0.7, 'crouch': 0.25, 'eyes': 1}, {'t': 0.36, 'lean': 8, 'mouth': 0.05, 'crouch': 0.12}, {'t': 0.52, 'lean': 14, 'mouth': 0.7, 'crouch': 0.28}, {'t': 0.75, 'lean': 8, 'mouth': 0, 'crouch': 0.1}, {'t': 1.2, 'lean': 5, 'eyes': 0.3, 'crouch': 0.05, 'look_up': -0.2}, {'t': 1.7, 'lean': 6, 'look_up': -0.3}]),
    _g('bows', 2.6, false, [{'t': 0, 'lean': 0, 'turn': 0.3}, {'t': 0.4, 'right_hand': 'clasp', 'left_hand': 'clasp', 'right_y': 5, 'left_y': 5, 'turn': 0.5}, {'t': 1.05, 'lean': 30, 'look_up': -0.9, 'crouch': 0.15, 'eyes': 1}, {'t': 1.6, 'lean': 30}, {'t': 2.2, 'lean': 0, 'look_up': 0, 'eyes': 0, 'crouch': 0}, {'t': 2.6, 'expr': 'smile'}]),
    _g('stomps', 1.0, true, [{'t': 0, 'right_hand': 'hip', 'left_hand': 'hip', 'expr': 'angry', 'right_foot': 0, 'lean': 0, 'look_up': -0.1}, {'t': 0.28, 'right_foot': 11, 'lean': -5, 'crouch': 0}, {'t': 0.42, 'right_foot': 0, 'lean': 3, 'crouch': 0.32, 'mouth': 0.35}, {'t': 0.62, 'crouch': 0.08, 'lean': 0, 'mouth': 0.1}, {'t': 1.0, 'crouch': 0}]),
    _g('thinks', 3.2, false, [{'t': 0, 'right': 10, 'left': 10}, {'t': 0.6, 'right_hand': 'chin', 'left_hand': 'belly', 'look_up': 0.5, 'turn': 0.35, 'expr': 'confused', 'tilt': 5}, {'t': 1.6, 'turn': -0.25, 'tilt': -3, 'look_up': 0.65}, {'t': 2.4, 'turn': 0.1, 'look_up': -0.2, 'tilt': 4, 'crouch': 0.06}, {'t': 3.2, 'turn': 0.25, 'look_up': 0.4, 'tilt': 3}]),
    _g('shivers', 0.44, true, [{'t': 0, 'right_hand': 'clasp', 'left_hand': 'clasp', 'lean': -0.8, 'expr': 'worried', 'mouth': 0.15, 'crouch': 0.3, 'look_up': -0.15, 'right_x': 0}, {'t': 0.11, 'lean': 0.8, 'right_x': 0.7, 'crouch': 0.34}, {'t': 0.22, 'lean': -0.6, 'right_x': -0.4, 'crouch': 0.29}, {'t': 0.33, 'lean': 0.7, 'right_x': 0.5, 'crouch': 0.33}, {'t': 0.44, 'lean': -0.8, 'right_x': 0, 'crouch': 0.3}]),
    _g('trembles', 0.44, true, [{'t': 0, 'right_hand': 'clasp', 'left_hand': 'clasp', 'lean': -0.8, 'expr': 'worried', 'mouth': 0.15, 'crouch': 0.3, 'look_up': -0.15, 'right_x': 0}, {'t': 0.11, 'lean': 0.8, 'right_x': 0.7, 'crouch': 0.34}, {'t': 0.22, 'lean': -0.6, 'right_x': -0.4, 'crouch': 0.29}, {'t': 0.33, 'lean': 0.7, 'right_x': 0.5, 'crouch': 0.33}, {'t': 0.44, 'lean': -0.8, 'right_x': 0, 'crouch': 0.3}]),
    _g('screams', 1.3, true, [{'t': 0, 'right_hand': 'cheek', 'left_hand': 'cheek', 'mouth': 1, 'expr': 'surprised', 'lean': -4, 'crouch': 0.15, 'look_up': 0.2, 'tilt': -3}, {'t': 0.4, 'mouth': 0.85, 'tilt': 3, 'crouch': 0.25}, {'t': 0.85, 'mouth': 1, 'tilt': -3, 'crouch': 0.15}, {'t': 1.3, 'mouth': 1}]),
    _g('shouts', 1.8, true, [{'t': 0, 'right_hand': 'cheek', 'right_x': 2, 'right_y': -2, 'mouth': 0.2, 'expr': 'angry', 'lean': -3, 'turn': 0.6, 'look_up': 0.1}, {'t': 0.3, 'mouth': 0.95, 'lean': 9, 'crouch': 0.12}, {'t': 0.85, 'mouth': 0.8, 'lean': 8}, {'t': 1.1, 'mouth': 0.1, 'lean': 1, 'crouch': 0}, {'t': 1.8, 'mouth': 0.2, 'lean': -3}]),
    _g('sings', 3.0, true, [{'t': 0, 'right_hand': 'front', 'left_hand': 'chest', 'mouth': 0.6, 'lean': -4, 'look_up': 0.3, 'expr': 'smile', 'tilt': -5, 'crouch': 0.1}, {'t': 0.7, 'mouth': 0.25, 'lean': 0, 'right_x': 5, 'right_y': 6, 'crouch': 0}, {'t': 1.5, 'mouth': 0.8, 'lean': 4, 'tilt': 5, 'right_x': 9, 'right_y': 10, 'look_up': 0.45, 'eyes': 0.8, 'crouch': 0.1}, {'t': 2.2, 'mouth': 0.3, 'lean': 1, 'right_x': 4, 'right_y': 4, 'eyes': 0, 'crouch': 0}, {'t': 3.0, 'mouth': 0.6, 'lean': -4, 'tilt': -5, 'right_x': 0, 'right_y': 0, 'look_up': 0.3, 'crouch': 0.1}]),
    _g('unfolds', 2.8, false, [{'t': 0, 'right_hand': 'clasp', 'left_hand': 'clasp', 'look_up': -0.7, 'turn': 0}, {'t': 0.9, 'right_hand': 'front', 'left_hand': 'front', 'lean': 2}, {'t': 1.6, 'turn': -0.15, 'mouth': 0.15, 'tilt': 3}, {'t': 2.8, 'turn': 0.15, 'expr': 'surprised', 'mouth': 0.4, 'tilt': -2}]),
    // hands held out, unable to keep the thing in them still
    _g('holds shaking', 0.4, true, [{'t': 0, 'right_hand': 'front', 'left_hand': 'front', 'look_up': -0.6, 'expr': 'worried', 'mouth': 0.2, 'lean': -0.5, 'crouch': 0.15}, {'t': 0.1, 'right_y': 1.6, 'left_y': -1.2, 'lean': 0.5}, {'t': 0.2, 'right_y': -1, 'left_y': 1.4, 'lean': -0.4}, {'t': 0.3, 'right_y': 1.8, 'left_y': -0.8, 'lean': 0.5}, {'t': 0.4, 'right_y': 0, 'left_y': 0, 'lean': -0.5}]),
    _g('looks around', 3.4, false, [{'t': 0, 'turn': 0}, {'t': 0.55, 'turn': -0.9, 'expr': 'surprised', 'lean': -3}, {'t': 1.35, 'turn': -0.8, 'look_up': 0.15, 'tilt': -2}, {'t': 1.95, 'turn': 0.9, 'lean': 3, 'look_up': 0, 'tilt': 0}, {'t': 2.8, 'turn': 0.8, 'look_up': -0.1}, {'t': 3.4, 'turn': 0.15, 'lean': 0, 'expr': 'confused'}]),
    _g('looks up', 2.6, false, [{'t': 0, 'look_up': 0}, {'t': 0.7, 'look_up': 0.9, 'expr': 'surprised', 'lean': -5}, {'t': 1.4, 'mouth': 0.35}, {'t': 2.6, 'look_up': 1, 'lean': -6, 'mouth': 0.2}]),
    _g('hides', 2.6, false, [{'t': 0, 'right': 10, 'left': 10}, {'t': 0.35, 'crouch': 0.4, 'lean': -6, 'expr': 'worried'}, {'t': 0.75, 'right_hand': 'brow', 'left_hand': 'brow', 'crouch': 0.95, 'lean': 8, 'look_up': -0.8, 'eyes': 1}, {'t': 1.7, 'crouch': 1}, {'t': 2.1, 'eyes': 0, 'look_up': -0.4, 'turn': 0.4, 'crouch': 0.85}, {'t': 2.6, 'crouch': 0.9}]),
    _g('blushes', 2.8, false, [{'t': 0, 'turn': 0}, {'t': 0.6, 'right_hand': 'cheek', 'left_hand': 'belly', 'turn': -0.5, 'look_up': -0.5, 'expr': 'smile', 'lean': -3, 'tilt': -7, 'crouch': 0.1}, {'t': 1.5, 'lean': 2, 'tilt': -9, 'eyes': 0.7}, {'t': 2.1, 'eyes': 0, 'turn': -0.3}, {'t': 2.8, 'lean': -2, 'tilt': -7, 'eyes': 0}]),
    _g('gasps', 2.2, false, [{'t': 0, 'mouth': 0}, {'t': 0.22, 'mouth': 0.9, 'expr': 'surprised', 'right_hand': 'chest', 'left': 34, 'lean': -8, 'look_up': 0.15, 'crouch': 0}, {'t': 0.6, 'mouth': 0.75, 'left': 26, 'lean': -6}, {'t': 2.2, 'mouth': 0.4, 'lean': -4, 'left': 18}]),
    _g('sighs', 2.6, false, [{'t': 0, 'look_up': 0}, {'t': 0.8, 'look_up': 0.35, 'lean': -3, 'right': 14, 'left': 14, 'crouch': 0}, {'t': 1.5, 'look_up': -0.65, 'lean': 4, 'mouth': 0.35, 'expr': 'worried', 'crouch': 0.22, 'eyes': 0.7, 'right': 6, 'left': 6, 'tilt': 4}, {'t': 2.6, 'mouth': 0, 'crouch': 0.2, 'eyes': 0.2, 'look_up': -0.5}]),
    _g('throws', 2.2, false, [{'t': 0, 'right_hand': 'front', 'turn': 0.6}, {'t': 0.5, 'right_hand': 'none', 'right': 112, 'left': 45, 'lean': -14, 'crouch': 0.35, 'turn': 0.45, 'left_foot': 0}, {'t': 0.64, 'right': 116, 'lean': -16, 'left_foot': 3}, {'t': 0.86, 'right': 84, 'left': 15, 'lean': 13, 'mouth': 0.4, 'crouch': 0.2, 'turn': 0.8, 'left_foot': 0, 'shift': 5}, {'t': 1.05, 'right': 40, 'lean': 21, 'left': 25}, {'t': 1.6, 'right': 14, 'left': 12, 'lean': 4, 'crouch': 0.05, 'mouth': 0, 'shift': 5}, {'t': 2.2, 'right': 12, 'lean': 0}]),
    _g('pushes', 2.0, false, [{'t': 0, 'turn': 0.8}, {'t': 0.45, 'right_hand': 'chest', 'left_hand': 'chest', 'lean': -7, 'crouch': 0.35, 'expr': 'angry'}, {'t': 0.75, 'right_hand': 'none', 'left_hand': 'front', 'right': 80, 'left_x': 16, 'left_y': 5, 'lean': 17, 'crouch': 0.45, 'mouth': 0.4, 'shift': 7}, {'t': 1.4, 'lean': 13, 'crouch': 0.3}, {'t': 2.0, 'right_hand': 'none', 'left_hand': 'none', 'right': 15, 'left': 15, 'lean': 2, 'crouch': 0, 'mouth': 0}]),
    _g('pulls', 1.5, true, [{'t': 0, 'right_hand': 'front', 'left_hand': 'front', 'right_x': 12, 'left_x': 22, 'turn': 0.8, 'lean': 4, 'crouch': 0.35, 'expr': 'angry'}, {'t': 0.55, 'right_x': 3, 'left_x': 12, 'lean': -17, 'crouch': 0.7, 'mouth': 0.35}, {'t': 0.85, 'lean': -15, 'crouch': 0.65}, {'t': 1.5, 'right_x': 12, 'left_x': 22, 'lean': 4, 'crouch': 0.35, 'mouth': 0}]),
    _g('picks', 2.8, false, [{'t': 0, 'right': 10, 'turn': 0.5, 'look_up': -0.3}, {'t': 0.8, 'right_hand': 'floor', 'left_hand': 'lap', 'lean': 38, 'look_up': -0.8, 'crouch': 1.25, 'turn': 0.7}, {'t': 1.25, 'right_hand': 'floor', 'lean': 38, 'crouch': 1.25}, {'t': 2.1, 'right_hand': 'front', 'left_hand': 'none', 'left': 10, 'lean': 2, 'crouch': 0.05, 'look_up': -0.5, 'expr': 'smile'}, {'t': 2.8, 'lean': 0, 'crouch': 0, 'look_up': -0.4, 'turn': 0.4}]),
    _g('drinks', 3.0, false, [{'t': 0, 'right_hand': 'front', 'look_up': -0.2}, {'t': 0.6, 'right_hand': 'mouth', 'right_x': 3, 'right_y': -1, 'look_up': 0.1}, {'t': 1.2, 'look_up': 0.5, 'lean': -5, 'eyes': 0.7, 'right_y': 0}, {'t': 1.9, 'look_up': 0.6, 'lean': -6}, {'t': 2.4, 'right_hand': 'front', 'right_x': 0, 'right_y': 0, 'look_up': 0, 'lean': 0, 'eyes': 0, 'expr': 'smile'}, {'t': 3.0, 'mouth': 0.2}]),
    _g('prays', 3.0, false, [{'t': 0, 'right': 10}, {'t': 0.6, 'right_hand': 'clasp', 'left_hand': 'clasp', 'right_y': 5, 'left_y': 5, 'look_up': -0.35, 'expr': 'blank'}, {'t': 1.1, 'eyes': 1, 'look_up': -0.55}, {'t': 1.9, 'lean': 0, 'crouch': 0.06, 'eyes': 1}, {'t': 3.0, 'look_up': -0.5, 'eyes': 1, 'crouch': 0}]),
    _g('smiles', 2.4, false, [{'t': 0, 'expr': 'smile'}, {'t': 0.9, 'tilt': 6, 'turn': 0.2, 'lean': 1, 'eyes': 0.15}, {'t': 2.4, 'tilt': 4, 'lean': -1, 'eyes': 0}]),
    _g('frowns', 2.2, false, [{'t': 0, 'expr': 'smile'}, {'t': 0.35, 'expr': 'angry', 'right_hand': 'hip', 'look_up': -0.25}, {'t': 1.0, 'lean': 4, 'turn': 0.35, 'tilt': -3}, {'t': 2.2, 'lean': 3, 'tilt': -4}]),
    _g('winks', 2.0, false, [{'t': 0, 'expr': 'smug'}, {'t': 0.6, 'tilt': 8, 'turn': 0.35, 'lean': 2}, {'t': 2.0, 'tilt': 5, 'lean': 1}]),
    _g('looks at', 2.8, false, [{'t': 0, 'right': 12}, {'t': 0.6, 'right_hand': 'front', 'look_up': -0.5, 'turn': 0.4, 'lean': 2}, {'t': 1.3, 'lean': 6, 'expr': 'surprised', 'tilt': 4, 'right_y': 3}, {'t': 2.0, 'tilt': -3}, {'t': 2.8, 'lean': 4, 'tilt': 2}]),
    _g('puts', 2.6, false, [{'t': 0, 'right_hand': 'front', 'look_up': -0.5, 'turn': 0.4}, {'t': 0.8, 'right_hand': 'hip', 'lean': 5, 'look_up': -0.8, 'tilt': 6}, {'t': 1.3, 'right_hand': 'hip', 'right_y': -2}, {'t': 1.9, 'right_hand': 'none', 'right': 12, 'lean': 0, 'look_up': 0, 'tilt': 0, 'expr': 'smile'}, {'t': 2.6, 'lean': 0}]),
    _g('finds', 2.8, false, [{'t': 0, 'look_up': -0.6, 'lean': 10, 'crouch': 0.2, 'turn': 0.4}, {'t': 0.65, 'right_hand': 'floor', 'lean': 36, 'crouch': 1.2, 'look_up': -0.8, 'turn': 0.7}, {'t': 0.95, 'right_hand': 'floor', 'crouch': 1.2}, {'t': 1.6, 'right_hand': 'front', 'right_x': 2, 'right_y': 6, 'lean': -3, 'crouch': 0, 'look_up': -0.1, 'expr': 'surprised', 'mouth': 0.5, 'turn': 0.3}, {'t': 2.8, 'mouth': 0.1, 'expr': 'smile', 'right_y': 4, 'lean': 0}]),
    _g('takes', 2.2, false, [{'t': 0, 'right': 12, 'turn': 0.6}, {'t': 0.6, 'right': 74, 'lean': 8, 'shift': 3}, {'t': 0.8, 'right': 74}, {'t': 1.4, 'right_hand': 'front', 'lean': 0, 'look_up': -0.45, 'shift': 0}, {'t': 2.2, 'expr': 'smile', 'lean': 0}]),
    _g('grabs', 1.8, false, [{'t': 0, 'right': 14, 'turn': 0.6, 'lean': -3, 'crouch': 0.15}, {'t': 0.24, 'right': 84, 'lean': 17, 'crouch': 0.4, 'expr': 'angry', 'mouth': 0.4}, {'t': 0.38, 'right': 84}, {'t': 0.75, 'right_hand': 'chest', 'lean': -6, 'crouch': 0.15, 'mouth': 0.1}, {'t': 1.8, 'lean': -2, 'crouch': 0.05}]),
    _g('lifts', 2.2, false, [{'t': 0, 'right_hand': 'front', 'look_up': -0.3, 'crouch': 0.2}, {'t': 0.85, 'right_hand': 'none', 'right': 138, 'look_up': 0.6, 'lean': -4, 'crouch': 0, 'expr': 'smile'}, {'t': 1.4, 'right': 133}, {'t': 2.2, 'right': 136, 'lean': -3}]),
    _g('raises', 2.2, false, [{'t': 0, 'right_hand': 'front', 'look_up': -0.3, 'crouch': 0.2}, {'t': 0.85, 'right_hand': 'none', 'right': 138, 'look_up': 0.6, 'lean': -4, 'crouch': 0, 'expr': 'smile'}, {'t': 1.4, 'right': 133}, {'t': 2.2, 'right': 136, 'lean': -3}]),
    _g('drops', 2.2, false, [{'t': 0, 'right_hand': 'front', 'turn': 0.3}, {'t': 0.5, 'right_hand': 'front', 'expr': 'surprised'}, {'t': 0.72, 'right_y': 4, 'mouth': 0.6, 'lean': 6, 'look_up': -0.8, 'crouch': 0.35, 'left': 30}, {'t': 1.2, 'lean': 8, 'look_up': -0.9, 'crouch': 0.25}, {'t': 2.2, 'right_y': 0, 'mouth': 0.2, 'lean': 4, 'left': 12, 'expr': 'worried'}]),
    _g('shows', 2.6, false, [{'t': 0, 'right_hand': 'front'}, {'t': 0.6, 'right_hand': 'none', 'right': 66, 'turn': 0.5, 'expr': 'smile', 'mouth': 0.25, 'lean': 5}, {'t': 1.4, 'right': 60, 'lean': 3, 'mouth': 0.05}, {'t': 1.7, 'right': 68, 'lean': 6, 'mouth': 0.2}, {'t': 2.6, 'right': 62, 'lean': 3, 'mouth': 0}]),
    _g('clutches', 2.6, false, [{'t': 0, 'right': 15, 'left': 15}, {'t': 0.3, 'right_hand': 'head', 'left_hand': 'head', 'expr': 'surprised', 'mouth': 0.8, 'crouch': 0.3, 'lean': -3}, {'t': 1.0, 'lean': 6, 'tilt': 8, 'look_up': -0.4, 'mouth': 0.5}, {'t': 1.8, 'lean': -5, 'tilt': -8, 'mouth': 0.6}, {'t': 2.6, 'lean': 0, 'tilt': 0, 'crouch': 0.4, 'mouth': 0.3}]),
    _g('freezes', 2.0, false, [{'t': 0, 'right': 14, 'left': 14}, {'t': 0.16, 'right': 36, 'left': 44, 'expr': 'surprised', 'lean': -6, 'mouth': 0.45, 'crouch': 0.2}, {'t': 0.4, 'right': 34, 'left': 40, 'lean': -5}, {'t': 2.0, 'mouth': 0.35}]),
    _g('stares', 2.6, false, [{'t': 0, 'turn': 0.2}, {'t': 0.4, 'expr': 'surprised', 'turn': 0.5}, {'t': 1.5, 'lean': 8, 'turn': 0.65, 'look_up': -0.05, 'crouch': 0.08}, {'t': 2.6, 'lean': 9, 'tilt': 3}]),
    _g('knocks', 1.8, true, [{'t': 0, 'right_hand': 'front', 'right_x': 12, 'right_y': 11, 'turn': 0.8, 'lean': 4, 'shift': 8, 'look_up': 0.05}, {'t': 0.12, 'right_x': 18}, {'t': 0.27, 'right_x': 12}, {'t': 0.4, 'right_x': 18}, {'t': 0.55, 'right_x': 12}, {'t': 0.68, 'right_x': 18}, {'t': 0.85, 'right_x': 8, 'lean': 1}, {'t': 1.3, 'right_x': 7, 'lean': 6, 'tilt': 6}, {'t': 1.8, 'right_x': 12, 'lean': 2, 'tilt': 0}]),
    _g('pats', 1.4, true, [{'t': 0, 'right_hand': 'front', 'right_x': 12, 'right_y': 2, 'look_up': -0.4, 'turn': 0.6, 'lean': 5, 'expr': 'smile'}, {'t': 0.25, 'right_y': 6}, {'t': 0.5, 'right_y': 1}, {'t': 0.75, 'right_y': 5.5}, {'t': 1.0, 'right_y': 1}, {'t': 1.4, 'right_y': 2}]),
    _g('plays', 1.8, true, [{'t': 0, 'right': 40, 'left': 30, 'expr': 'smile', 'mouth': 0.4, 'jump': 0, 'turn': 0.3, 'shift': 0}, {'t': 0.3, 'crouch': 0.45, 'right': 20, 'left': 20}, {'t': 0.55, 'jump': 0.06, 'crouch': 0, 'right': 95, 'left': 70, 'mouth': 0.7, 'shift': 5}, {'t': 0.8, 'jump': 0, 'crouch': 0.4, 'right': 45, 'left': 40, 'shift': 8}, {'t': 1.2, 'crouch': 0.1, 'lean': -5, 'right': 30, 'left': 60, 'turn': -0.3}, {'t': 1.8, 'crouch': 0, 'lean': 0, 'right': 40, 'left': 30, 'shift': 0, 'turn': 0.3}]),
    _g('whispers', 3.0, false, [{'t': 0, 'turn': 0.5}, {'t': 0.5, 'lean': 14, 'turn': 0.8, 'right_hand': 'cheek', 'right_x': 3, 'right_y': -3, 'crouch': 0.12}, {'t': 0.8, 'mouth': 0.25}, {'t': 1.1, 'mouth': 0.08}, {'t': 1.5, 'mouth': 0.28, 'tilt': 3}, {'t': 1.9, 'mouth': 0.08}, {'t': 2.3, 'mouth': 0.25}, {'t': 3.0, 'mouth': 0.05, 'lean': 11}]),
    _g('reads', 3.4, false, [{'t': 0, 'right_hand': 'front', 'left_hand': 'front', 'look_up': -0.6, 'right_x': -1, 'left_x': 1}, {'t': 1.0, 'turn': -0.18, 'tilt': 2}, {'t': 2.0, 'turn': 0.2, 'mouth': 0.15, 'tilt': -2}, {'t': 2.4, 'turn': -0.15}, {'t': 3.4, 'turn': 0.15, 'expr': 'surprised', 'look_up': -0.5, 'mouth': 0}]),
    _g('writes', 1.2, true, [{'t': 0, 'right_hand': 'clasp', 'left_hand': 'front', 'look_up': -0.75, 'right_x': -4, 'left_x': 3, 'right_y': 1, 'lean': 2}, {'t': 0.15, 'right_y': 2}, {'t': 0.3, 'right_y': 0.5, 'right_x': -2}, {'t': 0.45, 'right_y': 2}, {'t': 0.6, 'right_y': 0.5, 'right_x': 0}, {'t': 0.75, 'right_y': 2}, {'t': 0.95, 'right_x': 2, 'right_y': 0.5}, {'t': 1.2, 'right_x': -4, 'right_y': 1}]),
    _g('sweeps', 1.5, true, [{'t': 0, 'right_hand': 'front', 'left_hand': 'chest', 'right_x': 2, 'right_y': -10, 'left_x': 3, 'left_y': -3, 'lean': 20, 'look_up': -0.5, 'turn': 0.6, 'crouch': 0.3}, {'t': 0.65, 'right_x': 12, 'right_y': -8, 'lean': 24, 'crouch': 0.35}, {'t': 0.85, 'right_x': 12, 'right_y': -6}, {'t': 1.5, 'right_x': 2, 'right_y': -10, 'lean': 20, 'crouch': 0.3}]),
    _g('stirs', 1.6, true, [{'t': 0, 'right_hand': 'front', 'right_x': 6, 'right_y': 4, 'look_up': -0.45, 'lean': 7, 'turn': 0.6, 'left_hand': 'hip'}, {'t': 0.4, 'right_x': 10, 'right_y': 2}, {'t': 0.8, 'right_x': 14, 'right_y': 4, 'tilt': 2}, {'t': 1.2, 'right_x': 10, 'right_y': 6}, {'t': 1.6, 'right_x': 6, 'right_y': 4, 'tilt': 0}]),
    _g('cooks', 1.6, true, [{'t': 0, 'right_hand': 'front', 'right_x': 6, 'right_y': 4, 'look_up': -0.45, 'lean': 7, 'turn': 0.6, 'left_hand': 'hip'}, {'t': 0.4, 'right_x': 10, 'right_y': 2}, {'t': 0.8, 'right_x': 14, 'right_y': 4, 'tilt': 2}, {'t': 1.2, 'right_x': 10, 'right_y': 6}, {'t': 1.6, 'right_x': 6, 'right_y': 4, 'tilt': 0}]),
    _g('digs', 1.9, true, [{'t': 0, 'right_hand': 'front', 'left_hand': 'chest', 'right_x': 5, 'right_y': -8, 'left_x': 6, 'left_y': 6, 'lean': 6, 'turn': 0.7, 'crouch': 0.15, 'look_up': -0.4}, {'t': 0.45, 'right_x': 10, 'right_y': -16, 'left_x': 12, 'left_y': -3, 'lean': 26, 'crouch': 0.6}, {'t': 0.75, 'lean': 28, 'crouch': 0.7}, {'t': 1.25, 'right_x': 14, 'right_y': -3, 'left_x': 8, 'left_y': -4, 'lean': 6, 'crouch': 0.25, 'mouth': 0.2}, {'t': 1.9, 'right_x': 5, 'right_y': -8, 'left_x': 6, 'left_y': 6, 'lean': 6, 'crouch': 0.15, 'mouth': 0}]),
    _g('counts', 1.2, true, [{'t': 0, 'right_hand': 'front', 'left_hand': 'front', 'right_x': -5, 'left_x': 2, 'look_up': -0.6, 'mouth': 0.2}, {'t': 0.3, 'right_y': 2.5, 'mouth': 0.05}, {'t': 0.6, 'right_y': 0, 'right_x': -3, 'mouth': 0.2}, {'t': 0.9, 'right_y': 2.5, 'mouth': 0.05}, {'t': 1.2, 'right_y': 0, 'right_x': -5, 'mouth': 0.2}]),
    _g('listens', 2.8, false, [{'t': 0, 'right': 10}, {'t': 0.6, 'right_hand': 'ear', 'lean': 9, 'turn': 0.5, 'expr': 'surprised', 'tilt': 8}, {'t': 1.7, 'lean': 11, 'tilt': 10, 'eyes': 0.4}, {'t': 2.8, 'lean': 10, 'eyes': 0}]),
    _g('hears', 2.4, false, [{'t': 0, 'turn': 0}, {'t': 0.25, 'turn': 0.7, 'expr': 'surprised', 'lean': -3}, {'t': 0.8, 'right_hand': 'ear', 'lean': 6, 'tilt': 6}, {'t': 2.4, 'lean': 7, 'tilt': 8}]),
    _g('steps back', 2.2, false, [{'t': 0, 'lean': 0, 'shift': 0, 'turn': 0.5}, {'t': 0.2, 'lean': -8, 'expr': 'worried', 'mouth': 0.4, 'crouch': 0.15}, {'t': 0.55, 'shift': -13, 'right_hand': 'chest', 'left': 34}, {'t': 1.0, 'shift': -26, 'lean': -6}, {'t': 1.4, 'shift': -28, 'crouch': 0.12}, {'t': 2.2, 'lean': -4, 'mouth': 0.2}]),
    _g('jumps back', 1.8, false, [{'t': 0, 'lean': 0, 'shift': 0, 'turn': 0.5}, {'t': 0.2, 'crouch': 0.35, 'expr': 'surprised', 'mouth': 0.7}, {'t': 0.46, 'jump': 0.1, 'shift': -14, 'lean': -9, 'crouch': 0, 'right': 62, 'left': 74}, {'t': 0.76, 'jump': 0, 'shift': -28, 'crouch': 0.6, 'lean': -10}, {'t': 1.15, 'crouch': 0.25, 'right_hand': 'chest', 'left': 30, 'expr': 'worried', 'lean': -6}, {'t': 1.8, 'crouch': 0.2, 'mouth': 0.3}]),
    _g('covers mouth', 2.4, false, [{'t': 0, 'expr': 'surprised'}, {'t': 0.3, 'right_hand': 'mouth', 'left_hand': 'mouth', 'look_up': 0.05, 'lean': -3}, {'t': 1.2, 'turn': 0.4, 'tilt': 3}, {'t': 2.4, 'turn': 0.2, 'lean': -1}]),
    _g('opens door', 2.4, false, [{'t': 0, 'right': 12, 'turn': 0.7}, {'t': 0.5, 'right_hand': 'front', 'right_x': 16, 'right_y': -1, 'lean': 8, 'shift': 7}, {'t': 0.8, 'right_x': 16, 'right_y': -2}, {'t': 1.4, 'right_x': 5, 'right_y': 0, 'lean': -5, 'shift': -4}, {'t': 2.4, 'right_hand': 'none', 'right': 16, 'lean': 2, 'look_up': 0.1, 'expr': 'surprised'}]),
    _g('combs', 2.4, true, [{'t': 0, 'right_hand': 'head', 'left_hand': 'cheek', 'right_x': 2, 'tilt': -7, 'turn': -0.2, 'expr': 'smile'}, {'t': 0.8, 'right_x': 7, 'right_y': -15}, {'t': 1.1, 'right_x': 10, 'right_y': -13, 'tilt': -9}, {'t': 1.5, 'right_x': 2, 'right_y': 0, 'tilt': -7}, {'t': 2.1, 'right_x': 7, 'right_y': -15}, {'t': 2.4, 'right_x': 2, 'right_y': 0}]),
    _g('holds lamp', 2.8, false, [{'t': 0, 'right_hand': 'front', 'look_up': -0.3, 'turn': 0.2}, {'t': 1.0, 'right_y': 3, 'tilt': 3, 'look_up': 0}, {'t': 2.8, 'right_y': 0, 'tilt': -2}]),
    // from behind (drawn apart), then to us
    _g('turns around', 2.8, false, [{'t': 0, 'turn': 0.95}, {'t': 0.5, 'turn': 0.8, 'lean': 2}, {'t': 1.0, 'turn': 0, 'expr': 'surprised', 'lean': 0}, {'t': 2.8, 'tilt': 3}]),
    _g('sits', 2.8, false, [{'t': 0, 'lean': 0}, {'t': 2.8, 'lean': 0}]),
    _g('waves', 1.4, true, [{'t': 0, 'turn': 0.25, 'right': 138, 'expr': 'smile', 'mouth': 0.25, 'lean': -2, 'tilt': 4}, {'t': 0.35, 'right': 158, 'lean': 1}, {'t': 0.7, 'right': 136, 'tilt': 2}, {'t': 1.05, 'right': 157, 'lean': 1}, {'t': 1.4, 'right': 138, 'lean': -2, 'tilt': 4}]),
    _g('claps', 0.6, true, [{'t': 0, 'right_hand': 'clasp', 'left_hand': 'clasp', 'mouth': 0.4, 'expr': 'smile', 'crouch': 0.08}, {'t': 0.3, 'right_x': 8, 'left_x': -8, 'right_y': 1, 'left_y': 1, 'crouch': 0}, {'t': 0.6, 'right_x': 0, 'left_x': 0, 'right_y': 0, 'left_y': 0, 'crouch': 0.08}]),
    _g('shrugs', 2.0, false, [{'t': 0, 'right': 10, 'left': 10}, {'t': 0.4, 'right_hand': 'front', 'left_hand': 'front', 'right_x': 7, 'left_x': -7, 'right_y': 4, 'left_y': 4, 'expr': 'confused', 'tilt': 8, 'look_up': 0.1, 'mouth': 0.2}, {'t': 1.2, 'right_y': 3, 'left_y': 3, 'tilt': 9}, {'t': 1.7, 'right_hand': 'none', 'left_hand': 'none', 'right': 10, 'left': 10, 'tilt': 0, 'mouth': 0}, {'t': 2.0, 'tilt': 0}]),
  ])
    g.name: g
};

final _aside = _g('aside', 1, false, [{'t': 0, 'lean': 0}, {'t': 1, 'lean': 0}]);

Aff _v(double z, double cx, double cy) => Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy);
double _h(CharLook lk) => lk.body == 'bala' ? 215.0 : lk.body == 'malli' ? 205.0 : 250.0;

/// Someone standing in a scene: a person, a creature, or the crow on a post.
void _one(Cx c, GoldenCharacter ch, double x, double gy, double dirn, double t,
    {double mouth = 0, String? expr, int seed = 1, Map<int, double>? arm, double lookY = 0.05, double turn = 0.95, double k = 1, String place = ''}) {
  if (ch.kind == 'crow') {
    // he listens from the top of a stone post, at their eye level
    final top = gy - 128;
    final post = ui.Rect.fromLTRB(x - 24, top, x + 24, gy + 6);
    c.cv.save();
    c.cv.transform(c.ctm.m4());
    final wood = place == 'forest' || place.startsWith('tree') || place.startsWith('kitchen') || place.startsWith('bedroom');
    final a = inAir(wood ? const C3(0.5, 0.35, 0.22) : const C3(0.62, 0.59, 0.55)), b = inAir(wood ? const C3(0.25, 0.16, 0.1) : const C3(0.34, 0.32, 0.3));
    c.cv.drawRect(post, ui.Paint()..shader = ui.Gradient.linear(post.centerLeft, post.centerRight, [col(a.r, a.g, a.b), col(b.r, b.g, b.b)]));
    for (var i = 0; i < 9; i++) {
      // bark, or the marks of the chisel
      final lx = post.left + 3 + i * 5.3;
      c.cv.drawLine(ui.Offset(lx, top + 4 + (i * 37) % 30), ui.Offset(lx + (i.isEven ? 2 : -2), top + 50 + (i * 53) % 70),
          ui.Paint()..strokeWidth = 1.2..color = col(b.r * 0.7, b.g * 0.7, b.b * 0.7, 0.5));
    }
    c.cv.drawRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTRB(x - 30, top - 8, x + 30, top + 4), const ui.Radius.circular(4)), ui.Paint()..color = col(a.r * 1.12, a.g * 1.12, a.b * 1.12));
    c.cv.restore();
    crow(c, x - dirn * 6, top - 20, 108, t, mouth: mouth, blink: blinkAt(t, seed), look: dirn);
    return;
  }
  person(c, ch.look.body, x, gy, _h(ch.look) * k,
      charLook: ch.look, t: t + seed * 0.7, mouth: mouth, blink: blinkAt(t, seed), expr: expr ?? ch.expr,
      turn: turn * dirn, look: (0.62 * dirn, lookY), arm: arm, stick: false);
}

bool paint6(ui.Canvas cv, Planned s, double t, PlaceImages pl, CastBook? cast) {
  if (!scenes6Kinds.contains(s.kind)) return false;
  final ex = s.ex, m = mouthAt(s, t), p = (t / s.d).clamp(0.0, 1.0);
  final place = (ex['place'] as String?) ?? 'square', shop = place == 'shop';
  final names = [for (final n in (ex['who'] as List?) ?? const []) '$n'];
  final who = [for (final n in names) if (cast?.byName(n) case final ch? when ch.kind != 'voice') ch];
  // in the shop everyone is behind the counter: nearer and bigger
  // beside the well, not on top of it
  final mid = place == 'village_night' ? 812.0 : place == 'shop' ? 540.0 : 640.0; // or behind the shop's account book
  final gy = shop ? 700.0 : 660.0, k = shop ? 1.5 : 1.0;
  switch (s.kind) {
    case 'talk':
      final speaker = s.shot.speaker;
      final gap = 82.0 * k;
      // the camera sits a little nearer the one who speaks, and drifts in
      final spX = who.isNotEmpty && who.first.name == speaker ? -1.0 : 1.0;
      final tall = [for (final w in who) w.kind == 'crow' ? 175.0 : _h(w.look) * (w.look.creature?.size ?? 1)].fold(150.0, math.max) * k;
      final z = (shop ? 1.72 : 2.75) + 0.12 * p, cx = mid + spX * 14, cy = math.min(gy - tall * 0.66, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, cx, cy);
      final c = Cx(cv, _v(z, cx, cy));
      for (var i = 0; i < who.length && i < 2; i++) {
        final dirn = i == 0 ? 1.0 : -1.0, talking = who[i].name == speaker;
        final beat = talking ? math.min(1.0, m * 1.6) : 0.0;
        final other = who.length > 1 ? who[1 - i] : who[i];
        final dy = (_h(who[i].look) - _h(other.look)) / 260; // look up at a grown-up, down at a child
        _one(c, who[i], place: place, mid - dirn * gap, gy, dirn, t,
            seed: i + 2,
            mouth: talking ? m : 0,
            lookY: dy.clamp(-0.3, 0.3),
            expr: talking ? ex['expr'] as String? : ex['hears'] as String?,
            k: k,
            // the hands speak too: the near one opens on the loud words
            arm: talking
                ? {1: 0.3 + (i == 0 ? 0.75 : 0.2) * beat + 0.12 * math.sin(t * 2.3), -1: 0.3 + (i == 0 ? 0.2 : 0.75) * beat + 0.1 * math.sin(t * 1.9)}
                : const {1: 0.18, -1: 0.18});
      }
      if (shop) shopCounter(c);
      return true;
    case 'act':
      final acts = [for (final a in (ex['acts'] as List?) ?? const []) '$a'];
      final n = who.length, gap = (n > 3 ? 105.0 : n == 2 ? 146.0 : 128.0) * k;
      final z = (shop ? 1.5 : const [2.1, 2.1, 2.05, 1.8, 1.6][math.min(n, 4)]) + 0.06 * p, cy = math.min(gy - 122 * k, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, mid, cy);
      final c = Cx(cv, _v(z, mid, cy));
      if (ex['seat'] is String) {
        c.save();
        c.translate(mid, gy - 6);
        stageThing(c, '${ex['seat']}', 160 * k, t, 0);
        c.restore();
      }
      for (var i = 0; i < n; i++) {
        final x = mid + (i - (n - 1) / 2) * gap;
        // "yawns>stretches" = one after the other
        final list = [for (final a in (i < acts.length ? acts[i] : '').split('>')) builtInGestures[a] ?? gestureBook[a]].whereType<GestureDef>().toList();
        if (list.isEmpty || who[i].kind == 'crow') {
          _one(c, who[i], place: place, x, gy, i < n / 2 ? 1 : -1, t, seed: i + 1, turn: n > 1 ? 0.6 : 0, k: k,
              arm: acts.length > i && acts[i] == 'jumps' ? {1: 2.6, -1: 2.6} : null);
          continue;
        }
        if (list.any((g) => g.name == 'sits')) {
          // down on bent knees first, then he sits
          if (t < 0.6 && who[i].look.creature == null) {
            final q = ease(t / 0.6), h = _h(who[i].look) * k;
            posed(crouch: 1.5 * q, bend: (i < n / 2 ? 0.3 : -0.3) * math.sin(q * 2.4), pitch: 0.4 * q,
                () => person(c, who[i].look.body, x, gy, h, charLook: who[i].look, t: t, blink: 0, stick: false, turn: i < n / 2 ? 0.4 : -0.4, arm: {1: 0.2 + 0.5 * q, -1: 0.2 + 0.5 * q}));
            continue;
          }
          final seat = ex['seat'] as String?;
          final settle = who[i].look.creature == null ? 5.0 * k * (1 - ease(((t - 0.6) / 0.3).clamp(0.0, 1.0))) : 0.0;
          personSit(c, who[i].look.body, x, gy - settle - (seat == null ? 0 : 78 * k * ease(((t - 0.45) / 0.3).clamp(0.0, 1.0))), _h(who[i].look) * k, t: t, blink: blinkAt(t, i + 1), mouth: s.shot.speaker == who[i].name ? m : 0, look: (i < n / 2 ? 0.4 : -0.4, 0), charLook: who[i].look);
          continue;
        }
        if (list.first.name == 'turns around' && who[i].look.creature == null) {
          // his back, then his side, then the face: the body goes round in one move
          final h = _h(who[i].look) * k, go = ease(((t - 0.5) / 1.3).clamp(0.0, 1.0)), a = pi * (1 - go); // pi = back, 0 = front
          final lift = 0.02 * h * math.sin(go * pi * 4).abs() * (go > 0 && go < 1 ? 1 : 0); // small steps on the spot
          final wide = a > 2.05 || a < 1.05 ? 0.62 + 0.38 * math.cos(a).abs() : 1.0;
          c.save();
          c.translate(x, 0);
          c.scale(wide, 1);
          c.translate(-x, 0);
          if (a > 2.05) {
            personBack(c, who[i].look.body, x, gy - lift, h, t: t, charLook: who[i].look);
          } else if (a >= 1.05) {
            personSide(c, who[i].look.body, x, gy, h, t: t, phase: 0.06 * math.sin(go * pi * 4), toGo: 0.12 * h * math.sin(go * pi * 2).abs(), dirn: 1, charLook: who[i].look, blink: blinkAt(t, i + 1));
          } else {
            paintGesture(c, who[i].look, _aside, x, gy - lift, h, 5, talk: s.shot.speaker == who[i].name ? m : 0, seed: i + 1, turn: 0, after: _aside, face: math.min(0.95, a), time: t);
          }
          c.restore();
          continue;
        }
        final dirn = n > 1 && i >= n / 2 ? -1.0 : 1.0, main = dirn.toInt(); // everyone acts towards the others
        final part = s.d / list.length, j = math.min(list.length - 1, (t / part).floor());
        paintGesture(c, who[i].look, list[j], x, gy, _h(who[i].look) * k, t - j * part,
            talk: s.shot.speaker == who[i].name ? m : 0, seed: i + 1, dirn: dirn, after: j > 0 ? list[j - 1] : null, turn: n > 1 ? 0.35 : 0, empty: ex['holder'] != who[i].name || list[j].name.contains('door') || list[j].name == 'reads' && '${ex['thing']}'.contains('book'), alone: n == 1);
        final thing = ex['thing'] as String?;
        if (thing != null && !(list[j].name == 'reads' && thing.contains('book')) && ex['holder'] == who[i].name) {
          // the thing is really in the hand; when dropped it falls and stays on the ground
          final u = _h(who[i].look) * k / 100, name = list[j].name, tt = t - j * part;
          final (hx, hy) = name == 'puts' && tt > 1.15 ? (0.0, -999.0) : (name == 'finds' || name == 'picks') && tt < 0.8 ? (0.0, -999.0) : handPos[main] ?? (x + 20 * u, gy - 45 * u);
          if (name == 'throws' && tt > 0.86) {
            // it leaves the open hand, exactly from where the hand is, flies in a
            // curve, then rolls to a stop
            paintGesture(Cx(ui.Canvas(ui.PictureRecorder())), who[i].look, list[j], x, gy, _h(who[i].look) * k, 0.86, seed: i + 1, dirn: dirn, turn: n > 1 ? 0.35 : 0, empty: false);
            final (sx, sy) = handPos[main]!;
            final q = tt - 0.86, land = 0.6, fly = math.min(q, land), roll = q > land ? 26 * (1 - math.exp(-(q - land) * 4)) : 0.0;
            final vy = (gy - 5 * u - sy) / land - 0.5 * 900 * k * land;
            c.save();
            c.translate(sx + main * (260 * k * fly + roll), sy + vy * fly + 450 * k * fly * fly);
            c.rotate(main * (9 * fly + roll * 0.06));
            handedThing(c, thing, 0, 0, _h(who[i].look) * k * 0.32, 0);
            c.restore();
            continue;
          }
          final fall = name == 'drops' ? math.max(0.0, tt - 0.55) : 0.0;
          if (name == 'unfolds' || name == 'reads') {
            // held open in both hands
            final (lx, ly) = handPos[-main] ?? (hx - 30 * u, hy);
            final px = (hx + lx) / 2, py = (hy + ly) / 2 - 3 * u;
            if (ex['shine'] != null) glow(c, px, py, 62 * k, const C3(1, 0.85, 0.4), 0.85 * ease((t / 1.6).clamp(0.0, 1.0)));
            // paper reaches from hand to hand
            handedThing(c, thing, px, py, math.max(_h(who[i].look) * k * 0.42, const {'letter', 'paper', 'note', 'receipt'}.contains(thing) ? (hx - lx).abs() / 0.58 : 0), 0);
            if (ex['shine'] != null) glow(c, px, py, 46 * k, const C3(1, 0.86, 0.4), 0.7 * ease((t / 1.6).clamp(0.0, 1.0)));
          } else if (name == 'holds shaking') {
            // between both hands, rattling
            final (lx, ly) = handPos[-main] ?? (hx - 30 * u, hy);
            handedThing(c, thing, (hx + lx) / 2 + 1.2 * u * math.sin(t * 47), (hy + ly) / 2 - 2 * u + 1.4 * u * math.sin(t * 39), _h(who[i].look) * k * 0.42, 0);
          } else if (hy > -900) {
            handedThing(c, thing, hx + 1.5 * u, math.min(hy + 500 * fall * fall, gy - 4 * u), _h(who[i].look) * k * 0.32, 0);
          }
        }
      }
      if (shop) shopCounter(c);
      return true;
    case 'eat':
      final thing = (ex['thing'] as String?) ?? 'murukku';
      final n = who.length, z = (shop ? 1.72 : n > 1 ? 2.6 : 3.5) + 0.14 * p;
      final tall = [for (final w in who) _h(w.look)].fold(150.0, math.max) * k, cy = math.min(gy - tall * (n > 1 ? 0.66 : 0.63), 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, mid, cy);
      final c = Cx(cv, _v(z, mid, cy));
      // the two bites, closer together when the shot is short
      final pace = math.min(1.0, s.d / 4.8), at = [1.15 * pace, 3.15 * pace];
      double go(double a, double b, double v) => ease(((v - a) / (b - a)).clamp(0.0, 1.0));
      for (var i = 0; i < n; i++) {
        final ch = who[i], lk = ch.look, h = _h(lk) * k, u = h / 100, x = mid + (i - (n - 1) / 2) * 150.0 * k;
        final face = n == 1 ? 0.35 : i == 0 ? 0.8 : -0.8, tt = t - i * 0.3;
        var up = 0.0, open = 0.0, tug = 0.0, dip = 0.0, chew = 0.0, since = 99.0;
        var bites = 0;
        for (final b in at) {
          up = math.max(up, go(b - 0.62, b - 0.14, tt) * (1 - go(b + 0.2, b + 0.72, tt)));
          // the mouth opens as the food arrives, waits, then shuts on it
          open = math.max(open, go(b - 0.34, b - 0.1, tt) * (1 - go(b - 0.05, b + 0.06, tt)));
          dip = math.max(dip, go(b - 0.32, b, tt) * (1 - go(b + 0.12, b + 0.34, tt)));
          tug = math.max(tug, go(b + 0.04, b + 0.15, tt) * (1 - go(b + 0.2, b + 0.5, tt)));
          if (tt > b + 0.1) {
            bites++;
            since = tt - b;
          }
        }
        if (bites > 0) chew = go(0.16, 0.36, since) * (1 - go(1.35, 1.7, since)) * (1 - open);
        final swallow = go(1.5, 1.62, since) * (1 - go(1.66, 1.85, since));
        final savour = bites > 0 ? go(0.3, 0.6, since) * (1 - go(1.0, 1.25, since)) : 0.0;
        // the whole body goes with it: down to the bite, back with the tug, a nod for each chew
        final side = face < 0 ? -1.0 : 1.0;
        final lean = side * (0.045 * dip - 0.05 * tug) + 0.012 * chew * math.sin(tt * 11);
        final bob = (1.3 * dip - 0.8 * tug + 0.35 * chew * math.sin(tt * 22) + 0.5 * swallow) * u;
        c.save();
        c.translate(x, gy);
        c.rotate(lean);
        c.translate(-x, -gy + bob);
        chewing = chew;
        chewBeat = tt * 11;
        // eyes: on the food as it comes, half shut while it tastes good
        final watch = math.max(up * (1 - tug), 1 - go(0.0, 0.5, tt));
        person(c, lk.body, x, gy, h,
            charLook: lk, t: t, stick: false,
            blink: savour > 0.75 ? 1 : math.max(blinkAt(t, i + 1), 0.34 * chew),
            mouth: open > 0.05 ? 0.12 + 0.8 * open : 0,
            expr: ch.expr == 'angry' || ch.expr == 'worried' ? ch.expr : 'smile',
            turn: face, look: (0.55 * side * watch, 0.75 * watch * (1 - 0.6 * up)), arm: const {1: double.nan, -1: 0.15});
        chewing = 0;
        final (sx, sy) = shoulderPos[1] ?? (x + 11 * u, gy - 60 * u);
        final hr = 14 * u * (lk.body == 'bala' ? 1.06 : 1.0);
        final mouthX = x + face * hr * 0.2, mouthY = gy - 77 * u + math.sin(t * 2.2) * 0.6 * u + hr * 0.52;
        final size = h * 0.42, rad = size * 0.16;
        // each bite goes deeper, so the hand comes further in
        final edge = rad * (0.78 - 0.5 * math.min(bites, 1));
        final fx0 = sx + 1.5 * u, fy0 = sy + 13.5 * u + 0.5 * math.sin(t * 2.2) * u;
        final fx1 = mouthX + edge + 2.4 * u * tug, fy1 = mouthY + 0.6 * u + 2.2 * u * tug;
        // up in a curve: out from the chest, then in to the mouth
        final fx = fx0 + (fx1 - fx0) * up + 3.5 * u * math.sin(up * math.pi), fy = fy0 + (fy1 - fy0) * up;
        final hx = fx + rad * 0.72, hy = fy + rad * 0.98;
        final biped = lk.creature == null || lk.creature!.plan == 'biped';
        // the hand is behind the food, the thumb in front of it
        if (biped) bentArm(c, lk, 1, (sx + (7.5 + 1.5 * up) * u, sy + (15 - 1.5 * up) * u), (hx, hy), u);
        cv.save();
        cv.transform(c.ctm.m4());
        final o = ui.Offset(fx, fy);
        cv.drawCircle(o + ui.Offset(0.8 * u, 1.3 * u), rad * 0.95, ui.Paint()
          ..color = ui.Color.fromRGBO(40, 14, 8, 0.28 * (0.4 + 0.6 * up))
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 1.6 * u));
        cv.saveLayer(ui.Rect.fromCircle(center: o, radius: size), ui.Paint());
        handedThing(Cx(cv), thing, fx, fy + 4, size, 0);
        final bite = ui.Paint()..blendMode = ui.BlendMode.clear;
        for (var b = 0; b < bites; b++) {
          // a round mouthful with the marks of the teeth along it
          final bx = fx - rad * (1.12 - b * 0.55), br = rad * (0.62 + b * 0.12);
          cv.drawCircle(ui.Offset(bx, fy), br, bite);
          for (var q = -3; q <= 3; q++) {
            final a = q * 0.34;
            cv.drawCircle(ui.Offset(bx + math.cos(a) * br, fy + math.sin(a) * br), rad * 0.115, bite);
          }
        }
        cv.restore();
        cv.restore();
        if (biped) {
          final sk = inAir(lk.skin);
          taper(c, hx + 0.4 * u, hy - 0.4 * u, fx + rad * 0.34, fy + rad * 0.5, 2.3 * u, 1.7 * u, sk);
          ell(c, fx + rad * 0.36, fy + rad * 0.52, 0.5 * u, 0.42 * u);
          c.setRgba(1, 0.86, 0.78, 0.6);
          c.fill();
        }
        // the upper teeth and lip come down over the food
        final hold = math.max(0.0, dip - open) * (1 - go(0.3, 0.8, tug));
        if (hold > 0.05 && biped) {
          c.setRgba(0.93, 0.89, 0.8, hold);
          for (var q = 0; q < 4; q++) {
            ell(c, mouthX + (0.5 + (q - 1.5) * 0.9) * u, mouthY - 0.4 * u, 0.48 * u, 0.62 * u);
            c.fill();
          }
          c.setLineWidth(1.15 * u);
          c.setLineCap(ui.StrokeCap.round);
          c.setRgba(0.6, 0.27, 0.22, hold);
          c.moveTo(mouthX - 3.4 * u, mouthY - 0.5 * u);
          c.curveTo(mouthX - 1.6 * u, mouthY - 1.7 * u, mouthX + 1.6 * u, mouthY - 1.7 * u, mouthX + 3.4 * u, mouthY - 0.5 * u);
          c.stroke();
        }
        // crumbs: they jump out with the crack, fall and tumble; two stay on the chin
        for (final b in at) {
          final q = tt - b - 0.05;
          if (q > 0 && q < 0.95) {
            for (var r = 0; r < 12; r++) {
              final a = math.sin(r * 12.9) * 43758.5, v = a - a.floorToDouble(), w = math.sin(r * 4.7) * 0.5 + 0.5;
              final px = mouthX + 2 * u + (v - 0.4) * 17 * u * q, py = mouthY + 1.5 * u + (-9 * w * q + 42 * q * q) * u;
              rgb(c, r.isEven ? const C3(0.9, 0.64, 0.28) : const C3(0.66, 0.38, 0.12), 1 - go(0.7, 0.95, q));
              c.save();
              c.translate(px, py);
              c.rotate(q * 9 + r);
              ell(c, 0, 0, (0.28 + 0.4 * v) * u, (0.2 + 0.24 * w) * u);
              c.fill();
              c.restore();
            }
          }
        }
        if (bites > 0) {
          for (final (dx, dy) in const [(2.6, 2.4), (-1.9, 2.9)]) {
            rgb(c, const C3(0.9, 0.64, 0.28));
            ell(c, mouthX + dx * u, mouthY + dy * u, 0.36 * u, 0.28 * u);
            c.fill();
          }
        }
        c.restore();
      }
      if (shop) shopCounter(c);
      return true;
    case 'embrace':
      // two people of about the same size hold each other, eyes closed, rocking a little
      if (who.length < 2) return true;
      final come = ease((t / 0.7).clamp(0.0, 1.0)), rock = 0.03 * math.sin(t * 1.8) * come;
      final tall2 = math.max(_h(who[0].look), _h(who[1].look)) * k, zz = (shop ? 1.72 : 2.35) + 0.16 * p, cyy = math.min(gy - tall2 * 0.62, 719 - 360 / zz);
      drawPlace(cv, pl.get(place, false), zz, mid, cyy);
      final cc = Cx(cv, _v(zz, mid, cyy));
      final sh = <int, (double, double)>{};
      (double, double) turned((double, double) q, double x, double a) {
        final dx = q.$1 - x, dy = q.$2 - gy;
        return (x + dx * math.cos(a) - dy * math.sin(a), gy + dx * math.sin(a) + dy * math.cos(a));
      }
      void one(int i) {
        final dirn = i == 0 ? 1.0 : -1.0, h = _h(who[i].look) * k, x = mid - dirn * (70 - 34 * come) * k, a = dirn * 0.1 * come + rock;
        cc.save();
        cc.translate(x, gy);
        cc.rotate(a);
        cc.translate(-x, -gy);
        person(cc, who[i].look.body, x, gy, h,
            charLook: who[i].look, t: t, blink: come > 0.8 ? 1 : 0, expr: 'smile', turn: 0.8 * dirn, stick: false,
            arm: {i == 0 ? 1 : -1: double.nan, i == 0 ? -1 : 1: 0.06});
        cc.restore();
        sh[i] = turned(shoulderPos[i == 0 ? 1 : -1] ?? (x, gy - h * 0.6), x, a);
      }
      void arm(int i) {
        // round the other one's back
        final dirn = i == 0 ? 1.0 : -1.0, h = _h(who[i].look) * k, u = h / 100, s0 = sh[i]!;
        final reach = (s0.$1 + dirn * (12 + 11 * come) * u, s0.$2 + (12 - 2 * come + (i == 0 ? 0 : 6)) * u);
        shoulderPos[i == 0 ? 1 : -1] = s0;
        bentArm(cc, who[i].look, i == 0 ? 1 : -1, (s0.$1 + dirn * 8 * u, s0.$2 + 15 * u), reach, u);
      }
      one(1);
      arm(1);
      one(0);
      arm(0);
      if (come > 0.9) glow(cc, mid, gy - tall2 * 0.6, 170, const C3(1, 0.8, 0.5), 0.16);
      if (shop) shopCounter(cc);
      return true;
    case 'pull':
      // one drags the other along: by the hand, the ear, or a stretched cloth
      if (who.length < 2) return true;
      final by = (ex['by'] as String?) ?? 'hand', crowPulls = who[0].kind == 'crow';
      final z = shop ? 1.35 : 1.8, camX = mid + 26 * p, cy = math.min(gy - 118 * k, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, camX, cy);
      final c = Cx(cv, _v(z, camX, cy));
      final hB = _h(who[1].look) * k, uB = hB / 100;
      // in tugs: a heave, then a breath
      final tug = p * 5, step = (tug.floor() + ease(((tug - tug.floor()) * 1.7).clamp(0.0, 1.0))) / 5, heave = math.sin(((tug - tug.floor()) * 1.7).clamp(0.0, 1.0) * pi);
      final bx = mid - 250 * k + 235 * k * step;
      // the one who is pulled: heels in the ground, leaning back from it
      // (or head first, when it is the ear)
      final back = by == 'ear' && !crowPulls ? 0.2 + 0.05 * heave : -(0.13 + 0.05 * heave);
      c.save();
      c.translate(bx, gy);
      c.rotate(back);
      c.translate(-bx, -gy);
      person(c, who[1].look.body, bx, gy, hB,
          charLook: who[1].look, t: t, blink: blinkAt(t, 3), stick: false, turn: 0.7, look: (0.6, 0.1),
          mouth: 0.25 + 0.4 * heave, expr: 'surprised', arm: {1: by == 'hand' || by == 'arm' ? double.nan : 1.3 + 0.2 * math.sin(t * 9), -1: 1.0 - 0.3 * math.sin(t * 9)});
      c.restore();
      (double, double) lean(double dx, double dy) => (bx + dx * math.cos(back) - dy * math.sin(back), gy + dx * math.sin(back) + dy * math.cos(back));
      final hold = switch (by) { 'ear' => lean(13 * uB, -80 * uB), 'collar' => lean(5 * uB, -64 * uB), _ => lean(9 * uB, -61 * uB) };
      final uP = _h(who[0].look) * k / 100;
      final ax = crowPulls ? bx + 44 * k + 8 * heave : by == 'ear' ? hold.$1 + 13 * uP : by == 'collar' ? hold.$1 + 20 * uP : bx + (by == 'towel' ? 106 : 88) * k + 8 * heave;
      for (var i = 0; i < 5; i++) {
        // dust under the sliding heels
        final q = (t * 1.6 + i / 5) % 1, dust = inAir(const C3(0.85, 0.74, 0.58));
        c.setRgba(dust.r, dust.g, dust.b, 0.4 * (1 - q));
        ell(c, bx - 10 - 46 * q - i * 4, gy - 2 - 14 * q, 5 + 15 * q, 3 + 9 * q);
        c.fill();
      }
      if (crowPulls) {
        // he hangs in the air with the collar in his claws
        crow(c, ax + 14, hold.$2 - 40 * k - 8 * heave, 118, t, flap: math.sin(t * 26) * 0.9, look: 1, blink: blinkAt(t, 1));
        c.setRgba(who[1].look.sleeve.r, who[1].look.sleeve.g, who[1].look.sleeve.b);
        c.newPath();
        c.moveTo(hold.$1 - 4 * uB, hold.$2);
        c.lineTo(ax + 14, hold.$2 - 33 * k - 8 * heave);
        c.lineTo(ax + 8, hold.$2 - 24 * k - 8 * heave);
        c.lineTo(hold.$1 + 5 * uB, hold.$2 + 6 * uB);
        c.closePath();
        c.fill();
      } else {
        final hA = _h(who[0].look) * k, uA = hA / 100;
        final far = by == 'ear' || by == 'collar' || by == 'hand' || by == 'arm';
        final hx = -17.0, hy = by == 'ear' ? -66.0 : by == 'collar' ? -58.0 : -50.0;
        final grip = (ax + hx * uA, gy + hy * uA);
        final thing = ex['thing'] as String?;
        if (thing != null) {
          // waved in the other hand
          farCarry = (19, -61 - 4 * heave);
          handedThing(c, thing, ax + 20.5 * uA, gy - (72 + 4 * heave) * uA, hA * 0.4, 0);
        }
        if (by == 'hand' || by == 'arm') {
          shoulderPos[1] = lean(11 * uB, -58 * uB);
          bentArm(c, who[1].look, 1, ((shoulderPos[1]!.$1 + grip.$1) / 2, (shoulderPos[1]!.$2 + grip.$2) / 2 + 4 * uB), grip, uB);
        } else if (by != 'ear' && by != 'collar') {
          // the towel, tight between his neck and her fist
          final n1 = lean(-8 * uB, -63 * uB), k0 = inAir(const C3(0.93, 0.48, 0.16));
          for (final (w, m, dy) in const [(7.0, 0.55, 1.6), (5.6, 1.0, 0.0), (1.4, 1.35, -1.6)]) {
            c.setRgba(math.min(1, k0.r * m), math.min(1, k0.g * m), math.min(1, k0.b * m));
            c.setLineWidth(w * uB);
            c.moveTo(n1.$1, n1.$2 + dy * uB);
            c.curveTo(n1.$1 + 8 * uB, n1.$2 + (3 + dy) * uB, hold.$1 + 6 * uB, hold.$2 + (1 + dy) * uB, grip.$1, grip.$2 + dy * uB);
            c.stroke();
          }
          for (var i = -2; i <= 2; i++) {
            c.setLineWidth(1.5 * uB);
            c.moveTo(grip.$1, grip.$2);
            c.lineTo(grip.$1 + i * 2 * uB, grip.$2 + (12 + 1.5 * math.sin(t * 8 + i)) * uB); // the end that hangs out of the fist
            c.stroke();
          }
        }
        personSide(c, who[0].look.body, ax, gy, hA,
            t: t, phase: step * 2.5, blink: blinkAt(t, 1), expr: 'angry', mouth: 0.15 + 0.2 * heave, dirn: 1, charLook: who[0].look, carry: far && by != 'hand' && by != 'arm' ? ((hold.$1 - ax) / uA, (hold.$2 - gy) / uA) : (hx, hy));
      }
      if (shop) shopCounter(c);
      return true;
    case 'twin':
      // the same face twice: she speaks, the other one a beat later, never blinking
      if (who.isEmpty) return true;
      final z = (shop ? 1.72 : 2.6) + 0.2 * p, h = _h(who[0].look) * k, cy = math.min(gy - h * 0.66, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, mid, cy);
      final c = Cx(cv, _v(z, mid, cy));
      double says(double at) => at < 0.3 || at > 1.7 ? 0 : (0.25 + 0.6 * math.sin(at * 11).abs()) * math.min(1.0, (1.7 - at) * 4);
      double nod(double at) => at < 0.3 || at > 1.7 ? 0 : 0.5 * math.sin((at - 0.3) * 4.4).abs();
      for (var i = 0; i < 2; i++) {
        final dirn = i == 0 ? 1.0 : -1.0, at = i == 0 ? t : t - 1.0;
        final wide = i == 1;
        person(c, who[0].look.body, mid - dirn * 78 * k, gy, h,
            charLook: who[0].look, t: wide ? 0 : t, stick: false, turn: 0.8 * dirn, look: (0.6 * dirn, 0),
            blink: wide ? 0 : math.max(blinkAt(t, 2), (t % 1.3) < 0.13 ? 1.0 : 0.0),
            expr: wide ? 'blank' : 'confused', mouth: says(at), arm: {1: 0.2 + nod(at), -1: 0.2});
      }
      if (shop) shopCounter(c);
      return true;
    case 'cuddle':
      // hugging a thing (or a whole heap of it)
      if (who.isEmpty) return true;
      final thing = (ex['thing'] as String?) ?? 'snacks', heap = s.flag('heap'), h = _h(who[0].look) * k, u = h / 100;
      final z = (shop ? 1.6 : heap ? 1.75 : 2.5) + 0.12 * p, cx = heap ? mid - 20 : mid, cy = math.min(gy - h * 0.6, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, cx, cy);
      final c = Cx(cv, _v(z, cx, cy));
      final finds = s.flag('finds');
      final hx0 = mid + 80.0;
      if (heap) {
        final c0 = inAir(const C3(0.5, 0.31, 0.14));
        c.setRgba(c0.r, c0.g, c0.b);
        c.newPath();
        c.moveTo(hx0 - 124, gy + 2);
        c.curveTo(hx0 - 84, gy - 218, hx0 + 124, gy - 218, hx0 + 164, gy + 2);
        c.closePath();
        c.fill();
        for (var i = 0; i < 130; i++) {
          // rows from the back to the front, like scales
          final row = i ~/ 13, col = i % 13 + (row.isOdd ? 0.5 : 0.0), v = 1 - row / 10;
          final half = 146 * math.sqrt(1 - v * 0.93);
          final x = hx0 + 20 + (col / 6.25 - 1) * half, y = gy - 8 - 168 * v * (1 - math.pow((col / 6.25 - 1).abs(), 2.4) * 0.12) + (i * 7 % 5) - 2;
          handedThing(c, thing, x, y, 62, 0);
        }
      }
      if (finds) {
        // comes up to it and cannot believe his eyes
        final go = ease((t / 1.3).clamp(0.0, 1.0)), x = mid - 330 + 210 * go;
        if (go < 0.98) {
          personSide(c, who[0].look.body, x, gy, h, t: t, toGo: mid - 120 - x, blink: 0, dirn: 1, charLook: who[0].look);
        } else {
          final up = ease(((t - 1.4) / 0.3).clamp(0.0, 1.0));
          person(c, who[0].look.body, x, gy - 9 * math.sin(((t - 1.4) * 2.5).clamp(0.0, 1.0) * pi), h,
              charLook: who[0].look, t: t, blink: blinkAt(t, 2), stick: false, turn: 0.75, look: (0.7, -0.35), expr: t < 2.2 ? 'surprised' : 'smile', mouth: 0.7 * up, arm: {1: 0.2 + 1.1 * up, -1: 0.2 + 1.1 * up});
        }
      } else {
        final come = ease((t / 0.6).clamp(0.0, 1.0)), rock = 0.045 * math.sin(t * 2.6) * come;
        final x = heap ? hx0 - 175 + 50 * come : mid;
        c.save();
        c.translate(x, gy);
        c.rotate((heap ? 0.16 * come : 0) + rock);
        c.translate(-x, -gy);
        person(c, who[0].look.body, x, gy, h,
            charLook: who[0].look, t: t, blink: come > 0.8 ? 1 : 0, stick: false, turn: heap ? 0.85 : 0.2, expr: 'smile', arm: const {1: double.nan, -1: double.nan});
        final a = shoulderPos[1] ?? (x + 11 * u, gy - 60 * u), b = shoulderPos[-1] ?? (x - 11 * u, gy - 60 * u);
        if (heap) {
          bentArm(c, who[0].look, 1, (a.$1 + 14 * u, a.$2 + 6 * u), (a.$1 + 27 * u, a.$2 - 6 * u), u);
          bentArm(c, who[0].look, -1, (b.$1 + 17 * u, b.$2 + 14 * u), (b.$1 + 36 * u, b.$2 + 13 * u), u);
        } else {
          handedThing(c, thing, x + 1.5 * u, gy - 47 * u, h * 0.4, 0);
          bentArm(c, who[0].look, 1, (a.$1 + 8 * u, a.$2 + 15 * u), (x - 4 * u, gy - 44 * u), u);
          bentArm(c, who[0].look, -1, (b.$1 - 8 * u, b.$2 + 16 * u), (x + 6 * u, gy - 38 * u), u);
        }
        c.restore();
      }
      if (shop) shopCounter(c);
      return true;
    case 'wall_cu':
      // what hangs on the wall, read slowly from left to right
      final z = 2.0 + 0.25 * p, cx = 460 + 70 * p, cy = 292.0;
      drawPlace(cv, pl.get(place, false), z, cx, cy);
      if (place != 'murugan_room') paintChart(Cx(cv, _v(z, cx, cy)), 330, 140, 330, 300);
      return true;
    case 'scuffle':
      final shake = 5 * math.sin(t * 31) * (p < 0.86 ? 1 : 0);
      drawPlace(cv, pl.get(place, false), 1.6, mid + shake, 494);
      final c = Cx(cv, _v(1.6, mid + shake, 494));
      final over = p > 0.86;
      if (over || who.length < 2) {
        // it is over: both dizzy, back to back
        for (var i = 0; i < who.length && i < 2; i++) {
          _one(c, who[i], place: place, mid + (i == 0 ? -75 : 75), gy, i == 0 ? -1 : 1, t, expr: 'dazed', seed: i, k: k, turn: 0.5);
        }
        return true;
      }
      final a = t * 7, dust = inAir(const C3(0.93, 0.84, 0.7));
      for (var i = 0; i < 2; i++) {
        // heads and arms pop out of the cloud
        final up = math.sin(a + i * pi);
        if (up > -0.2) {
          c.save();
          c.rectangle(mid - 260, gy - 330, 520, 280);
          c.clip();
          c.translate(mid + (i == 0 ? -58 : 58), gy - 108 - 26 * up);
          c.rotate((i == 0 ? -0.5 : 0.5) + 0.25 * math.sin(a * 1.3));
          final h = _h(who[i].look);
          person(c, who[i].look.body, 0, h * 0.72, h,
              charLook: who[i].look, t: t, mouth: 0.6, expr: i.isEven ? 'angry' : 'surprised', arm: {1: 1.8 + up, -1: 1.9 - up}, stick: false);
          c.restore();
        }
      }
      for (var i = 0; i < 70; i++) {
        final q = i * 2.399 + a * 0.35, d = 82 * math.sqrt(1 - i / 72), r = 21 + 9 * math.sin(a * 1.7 + i * 1.9);
        final x = mid + math.cos(q) * d * 1.45, y = gy - 52 + math.sin(q) * d * 0.72;
        c.setSource(RadialGradient(x - r * 0.3, y - r * 0.4, r * 0.1, x, y, r)
          ..stopRgba(0, dust.r, dust.g, dust.b, 0.95)
          ..stopRgba(0.6, dust.r * 0.88, dust.g * 0.84, dust.b * 0.78, 0.8)
          ..stopRgba(1, dust.r * 0.75, dust.g * 0.68, dust.b * 0.6, 0));
        ell(c, x, y, r, r);
        c.fill();
      }
      for (var i = 0; i < 6; i++) {
        // stars and swirls flying off
        final q = (t * 1.5 + i / 6) % 1, dir = i * 1.05 + (t * 1.5 + i / 6).floor() * 0.7;
        final x = mid + math.cos(dir) * (70 + 120 * q), y = gy - 80 - math.sin(dir).abs() * (40 + 110 * q), r = 13 * (1 - q * 0.6);
        for (var j = 0; j < 10; j++) {
          final an = j * pi / 5 + t * 5, rr = j.isEven ? r : r * 0.45;
          j == 0 ? c.moveTo(x + math.cos(an) * rr, y + math.sin(an) * rr) : c.lineTo(x + math.cos(an) * rr, y + math.sin(an) * rr);
        }
        c.closePath();
        fillStroke(c, const C3(1, 0.84, 0.25), lw: 1.6, a: 1 - q * 0.7);
      }
      return true;
  }
  return false;
}

/// Camera moves a script can ask for: "(zoom in)", "camera shakes", "pan left".
void applyCamera(ui.Canvas cv, String cam, double t, double d) {
  final p = ease((t / d).clamp(0.0, 1.0));
  var z = 1.0, x = 0.0, y = 0.0, turn = 0.0;
  switch (cam) {
    case 'zoom_in':
      z = 1 + 0.32 * p;
      y = 26 * p;
    case 'zoom_out':
      z = 1.32 - 0.32 * p;
      y = 26 * (1 - p);
    case 'shake':
      final a = math.max(0.25, 1 - t / 1.6);
      z = 1.05;
      x = 15 * a * math.sin(t * 47) + 6 * a * math.sin(t * 83);
      y = 11 * a * math.sin(t * 59 + 1);
      turn = 0.008 * a * math.sin(t * 37);
    case 'pan_right' || 'pan_left':
      z = 1.16;
      x = (cam == 'pan_right' ? -1 : 1) * 88 * (2 * p - 1);
    case 'tilt':
      z = 1.13;
      turn = 0.075 * p;
    case 'crash':
      // the comic, sudden push onto a face
      z = 1 + 0.42 * ease((t / 0.28).clamp(0.0, 1.0));
      y = 30 * ease((t / 0.28).clamp(0.0, 1.0));
  }
  cv.translate(640 + x, 360 + y);
  cv.rotate(turn);
  cv.scale(z);
  cv.translate(-640, -360);
}

const _cams = {
  'crash': r'crash zoom|fast zoom|quick zoom|sudden zoom',
  'zoom_in': r'zooms? in|zooming in|slow zoom|push(es)? in|moves? closer',
  'zoom_out': r'zooms? out|zooming out|pulls? back|moves? away',
  'shake': r'camera shakes|shaking camera|screen shakes|earthquake|ground shakes',
  'pan_left': r'pans? left|pans? to the left',
  'pan_right': r'pans? right|pans? to the right|pans? across',
  'tilt': r'tilts?|dutch angle|tilted',
};

String? cameraIn(String text) {
  for (final e in _cams.entries) {
    if (RegExp('\\b(${e.value})\\b', caseSensitive: false).hasMatch(text)) return e.key;
  }
  return null;
}

/// "(shocked)", "(whispers angrily)" beside a name: the face for that line.
String? faceIn(String how) {
  const faces = {
    'surprised': 'shock|shocked|surprised|amazed|gasps|stunned|excited|wide-eyed',
    'angry': 'angry|angrily|furious|shouts|shouting|yells|yelling|scolds|annoyed|irritated|strict',
    'worried': 'sad|sadly|cries|crying|sobbing|worried|scared|afraid|frightened|nervous|nervously|trembling|softly|pleading|tears',
    'confused': 'confused|puzzled|unsure',
    'smug': 'sarcastic|sarcastically|smug|proud|proudly|teasing|deadpan|sly|winks',
    'smile': 'happy|happily|smiles|smiling|laughs|laughing|cheerful|joyful|kindly|gently|warmly|relieved',
    'blank': 'blank|blankly|coldly|flat',
    'dazed': 'dizzy|dazed|sleepy|half asleep|weakly',
  };
  for (final e in faces.entries) {
    if (RegExp('\\b(${e.value})\\b', caseSensitive: false).hasMatch(how)) return e.key;
  }
  return null;
}
