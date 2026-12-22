/// Where the clinic's shared storage lives, and the code that opens it.
///
/// Both are built into the app by the GitHub build, so every phone connects by
/// itself. A phone can still be connected by hand in Settings > Clinic sync.
class CloudConfig {
  static const baseUrl = String.fromEnvironment('CLOUD_URL');
  static const builtInCode = String.fromEnvironment('CLINIC_CODE');

  /// Set by the store when the phone is connected.
  static String code = '';

  static bool get available => baseUrl.isNotEmpty;
  static bool get connected => available && code.isNotEmpty;
  static Map<String, String> headersFor(String code) => {'Authorization': 'Bearer $code'};

  /// Where the phones listen for new bills (a WebSocket).
  static Uri get liveUri => Uri.parse('${baseUrl.replaceFirst(RegExp('^http'), 'ws')}/api/live');
  static Map<String, String> get headers => headersFor(code);
  static String photoUrl(String key) => '$baseUrl/photos/$key';
}
