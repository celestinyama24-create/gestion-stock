import 'package:supabase_flutter/supabase_flutter.dart';

/// Configuration publique du projet Supabase CedjVendo.
///
/// Les valeurs sont injectées à la compilation avec --dart-define.
/// La clé anon/publishable est destinée au client mobile ; les autorisations
/// réelles doivent toujours être imposées par les politiques RLS côté serveur.
class SupabaseConfiguration {
  SupabaseConfiguration._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get estConfigure =>
      url.startsWith('https://') && anonKey.isNotEmpty;

  static Future<bool> initialiser() async {
    if (!estConfigure) return false;

    await Supabase.initialize(
      url: url,
      anonKey: anonKey,
    );
    return true;
  }
}
