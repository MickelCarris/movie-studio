import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:http/http.dart' as http;
import 'config.dart';

/// True when the StoryForge backend (Termux) answers.
Future<bool> backendUp() async {
  try {
    final r = await http
        .get(Uri.parse('${AppConfig.apiBaseUrl}/'))
        .timeout(const Duration(seconds: 3));
    return r.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// Opens Termux. Its ~/.bashrc (set up once by scripts/setup_autostart.sh)
/// starts the backend, so the user never types a command. This brings
/// Termux's own UI to the front for a moment -- kept only as the fallback
/// for when [startBackendInBackground] can't be used (older Termux, the
/// one-time `allow-external-apps` setting not done yet, permission not
/// granted, etc).
Future<bool> openTermux() async {
  try {
    final intent = AndroidIntent(
      action: 'android.intent.action.MAIN',
      package: 'com.termux',
      componentName: 'com.termux.app.TermuxActivity',
      flags: <int>[Flag.FLAG_ACTIVITY_NEW_TASK],
    );
    await intent.launch();
    return true;
  } catch (_) {
    return false;
  }
}

/// Starts the backend via Termux's RUN_COMMAND service, with
/// RUN_COMMAND_BACKGROUND, so Termux's UI is never brought to the front --
/// no "flash". Runs the exact same scripts/start_backend.sh already used by
/// ~/.bashrc, so this changes only how it's launched, not what it does.
///
/// Requires, once, on the phone (done by the updated
/// scripts/setup_autostart.sh): `allow-external-apps = true` in
/// ~/.termux/termux.properties, plus Android granting this app's
/// `com.termux.permission.RUN_COMMAND` permission. If either hasn't
/// happened yet -- or this is an older Termux without RUN_COMMAND -- this
/// throws/returns false and the caller should fall back to [openTermux].
/// See https://github.com/termux/termux-app/wiki/RUN_COMMAND-Intent.
Future<bool> startBackendInBackground() async {
  try {
    final intent = AndroidIntent(
      action: 'com.termux.RUN_COMMAND',
      package: 'com.termux',
      componentName: 'com.termux.app.RunCommandService',
      arguments: <String, dynamic>{
        'com.termux.RUN_COMMAND_PATH':
            '/data/data/com.termux/files/home/movie-studio/storyforge/scripts/start_backend.sh',
        'com.termux.RUN_COMMAND_BACKGROUND': true,
        // "0" = don't switch to/open a new terminal session.
        'com.termux.RUN_COMMAND_SESSION_ACTION': '0',
      },
    );
    await intent.sendService();
    return true;
  } catch (_) {
    return false;
  }
}

/// Polls until the backend answers or [seconds] pass.
Future<bool> waitForBackend({int seconds = 40}) async {
  for (var i = 0; i < seconds; i++) {
    if (await backendUp()) return true;
    await Future.delayed(const Duration(seconds: 1));
  }
  return false;
}
