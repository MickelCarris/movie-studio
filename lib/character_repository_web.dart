import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'character_profile.dart';

/// Persists browser profiles in the origin's local storage through
/// SharedPreferences. The IO implementation continues to use app-support files.
class CharacterRepository {
  CharacterRepository({String? rootPath});

  static const String storageKey = 'movie_studio.character_library.v1';

  Future<List<CharacterProfile>> loadAll() async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(storageKey);
    if (encoded == null || encoded.isEmpty) return [];

    final decoded = jsonDecode(encoded);
    if (decoded is! List) {
      throw const FormatException('Invalid character library.');
    }

    return decoded.map((entry) {
      if (entry is! Map) {
        throw const FormatException('Invalid character profile.');
      }
      return CharacterProfile.fromJson(Map<String, Object?>.from(entry));
    }).toList();
  }

  Future<void> save(CharacterProfile profile) async {
    final profiles = await loadAll();
    final index = profiles.indexWhere((item) => item.id == profile.id);
    if (index == -1) {
      profiles.insert(0, profile);
    } else {
      profiles[index] = profile;
    }
    await _write(profiles);
  }

  Future<void> delete(String id) async {
    final profiles = await loadAll();
    profiles.removeWhere((profile) => profile.id == id);
    await _write(profiles);
  }

  Future<String> saveReferencePhoto(String id, String sourcePath) async =>
      throw UnsupportedError(
        'Reference photo storage is not available in browser builds.',
      );

  Future<void> deleteReferencePhoto(String id, String photoPath) async =>
      throw UnsupportedError(
        'Reference photo storage is not available in browser builds.',
      );

  Future<String> createId() async {
    final random = Random.secure();
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final suffix = List.generate(
      16,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    return '$timestamp-$suffix';
  }

  Future<void> _write(List<CharacterProfile> profiles) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      storageKey,
      jsonEncode(profiles.map((profile) => profile.toJson()).toList()),
    );
    if (!saved) {
      throw StateError('Browser storage did not confirm the profile save.');
    }
  }
}
