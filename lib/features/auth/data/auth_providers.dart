import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Where Supabase auth emails (password reset, sign-up confirmation) send the
/// user back to. Without this, Supabase falls back to the project's Site URL
/// (`http://localhost:3000` by default).
///
/// This URL must be listed under
/// Supabase Dashboard → Authentication → URL Configuration → Redirect URLs.
const authRedirectUrl = 'https://cranesofttechnologies.com/noggin/';

/// True after the user opens a password-reset link, until they set a new
/// password (or sign out).
final passwordRecoveryProvider = StateProvider<bool>((ref) => false);

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final authStateProvider = StreamProvider<AuthState>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return _authStateStream(client);
});

final currentUserIdProvider = Provider<String?>((ref) {
  final userId = ref.watch(
    authStateProvider.select(
      (authState) => authState.valueOrNull?.session?.user.id,
    ),
  );
  return userId ?? ref.watch(supabaseClientProvider).auth.currentUser?.id;
});

final currentUserProvider = Provider<User?>((ref) {
  ref.watch(currentUserIdProvider);
  return ref.watch(supabaseClientProvider).auth.currentUser;
});

Future<AuthState> _refreshExpiredSession(
  SupabaseClient client,
  AuthState state,
) async {
  final session = state.session ?? client.auth.currentSession;
  if (session == null || !session.isExpired) {
    return state;
  }

  final response = await client.auth.refreshSession();
  final refreshedSession = response.session ?? client.auth.currentSession;
  await client.realtime.setAuth(refreshedSession?.accessToken);
  return AuthState(AuthChangeEvent.tokenRefreshed, refreshedSession);
}

Stream<AuthState> _authStateStream(SupabaseClient client) async* {
  yield await _refreshExpiredSession(
    client,
    AuthState(AuthChangeEvent.initialSession, client.auth.currentSession),
  );

  yield* client.auth.onAuthStateChange.asyncMap(
    (state) => _refreshExpiredSession(client, state),
  );
}
