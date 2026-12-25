import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme/app_theme.dart';

const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (_supabaseUrl.isEmpty || _supabaseKey.isEmpty) {
    throw StateError(
      'Missing SUPABASE_URL or SUPABASE_PUBLISHABLE_KEY (use --dart-define).',
    );
  }

  await Supabase.initialize(url: _supabaseUrl, publishableKey: _supabaseKey);

  // Placeholder home: AuthGuard is wired in once its screens exist.
  runApp(MaterialApp(theme: AppTheme.dark, home: const Scaffold()));
}
