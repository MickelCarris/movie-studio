class AppConfig {
  // Change to your backend IP when running on phone (e.g. http://192.168.1.x:8000)
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',   // Android emulator → localhost
  );
}
