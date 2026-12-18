import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/google_drive_config.dart';
import 'auth_providers.dart';

/// Result of a sign-up: whether the user still has to confirm their email.
enum SignUpOutcome { signedIn, confirmationRequired }

/// Every authentication operation the UI performs. Widgets talk to this
/// class, never to the Supabase client.
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  Future<SignUpOutcome> signUp({
    required String email,
    required String password,
    required String username,
  }) async {
    await _auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: authRedirectUrl,
      data: {'username': username.toLowerCase(), 'display_name': username},
    );
    return _auth.currentUser == null
        ? SignUpOutcome.confirmationRequired
        : SignUpOutcome.signedIn;
  }

  /// Signs in with an email address or a username.
  ///
  /// Throws [AuthException] for any failure, including an unknown username,
  /// so callers can show one generic message and not reveal which part was
  /// wrong.
  Future<void> signIn({
    required String identity,
    required String password,
  }) async {
    final email = await _emailForIdentity(identity);
    if (email == null || email.isEmpty) {
      throw const AuthException('Invalid login credentials');
    }
    await _auth.signInWithPassword(email: email, password: password);
  }

  /// Sends a reset link. Errors are swallowed on purpose: the UI always
  /// reports success so it cannot be used to discover registered emails.
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.resetPasswordForEmail(email, redirectTo: authRedirectUrl);
    } on Object {
      // Intentionally ignored; see above.
    }
  }

  Future<void> updatePassword(String password) =>
      _auth.updateUser(UserAttributes(password: password));

  /// Refreshes the session and re-authenticates realtime channels with the
  /// new access token. Used when the app returns to the foreground.
  Future<void> refreshSession() async {
    final response = await _auth.refreshSession();
    final session = response.session ?? _auth.currentSession;
    await _client.realtime.setAuth(session?.accessToken);
  }

  Future<void> signOut() => _auth.signOut();

  /// Opens Google sign-in to link a Google identity with Drive read access.
  /// Returns false if the browser could not be opened.
  Future<bool> linkGoogleDrive() {
    return _auth.linkIdentity(
      OAuthProvider.google,
      redirectTo: GoogleDriveConfig.oauthRedirectUrl,
      scopes: GoogleDriveConfig.oauthScopes,
      queryParams: GoogleDriveConfig.oauthQueryParams,
    );
  }

  Future<String?> _emailForIdentity(String identity) async {
    if (identity.contains('@')) return identity;
    final email = await _client.rpc<dynamic>(
      'login_email_for_username',
      params: {'target_username': identity},
    );
    return email as String?;
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(supabaseClientProvider));
});
