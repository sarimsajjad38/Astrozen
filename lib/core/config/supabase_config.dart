/// Environment-driven Supabase and Google OAuth configuration for AstroZen.
///
/// Pass credentials at build/run time using `--dart-define` or `--dart-define-from-file`:
/// ```bash
/// flutter run --dart-define-from-file=env.json
/// ```
/// Never include the Supabase service-role key or Google Web Client Secret in Flutter.
class SupabaseConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '',
  );

  static bool get isConfigured =>
      supabaseUrl.trim().isNotEmpty &&
      supabaseAnonKey.trim().isNotEmpty &&
      supabaseUrl.startsWith('https://');

  static bool get isGoogleOAuthConfigured =>
      isConfigured && googleWebClientId.trim().isNotEmpty;
}
