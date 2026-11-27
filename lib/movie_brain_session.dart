/// Movie Brain project context persistence.
///
/// Persists the shared [MovieBrainProjectContext] using the project's existing
/// storage approach where possible:
/// - Desktop/mobile: JSON file in the application support directory (mirrors
///   CharacterRepository IO behavior).
/// - Web: SharedPreferences (mirrors CharacterRepository web behavior).
///
/// The store is intentionally small and dependency-free apart from
/// `dart:io`, `dart:convert`, `path_provider` (IO), and
/// `shared_preferences` (web). All of these are already dependencies of the
/// project.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'movie_brain_core.dart';

/// Storage key for the persisted project context (web SharedPreferences and
/// desktop JSON filename share the same logical key).
const String _movieBrainProjectStorageKey = 'movie_studio.brain_project.v1';

/// Abstract store for the Movie Brain project context.
abstract class MovieBrainProjectStore {
  /// Load the persisted context, or return an empty context if none exists.
  Future<MovieBrainProjectContext> load();

  /// Save the context. Returns true on success.
  Future<bool> save(MovieBrainProjectContext context);

  /// Clear the persisted context.
  Future<void> clear();
}

/// File-based project store for desktop/mobile (mirrors CharacterRepository).
class MovieBrainProjectFileStore implements MovieBrainProjectStore {
  MovieBrainProjectFileStore({String? rootPath})
      : _rootOverridePath = rootPath;

  final String? _rootOverridePath;

  Future<Directory> get _root async {
    if (_rootOverridePath != null) {
      return Directory(_rootOverridePath!);
    }
    final appSupport = await getApplicationSupportDirectory();
    return Directory('${appSupport.path}/movie_studio');
  }

  Future<File> get _file async =>
      File('${(await _root).path}/brain_project.json');

  @override
  Future<MovieBrainProjectContext> load() async {
    final file = await _file;
    if (!await file.exists()) return const MovieBrainProjectContext();
    try {
      final decoded =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return MovieBrainProjectContext.fromJson(decoded);
    } on FormatException {
      return const MovieBrainProjectContext();
    }
  }

  @override
  Future<bool> save(MovieBrainProjectContext context) async {
    final file = await _file;
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(context.toJson()), flush: true);
    return true;
  }

  @override
  Future<void> clear() async {
    final file = await _file;
    if (await file.exists()) await file.delete();
  }
}

/// SharedPreferences-based project store for web.
class MovieBrainProjectPrefsStore implements MovieBrainProjectStore {
  static const String _storageKey = _movieBrainProjectStorageKey;

  @override
  Future<MovieBrainProjectContext> load() async {
    if (!kIsWeb) return const MovieBrainProjectContext();
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) {
      return const MovieBrainProjectContext();
    }
    try {
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      return MovieBrainProjectContext.fromJson(decoded);
    } on FormatException {
      return const MovieBrainProjectContext();
    }
  }

  @override
  Future<bool> save(MovieBrainProjectContext context) async {
    if (!kIsWeb) return false;
    final preferences = await SharedPreferences.getInstance();
    return await preferences.setString(
      _storageKey,
      jsonEncode(context.toJson()),
    );
  }

  @override
  Future<void> clear() async {
    if (!kIsWeb) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_storageKey);
  }
}

/// Factory that picks the appropriate store for the current platform.
MovieBrainProjectStore movieBrainProjectStore({String? rootPath}) {
  if (kIsWeb) {
    return MovieBrainProjectPrefsStore();
  }
  return MovieBrainProjectFileStore(rootPath: rootPath);
}
