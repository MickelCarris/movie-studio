import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/api_config.dart';

void main() {
  test('defaults Story Writer requests to a 180-second timeout', () {
    expect(ApiConfig.storyWriterTimeout, const Duration(seconds: 180));
  });

  group('ApiConfig.defaultBaseUrl', () {
    test('uses loopback for web regardless of host platform', () {
      expect(
        ApiConfig.defaultBaseUrl(isWeb: true, platform: TargetPlatform.android),
        'http://127.0.0.1:8000',
      );
    });

    test('uses the Android emulator host for Android development', () {
      expect(
        ApiConfig.defaultBaseUrl(
          isWeb: false,
          platform: TargetPlatform.android,
        ),
        'http://10.0.2.2:8000',
      );
    });

    test('uses loopback for Windows development', () {
      expect(
        ApiConfig.defaultBaseUrl(
          isWeb: false,
          platform: TargetPlatform.windows,
        ),
        'http://127.0.0.1:8000',
      );
    });
  });
}
