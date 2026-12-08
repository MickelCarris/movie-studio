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
/// starts the backend, so the user never types a command.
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

/// Polls until the backend answers or [seconds] pass.
Future<bool> waitForBackend({int seconds = 40}) async {
  for (var i = 0; i < seconds; i++) {
    if (await backendUp()) return true;
    await Future.delayed(const Duration(seconds: 1));
  }
  return false;
}
