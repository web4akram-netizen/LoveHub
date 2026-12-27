import 'package:supabase_flutter/supabase_flutter.dart';

/// Maps profile-save errors into user-facing messages, including the
/// server-side 18+ trigger/constraint failure from migration 015.
String profileSaveErrorMessage(
  Object error, {
  required String fallback,
}) {
  if (error is PostgrestException) {
    final message = error.message.toLowerCase();
    if (message.contains('user_must_be_18') ||
        (error.code == '23514' && message.contains('18'))) {
      return 'You must be 18 or older to use LoveHub.';
    }
    if (message.contains('disposable_email')) {
      return 'Temporary/disposable email domains are not allowed.';
    }
  }
  return fallback;
}
