/*
 * Movie Brain v1 — deterministic natural-language command interpreter for the
 * Movie Editor.
 *
 * Commands are interpreted with pattern matching, so no paid API, subscription
 * or mandatory API key is required. The interpreter is a pure function of the
 * input text, which keeps it testable and modular. New capabilities (automatic
 * editing, VFX, audio, ...) can be added by extending [MovieBrainCommandType]
 * and the parse branches below.
 */

/// The outcome of interpreting a user instruction.
sealed class MovieBrainResult {}

/// A command the editor can execute against the real media, sequence, trim and
/// export functionality.
class MovieBrainCommand extends MovieBrainResult {
  /// The kind of editing operation.
  final MovieBrainCommandType type;

  /// For [MovieBrainCommandType.addClip]: a filename or ordinal reference to a
  /// library asset to add to the sequence.
  final String? assetReference;

  /// For [MovieBrainCommandType.trimClip]: a filename or ordinal reference to a
  /// timeline clip to trim.
  final String? clipReference;

  /// Start time in seconds (trim).
  final double? startSeconds;

  /// End time in seconds (trim).
  final double? endSeconds;

  /// Duration in seconds (trim). When only a duration is given the clip is
  /// trimmed from the beginning (start = 0).
  final double? durationSeconds;

  /// For [MovieBrainCommandType.addStill]: camera move string (wire value).
  final String? stillMove;

  /// For [MovieBrainCommandType.addStill]: how many seconds to show the still.
  final double? stillSeconds;

  MovieBrainCommand({
    required this.type,
    this.assetReference,
    this.clipReference,
    this.startSeconds,
    this.endSeconds,
    this.durationSeconds,
    this.stillMove,
    this.stillSeconds,
  });
}

/// The parser could not act because the instruction was ambiguous and needs
/// clarification from the user rather than a guess.
class MovieBrainClarification extends MovieBrainResult {
  /// The question to show the user.
  final String question;
  MovieBrainClarification(this.question);
}

/// The instruction was not understood at all.
class MovieBrainInvalid extends MovieBrainResult {
  final String reason;
  MovieBrainInvalid(this.reason);
}

/// Kinds of editing operations Movie Brain v1 understands.
enum MovieBrainCommandType {
  addClip,
  addStill,
  trimClip,
  exportSequence,
}

/// Interprets natural-language editing instructions into commands.
class MovieBrainParser {
  static const _videoExtensions = {
    'mp4',
    'mov',
    'mkv',
    'avi',
    'wmv',
    'webm',
    'm4v',
    'mpeg',
    'mpg',
  };

  static const _imageExtensions = {'png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp'};

  static const _addVerbs = {'add', 'import', 'include', 'put', 'show'};
  static const _trimVerbs = {'trim', 'cut', 'shorten'};
  static const _moods = {
    'calm', 'happy', 'funny', 'sad', 'tense', 'epic', 'mystery',
  };

  static const _ordinals = {
    'first': 1,
    'second': 2,
    'third': 3,
    'fourth': 4,
    'fifth': 5,
    'sixth': 6,
    'seventh': 7,
    'eighth': 8,
    'ninth': 9,
    'tenth': 10,
  };

