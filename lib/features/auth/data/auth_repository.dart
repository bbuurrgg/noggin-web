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
  /// Usernames go through the `username-sign-in` Edge Function, which finds
  /// the email on the server and never sends it to the device. Throws
  /// [AuthException] for any failure; an unknown username and a wrong
  /// password give the same error.
  Future<void> signIn({
    required String identity,
    required String password,
  }) async {
    if (identity.contains('@')) {
      await _auth.signInWithPassword(email: identity, password: password);
      return;
    }
    await _signInWithUsername(identity, password);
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

  Future<void> _signInWithUsername(String username, String password) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke(
        'username-sign-in',
        body: {'username': username, 'password': password},
      );
    } on FunctionException catch (error) {
      throw _usernameSignInError(error);
    }
    final data = response.data;
    final refreshToken = data is Map ? data['refresh_token'] : null;
    if (refreshToken is! String || refreshToken.isEmpty) {
      throw const AuthException('Could not complete sign in.');
    }
    await _auth.setSession(refreshToken);
  }

  static AuthException _usernameSignInError(FunctionException error) {
    final details = error.details;
    final code = details is Map ? details['error'] : null;
    return switch (code) {
      'too_many_attempts' => const AuthException(
        'Too many sign-in attempts. Wait 15 minutes and try again.',
        statusCode: '429',
        code: 'too_many_attempts',
      ),
      'email_not_confirmed' => const AuthException(
        'Email not confirmed',
        statusCode: '400',
        code: 'email_not_confirmed',
      ),
      'invalid_credentials' => const AuthException(
        'Invalid login credentials',
        statusCode: '400',
        code: 'invalid_credentials',
      ),
      _ => AuthException(
        'Could not complete sign in.',
        statusCode: '${error.status}',
      ),
    };
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(supabaseClientProvider));
});
