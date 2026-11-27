import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'character_profile.dart';

class CharacterRepository {
  CharacterRepository({
    String? rootPath,
    @visibleForTesting this.renameForTesting,
  }) : _rootOverridePath = rootPath;

  final String? _rootOverridePath;
  @visibleForTesting
  final Future<void> Function(File source, String destinationPath)?
  renameForTesting;

  Future<Directory> get _root async => _rootOverridePath != null
      ? Directory(_rootOverridePath)
      : Directory(
          '${(await getApplicationSupportDirectory()).path}/movie_studio',
        );

  Future<Directory> get _charactersDirectory async {
    final directory = Directory('${(await _root).path}/characters');
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> get _indexFile async =>
      File('${(await _charactersDirectory).path}/library.json');

  Future<List<CharacterProfile>> loadAll() async {
    final file = await _indexFile;
    if (await file.exists()) {
      try {
        return await _readProfiles(file);
      } on FormatException {
        final backupFile = File('${file.path}.bak');
        if (!await backupFile.exists()) rethrow;
        debugPrint(
          'Character library is invalid; loading its last committed backup.',
        );
        return _readProfiles(backupFile);
      }
    }

    final backupFile = File('${file.path}.bak');
    if (await backupFile.exists()) {
      debugPrint(
        'Character library is missing; loading its last committed backup.',
      );
      return _readProfiles(backupFile);
    }
    return [];
  }

  Future<List<CharacterProfile>> _readProfiles(File file) async {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! List) {
      throw const FormatException('Invalid character library.');
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(CharacterProfile.fromJson)
        .toList();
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
    final photoDirectory = Directory(
      '${(await _charactersDirectory).path}/$id',
    );
    if (await photoDirectory.exists()) {
      await photoDirectory.delete(recursive: true);
    }
  }

  Future<String> saveReferencePhoto(String id, String sourcePath) async {
    final source = File(sourcePath);
    final extension = source.path.split('.').last.toLowerCase();
    if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
      throw const FormatException('Choose a JPG, PNG, or WEBP image.');
    }
    final size = await source.length();
    if (size == 0 || size > 10 * 1024 * 1024) {
      throw const FormatException('Reference photos must be under 10 MB.');
    }
    final directory = Directory('${(await _charactersDirectory).path}/$id');
    await directory.create(recursive: true);
    final photoId = await createId();
    final destination = File('${directory.path}/reference-$photoId.$extension');
    await source.copy(destination.path);
    return destination.path;
  }

  Future<void> deleteReferencePhoto(String id, String photoPath) async {
    final directory = Directory('${(await _charactersDirectory).path}/$id');
    final photo = File(photoPath);
    if (photo.absolute.parent.path != directory.absolute.path) {
      throw ArgumentError.value(photoPath, 'photoPath', 'Invalid photo path.');
    }
    if (await photo.exists()) await photo.delete();
  }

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
    final file = await _indexFile;
    final tempFile = File('${file.path}.tmp');
    final backupFile = File('${file.path}.bak');
    await tempFile.writeAsString(
      jsonEncode(profiles.map((profile) => profile.toJson()).toList()),
      flush: true,
    );
    if (await file.exists()) {
      try {
        await _readProfiles(file);
        await file.copy(backupFile.path);
      } on FormatException {
        if (!await backupFile.exists()) rethrow;
      }
    }

    final renameFile = renameForTesting;
    if (renameFile == null) {
      await tempFile.rename(file.path);
    } else {
      await renameFile(tempFile, file.path);
    }

    if (await backupFile.exists()) {
      try {
        await backupFile.delete();
      } on FileSystemException catch (error, stackTrace) {
        debugPrint('Could not remove committed library backup: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
  }
}
