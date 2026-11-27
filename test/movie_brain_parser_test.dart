import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/movie_brain.dart';

void main() {
  group('MovieBrainParser', () {
    final parser = MovieBrainParser();

    test('empty input is invalid', () {
      final result = parser.parse('');
      expect(result, isA<MovieBrainInvalid>());
      expect((result as MovieBrainInvalid).reason, isNotEmpty);
    });

    test('whitespace-only input is invalid', () {
      final result = parser.parse('   ');
      expect(result, isA<MovieBrainInvalid>());
    });

    test('export the video parses as export command', () {
      final result = parser.parse('export the video');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.exportSequence);
    });

    test('export is case insensitive', () {
      final result = parser.parse('EXPORT THE VIDEO');
      expect((result as MovieBrainCommand).type,
          MovieBrainCommandType.exportSequence);
    });

    test('render parses as export command', () {
      final result = parser.parse('render the sequence');
      expect((result as MovieBrainCommand).type,
          MovieBrainCommandType.exportSequence);
    });

    test('unrecognized command is invalid', () {
      final result = parser.parse('make me a sandwich');
      expect(result, isA<MovieBrainInvalid>());
    });

    test('add clip by filename', () {
      final result = parser.parse('add first.mp4 to the sequence');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.addClip);
      expect(cmd.assetReference, 'first.mp4');
    });

    test('add clip by ordinal', () {
      final result = parser.parse('add the first clip');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.addClip);
      expect(cmd.assetReference, 'ordinal:1');
    });

    test('add clip by import verb', () {
      final result = parser.parse('import second.mov');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.addClip);
      expect(cmd.assetReference, 'second.mov');
    });

    test('add with no clip reference asks for clarification', () {
      final result = parser.parse('add a clip');
      expect(result, isA<MovieBrainClarification>());
    });

    test('trim clip with start and end', () {
      final result = parser.parse('trim the first clip start 1 end 3');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.trimClip);
      expect(cmd.clipReference, 'ordinal:1');
      expect(cmd.startSeconds, 1.0);
      expect(cmd.endSeconds, 3.0);
    });

    test('trim clip with from and to', () {
      final result = parser.parse('trim clip 2 from 0 to 4');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.trimClip);
      expect(cmd.clipReference, 'ordinal:2');
      expect(cmd.startSeconds, 0.0);
      expect(cmd.endSeconds, 4.0);
    });

    test('trim clip by filename with fractional times', () {
      final result = parser.parse('trim second.mp4 start 0.5 end 2.5');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.trimClip);
      expect(cmd.clipReference, 'second.mp4');
      expect(cmd.startSeconds, 0.5);
      expect(cmd.endSeconds, 2.5);
    });

    test('trim clip with duration', () {
      final result = parser.parse('trim my first clip duration 5 seconds');
      expect(result, isA<MovieBrainCommand>());
      final cmd = result as MovieBrainCommand;
      expect(cmd.type, MovieBrainCommandType.trimClip);
      expect(cmd.clipReference, 'ordinal:1');
      expect(cmd.startSeconds, 0.0);
      expect(cmd.endSeconds, 5.0);
    });

    test('trim to N seconds asks for clarification (duration vs end-at)', () {
      final result = parser.parse('Trim my first clip to 5 seconds.');
      expect(result, isA<MovieBrainClarification>());
      final q = (result as MovieBrainClarification).question;
      expect(q, contains('duration'));
      expect(q, contains('end at'));
    });

    test('trim with no clip reference asks which clip', () {
      final result = parser.parse('trim start 1 end 3');
      expect(result, isA<MovieBrainClarification>());
    });

    test('trim with clip but no time asks how to trim', () {
      final result = parser.parse('trim the first clip');
      expect(result, isA<MovieBrainClarification>());
    });

    test('trim with only start asks for end', () {
      final result = parser.parse('trim first clip start 1');
      expect(result, isA<MovieBrainClarification>());
    });
  });
}
