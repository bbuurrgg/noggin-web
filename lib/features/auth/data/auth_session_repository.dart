import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_providers.dart';

/// Session operations the UI needs, so widgets never call the Supabase client
/// directly.
class AuthSessionRepository {
  AuthSessionRepository(this._client);

  final SupabaseClient _client;

  /// Refreshes the auth session and re-authenticates realtime channels with
  /// the new access token. Used when the app returns to the foreground.
  Future<void> refreshSession() async {
    final response = await _client.auth.refreshSession();
    final session = response.session ?? _client.auth.currentSession;
    await _client.realtime.setAuth(session?.accessToken);
  }

  Future<void> signOut() => _client.auth.signOut();
}

final authSessionRepositoryProvider = Provider<AuthSessionRepository>((ref) {
  return AuthSessionRepository(ref.watch(supabaseClientProvider));
});
