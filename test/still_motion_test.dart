import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/editor/project_model.dart';
import 'package:movie_studio/movie_brain/brain_ai_client.dart';
import 'package:movie_studio/movie_brain_core.dart';

/// Still-image clip: StillMove enum, ClipEffects round-trip, keyword fallback,
/// and AI-action mapping.
void main() {
  // -------------------------------------------------------------------------
  // StillMove enum
  // -------------------------------------------------------------------------
  group('StillMove enum', () {
    test('wire names are correct', () {
      expect(StillMove.none.wire, 'none');
      expect(StillMove.zoomIn.wire, 'zoom_in');
      expect(StillMove.zoomOut.wire, 'zoom_out');
      expect(StillMove.panLeft.wire, 'pan_left');
      expect(StillMove.panRight.wire, 'pan_right');
    });

    test('labels are human-readable', () {
      expect(StillMove.zoomIn.label, isNotEmpty);
      expect(StillMove.panLeft.label, isNotEmpty);
    });

    test('parse round-trips all values', () {
      for (final m in StillMove.values) {
        expect(StillMoveExt.parse(m.wire), m);
      }
    });

    test('parse unknown returns none', () {
      expect(StillMoveExt.parse('spin'), StillMove.none);
      expect(StillMoveExt.parse(null), StillMove.none);
    });
  });

  // -------------------------------------------------------------------------
  // ClipEffects.stillMove
  // -------------------------------------------------------------------------
  group('ClipEffects.stillMove', () {
    test('defaults to none', () {
      expect(ClipEffects().stillMove, StillMove.none);
    });

    test('isDefault false when stillMove is set', () {
      final e = ClipEffects()..stillMove = StillMove.zoomIn;
      expect(e.isDefault, isFalse);
    });

    test('toJson includes still_move wire name', () {
      final e = ClipEffects()..stillMove = StillMove.panRight;
      final json = e.toJson();
      expect(json['still_move'], 'pan_right');
    });

    test('fromJson restores stillMove', () {
      final e = ClipEffects.fromJson({'still_move': 'zoom_out'});
      expect(e.stillMove, StillMove.zoomOut);
    });

    test('fromJson missing still_move defaults to none', () {
      final e = ClipEffects.fromJson({});
      expect(e.stillMove, StillMove.none);
    });

    test('copy preserves stillMove', () {
      final e = ClipEffects()..stillMove = StillMove.zoomIn;
      expect(e.copy().stillMove, StillMove.zoomIn);
    });
  });

  // -------------------------------------------------------------------------
  // Keyword fallback: tryStillInstruction
  // -------------------------------------------------------------------------
  group('tryStillInstruction', () {
    BrainProjectEditStep? parse(String s) =>
        MovieBrainOrchestrator.tryStillInstruction(s.toLowerCase());

    test('detects PNG with zoom_in', () {
      final step = parse('show harbour.png for 5 seconds with a slow zoom in');
      expect(step, isNotNull);
      expect(step!.op, 'add_still');
      expect(step.args['asset'], 'harbour.png');
      expect(step.args['seconds'], closeTo(5.0, 0.01));
      expect(step.args['move'], 'zoom_in');
    });

    test('detects JPG with no move', () {
      final step = parse('display landscape.jpg for 3 seconds');
      expect(step, isNotNull);
      expect(step!.args['asset'], 'landscape.jpg');
      expect(step.args['move'], 'none');
    });

    test('defaults to 4 seconds when no duration', () {
      final step = parse('show photo.png');
      expect(step, isNotNull);
      expect(step!.args['seconds'], closeTo(4.0, 0.01));
    });

    test('pan_left', () {
      final step = parse('add sunset.jpg for 6 seconds pan left');
      expect(step!.args['move'], 'pan_left');
    });

    test('pan_right', () {
      final step = parse('show city.png for 2 seconds pan right');
      expect(step!.args['move'], 'pan_right');
    });

    test('zoom_out', () {
      final step = parse('show mountain.png for 4 seconds with zoom out');
      expect(step!.args['move'], 'zoom_out');
    });

    test('no image extension → returns null', () {
      expect(parse('show something for 5 seconds'), isNull);
    });

    test('no show/add verb → returns null', () {
      expect(parse('harbour.png 5 seconds'), isNull);
    });
  });

  // -------------------------------------------------------------------------
  // AI-action → BrainProjectEditStep mapping
  // -------------------------------------------------------------------------
  group('stepsFromAiActions add_still', () {
    const ctx = MovieBrainProjectContext();

    test('zoom_in produces correct step', () {
      final steps = stepsFromAiActions(
        [
          {
            'action': 'add_still',
            'asset': 'harbour.png',
            'seconds': 5,
            'move': 'zoom_in',
          },
        ],
        context: ctx,
      );
      expect(steps, hasLength(1));
      final step = steps.first as BrainProjectEditStep;
      expect(step.op, 'add_still');
      expect(step.args['asset'], 'harbour.png');
      expect(step.args['seconds'], 5);
      expect(step.args['move'], 'zoom_in');
      expect(step.description, contains('slow zoom in'));
    });

    test('no move produces step without move label', () {
      final steps = stepsFromAiActions(
        [
          {
            'action': 'add_still',
            'asset': 'landscape.jpg',
            'seconds': 3,
            'move': 'none',
          },
        ],
        context: ctx,
      );
      final step = steps.first as BrainProjectEditStep;
      expect(step.description, isNot(contains('zoom')));
      expect(step.description, isNot(contains('pan')));
    });

    test('missing move defaults to none', () {
      final steps = stepsFromAiActions(
        [
          {'action': 'add_still', 'asset': 'photo.png', 'seconds': 4},
        ],
        context: ctx,
      );
      final step = steps.first as BrainProjectEditStep;
      expect(step.args['move'], 'none');
    });

    test('missing seconds defaults to 4', () {
      final steps = stepsFromAiActions(
        [
          {'action': 'add_still', 'asset': 'photo.png'},
        ],
        context: ctx,
      );
      final step = steps.first as BrainProjectEditStep;
      expect(step.args['seconds'], closeTo(4.0, 0.01));
    });
  });
}
