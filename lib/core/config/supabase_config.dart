/// The FLEET1 backend. The key is the publishable one: it is meant to be inside
/// the app, and the server's access rules decide what each login may see.
/// Tests on this computer replace both with `--dart-define`.
class SupabaseConfig {
  SupabaseConfig._();
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://vbjdufwmjpcyhkihtflk.supabase.co',
  );
  static const String anonKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable__TxD88wu8rrQcio6Tjr8AA_6ce1_XTY',
  );
}
