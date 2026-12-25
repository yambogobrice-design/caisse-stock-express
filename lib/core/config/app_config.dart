/// Configuration de l'application.
///
/// Les identifiants Supabase ne sont JAMAIS codés en dur : ils sont fournis au
/// moment de la compilation via `--dart-define` (ou `--dart-define-from-file`).
/// Voir `.env.example` et le README.
class AppConfig {
  final String supabaseUrl;
  final String supabaseAnonKey;

  const AppConfig({this.supabaseUrl = '', this.supabaseAnonKey = ''});

  const AppConfig.fromEnvironment()
      : supabaseUrl = const String.fromEnvironment('SUPABASE_URL'),
        supabaseAnonKey = const String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Vrai si un backend Supabase est configuré. Sinon l'application fonctionne
  /// en mode local autonome (authentification et stockage sur l'appareil).
  bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;
}
