import 'package:flutter/foundation.dart';

/// Central configuration for the FastAPI service.
///
/// Override with --dart-define=API_BASE_URL=https://your-api.example.com.
/// Local defaults are intended for development only; release builds require
/// an explicit HTTPS URL.
abstract final class ApiConfig {
  static const String _configuredBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
  );

  /// Override with `--dart-define=STORY_WRITER_TIMEOUT_SECONDS=<seconds>`.
  /// The default allows for the local AI (Ollama), which writes a full story
  /// in several minutes on a CPU-only laptop.
  static const int _configuredStoryWriterTimeoutSeconds = int.fromEnvironment(
    'STORY_WRITER_TIMEOUT_SECONDS',
    defaultValue: 600,
  );

  static Duration get storyWriterTimeout => Duration(
    seconds: _configuredStoryWriterTimeoutSeconds > 0
        ? _configuredStoryWriterTimeoutSeconds
        : 600,
  );

  static String get baseUrl {
    final configured = _configuredBaseUrl.trim();
    if (configured.isNotEmpty) return _validateBaseUrl(configured);
    if (kReleaseMode) {
      throw StateError(
        'API_BASE_URL must be set to an HTTPS endpoint in release builds.',
      );
    }
    return defaultBaseUrl(isWeb: kIsWeb, platform: defaultTargetPlatform);
  }

  @visibleForTesting
  static String defaultBaseUrl({
    required bool isWeb,
    required TargetPlatform platform,
  }) {
    if (isWeb) return 'http://127.0.0.1:8000';
    return switch (platform) {
      TargetPlatform.android => 'http://10.0.2.2:8000',
      _ => 'http://127.0.0.1:8000',
    };
  }

  static Uri get generateStoryUri => Uri.parse('$baseUrl/generate-story');

  static Uri get brainStatusUri => Uri.parse('$baseUrl/brain/status');

  static Uri get brainInterpretUri => Uri.parse('$baseUrl/brain/interpret');

  static Uri get brainShotlistUri => Uri.parse('$baseUrl/brain/shotlist');

  static Uri get blenderStatusUri => Uri.parse('$baseUrl/tools/blender/status');

  static Uri get blenderLaunchUri => Uri.parse('$baseUrl/tools/blender/launch');

  static Uri get blenderOpenUri => Uri.parse('$baseUrl/tools/blender/open');

  static Uri get blenderRenderUri => Uri.parse('$baseUrl/tools/blender/render');

  static Uri blenderRenderStatusUri(String jobId) =>
      Uri.parse('$baseUrl/tools/blender/render/$jobId');

  static Uri get chromaKeyUri => Uri.parse('$baseUrl/vfx/chroma-key');

  static Uri get renderPackagesUri =>
      Uri.parse('$baseUrl/render/kaggle/packages');

  static Uri get renderImportUri => Uri.parse('$baseUrl/render/kaggle/import');

  static Uri get kaggleAuthUri => Uri.parse('$baseUrl/render/kaggle/auth');

  static Uri get kaggleStartUri => Uri.parse('$baseUrl/render/kaggle/start');

  static Uri kaggleStatusUri(String kernelRef) =>
      Uri.parse('$baseUrl/render/kaggle/status?kernel_ref=${Uri.encodeComponent(kernelRef)}');

  static Uri get kaggleFetchUri => Uri.parse('$baseUrl/render/kaggle/fetch');

  /// Resolve a backend-relative path such as `/render/.../download`.
  static Uri resolve(String path) => Uri.parse(baseUrl).resolve(path);

  static Uri get mediaCollectionUri => Uri.parse('$baseUrl/media');

  static Uri mediaAnalyzeUri(String assetId, {required String style}) =>
      Uri.parse('$baseUrl/media/$assetId/analyze?style=$style');

  static Uri get audioCollectionUri => Uri.parse('$baseUrl/audio');

  static Uri get projectCollectionUri => Uri.parse('$baseUrl/projects');

  static Uri projectUri(String projectId) =>
      Uri.parse('$baseUrl/projects/$projectId');

  static Uri get subtitlesTranscribeUri =>
      Uri.parse('$baseUrl/subtitles/transcribe');

  static Uri get subtitlesSrtUri => Uri.parse('$baseUrl/subtitles/srt');

  static Uri get exportCollectionUri => Uri.parse('$baseUrl/exports');

  static Uri exportStatusUri(String jobId) =>
      Uri.parse('$baseUrl/exports/$jobId');

  static Uri exportDownloadUri(String jobId) =>
      Uri.parse('$baseUrl/exports/$jobId/download');

  static Uri get animationRenderUri => Uri.parse('$baseUrl/animation/render');

  static Uri animationStatusUri(String jobId) =>
      Uri.parse('$baseUrl/animation/render/$jobId');

  static Uri animationResultUri(String jobId) =>
      Uri.parse('$baseUrl/animation/render/$jobId/result');

  static Uri get animationCharactersUri =>
      Uri.parse('$baseUrl/animation/characters');

  static String _validateBaseUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw StateError(
        'API_BASE_URL must be an absolute HTTP or HTTPS base URL.',
      );
    }
    if (kReleaseMode && uri.scheme != 'https') {
      throw StateError('API_BASE_URL must use HTTPS in release builds.');
    }
    return value.replaceFirst(RegExp(r'/+$'), '');
  }
}
