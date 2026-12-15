/// Where the clinic's shared storage lives, and the code that opens it.
///
/// The address is built into the app by the GitHub build. The clinic code is
/// typed into each phone once (Settings > Clinic sync) and never shipped in the
/// app download, because the download is public.
class CloudConfig {
  static const baseUrl = String.fromEnvironment('CLOUD_URL');

  /// Set by the store when the phone is connected.
  static String code = '';

  static bool get available => baseUrl.isNotEmpty;
  static bool get connected => available && code.isNotEmpty;
  static Map<String, String> headersFor(String code) => {'Authorization': 'Bearer $code'};
  static Map<String, String> get headers => headersFor(code);
  static String photoUrl(String key) => '$baseUrl/photos/$key';
}
