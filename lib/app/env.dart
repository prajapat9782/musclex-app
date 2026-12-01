/// Supabase project the app talks to.
///
/// The publishable key is meant to ship inside the app: Row Level Security on
/// every table is what protects user data. Never put the service-role key here.
/// Override at build time with --dart-define=SUPABASE_URL=… etc.
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://jetrqgmhlbhpieqoyyar.supabase.co');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY', defaultValue: 'sb_publishable_r4wZEXO0ts1fUl4lyojYyg_CKoHiQvl');

  /// Optional free key from https://fdc.nal.usda.gov/api-key-signup for generic foods in search.
  static const usdaKey = String.fromEnvironment('USDA_API_KEY');

  /// Open Food Facts asks apps to identify themselves.
  static const offUserAgent = String.fromEnvironment('OFF_USER_AGENT', defaultValue: 'MuscleX/1.0');

  /// Store or website link added to invite and share messages once the app is published.
  static const appLink = String.fromEnvironment('APP_LINK');
}