  /// Interpret [input] into a [MovieBrainResult].
  MovieBrainResult parse(String input) {
    final normalized = input.toLowerCase().trim();
    if (normalized.isEmpty) {
      return MovieBrainInvalid('Please type an editing instruction.');
    }
    final tokens = normalized.split(RegExp(r'\s+'));

    // Mood-music shortcut: "add calm music" etc. — needs backend music pack.
    if (tokens.any(_moods.contains) && tokens.contains('music')) {
      return MovieBrainClarification(
        'The music pack needs the backend. Start the backend and try again.',
      );
    }

    MovieBrainCommandType? type;
    if (tokens.any((t) => t == 'export' || t == 'exports' || t == 'render')) {
      type = MovieBrainCommandType.exportSequence;
    } else if (tokens.any((t) => _trimVerbs.contains(t))) {
      type = MovieBrainCommandType.trimClip;
    } else if (tokens.any((t) => _addVerbs.contains(t))) {
      // "show/add X.png" → still; "add X.mp4" → clip
      final filename = _extractFilenameReference(tokens);
      final ext = filename?.split('.').last.toLowerCase();
      if (filename != null && ext != null && _imageExtensions.contains(ext)) {
        type = MovieBrainCommandType.addStill;
      } else {
        type = MovieBrainCommandType.addClip;
      }
    } else {
      return MovieBrainInvalid(
        "I didn't recognize that command. Try 'add a clip', 'trim a clip', "
        "or 'export the video'.",
      );
    }

    switch (type) {
      case MovieBrainCommandType.exportSequence:
        return MovieBrainCommand(
          type: MovieBrainCommandType.exportSequence,
        );
      case MovieBrainCommandType.addClip:
        return _parseAdd(tokens);
      case MovieBrainCommandType.addStill:
        return _parseAddStill(tokens);
      case MovieBrainCommandType.trimClip:
        return _parseTrim(tokens);
    }
  }

  MovieBrainResult _parseAddStill(List<String> tokens) {
    final filename = _extractFilenameReference(tokens);
    if (filename == null) {
      return MovieBrainClarification('Which image file should I show?');
    }
    // Duration: "for N seconds" or "N s"
    double seconds = 4.0;
    for (var i = 0; i < tokens.length - 1; i++) {
      if (tokens[i] == 'for') {
        final n = double.tryParse(tokens[i + 1]);
        if (n != null && n > 0 && n <= 60) seconds = n;
      }
    }
    // Camera move: look for move keywords anywhere in the sentence
    final sentence = tokens.join(' ');
    String move = 'none';
    if (sentence.contains('zoom in') || sentence.contains('zoom_in')) {
      move = 'zoom_in';
    } else if (sentence.contains('zoom out') || sentence.contains('zoom_out')) {
      move = 'zoom_out';
    } else if (sentence.contains('pan left') || sentence.contains('pan_left')) {
      move = 'pan_left';
    } else if (sentence.contains('pan right') || sentence.contains('pan_right')) {
      move = 'pan_right';
    }
    return MovieBrainCommand(
      type: MovieBrainCommandType.addStill,
      assetReference: filename,
      stillSeconds: seconds,
      stillMove: move,
    );
  }

  MovieBrainResult _parseAdd(List<String> tokens) {
    final filename = _extractFilenameReference(tokens);
    if (filename != null) {
      return MovieBrainCommand(
        type: MovieBrainCommandType.addClip,
        assetReference: filename,
      );
    }
    final ordinal = _extractOrdinal(tokens);
    if (ordinal != null) {
      return MovieBrainCommand(
        type: MovieBrainCommandType.addClip,
        assetReference: 'ordinal:$ordinal',
      );
    }
    return MovieBrainClarification(
      'Which clip would you like to add? Say e.g. "add first.mp4 to the '
      'sequence" or "add the first clip".',
    );
  }

