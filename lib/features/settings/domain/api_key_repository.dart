import 'api_key.dart';
import 'api_key_request.dart';

/// The signed-in user's API keys. The database decides what may change: a
/// key can be renamed, revoked or given an earlier expiry, nothing else.
abstract interface class ApiKeyRepository {
  /// Creates a key and returns its id together with the token, which is
  /// shown once and never stored. A null [expiresAt] means it never expires.
  Future<({String id, String token})> create({
    required String userId,
    required String name,
    required List<String> scopes,
    String? boardId,
    DateTime? expiresAt,
  });

  /// All keys of [userId], newest first, including revoked ones.
  Future<List<ApiKeyItem>> listForUser(String userId);

  /// Revokes a key. The API rejects it from the next request on.
  Future<void> revoke(String keyId);

  /// The most recent requests made with a key, newest first. The API keeps
  /// 90 days of history.
  Future<List<ApiKeyRequest>> recentRequests(String keyId, {int limit = 50});
}