  MovieBrainResult _parseTrim(List<String> tokens) {
    final clipReference = _extractClipReference(tokens);
    if (clipReference == null) {
      return MovieBrainClarification(
        'Which clip would you like to trim? Say e.g. "trim the first clip to '
        '5 seconds".',
      );
    }

    final startIndex = tokens.indexOf('start');
    final endIndex = tokens.indexOf('end');
    final fromIndex = tokens.indexOf('from');
    final toIndex = tokens.indexOf('to');
    final durationIndex = tokens.indexOf('duration');

    // A lone 'to N seconds' / 'in N seconds' with no other time spec is
    // ambiguous: duration vs end-at.
    final hasExplicitTime =
        startIndex >= 0 || endIndex >= 0 || fromIndex >= 0 || durationIndex >= 0;
    if (!hasExplicitTime) {
      for (final anchor in [toIndex, tokens.indexOf('in')]) {
        if (anchor >= 0 &&
            anchor + 2 < tokens.length &&
            _isTimeUnit(tokens[anchor + 2]) &&
            _parseNumber(tokens[anchor + 1]) != null) {
          return MovieBrainClarification(
            'Do you want the clip to run for that many seconds (duration), '
            'or end at that time? Say e.g. "duration 5 seconds" or '
            '"end at 5 seconds".',
          );
        }
      }
    }

    double startSeconds = double.nan;
    double endSeconds = double.nan;
    double durationSeconds = double.nan;

    if (startIndex >= 0 && startIndex + 1 < tokens.length) {
      startSeconds = _parseNumber(tokens[startIndex + 1]) ?? double.nan;
    } else if (fromIndex >= 0 && fromIndex + 1 < tokens.length) {
      startSeconds = _parseNumber(tokens[fromIndex + 1]) ?? double.nan;
    }

    if (endIndex >= 0 && endIndex + 1 < tokens.length) {
      endSeconds = _parseNumber(tokens[endIndex + 1]) ?? double.nan;
    } else if (toIndex >= 0 && toIndex + 1 < tokens.length) {
      final value = _parseNumber(tokens[toIndex + 1]);
      final followedByUnit =
          toIndex + 2 < tokens.length && _isTimeUnit(tokens[toIndex + 2]);
      if (value != null && !followedByUnit) {
        endSeconds = value;
      }
    }

    if (durationIndex >= 0 && durationIndex + 1 < tokens.length) {
      durationSeconds = _parseNumber(tokens[durationIndex + 1]) ?? double.nan;
    }

    if (!startSeconds.isNaN && !endSeconds.isNaN) {
      return MovieBrainCommand(
        type: MovieBrainCommandType.trimClip,
        clipReference: clipReference,
        startSeconds: startSeconds,
        endSeconds: endSeconds,
      );
    }
    if (!durationSeconds.isNaN) {
      return MovieBrainCommand(
        type: MovieBrainCommandType.trimClip,
        clipReference: clipReference,
        startSeconds: 0,
        endSeconds: durationSeconds,
      );
    }
    if (!startSeconds.isNaN || !endSeconds.isNaN) {
      return MovieBrainClarification(
        'Please provide both a start and an end time, e.g. "trim the first '
        'clip start 1 end 3".',
      );
    }

    return MovieBrainClarification(
      'Please specify how to trim the clip, e.g. "trim the first clip start 1 '
      'end 3" or "trim the first clip duration 5 seconds".',
    );
  }

  int? _extractOrdinal(List<String> tokens) {
    for (final token in tokens) {
      final position = _ordinals[token];
      if (position != null) return position;
    }
    return null;
  }

  String? _extractClipReference(List<String> tokens) {
    final ordinal = _extractOrdinal(tokens);
    if (ordinal != null) return 'ordinal:$ordinal';

    final clipIndex = tokens.indexOf('clip');
    if (clipIndex >= 0 && clipIndex + 1 < tokens.length) {
      final n = _parseNumber(tokens[clipIndex + 1]);
      if (n != null) return 'ordinal:${n.toInt()}';
    }

    return _extractFilenameReference(tokens);
  }

  String? _extractFilenameReference(List<String> tokens) {
    for (final token in tokens) {
      final cleaned = token.replaceAll(RegExp(r'[^a-z0-9.\-_]'), '');
      final parts = cleaned.split('.');
      if (parts.length >= 2 && _videoExtensions.contains(parts.last)) {
        return cleaned;
      }
    }
    return null;
  }

  bool _isTimeUnit(String token) =>
      token.replaceAll(RegExp(r'[^a-z]+$'), '') == 'second' ||
      token.replaceAll(RegExp(r'[^a-z]+$'), '') == 'seconds';

  static double? _parseNumber(String token) {
    final cleaned = token.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isEmpty || cleaned == '.') return null;
    return double.tryParse(cleaned);
  }
}
