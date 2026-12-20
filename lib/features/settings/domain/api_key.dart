/// An API key as listed in Settings. The secret itself is never stored.
class ApiKeyItem {
  const ApiKeyItem({
    required this.id,
    required this.userId,
    required this.name,
    required this.keyPrefix,
    this.boardId,
    required this.scopes,
    required this.createdAt,
    this.lastUsedAt,
    this.revokedAt,
    this.expiresAt,
    this.rateLimitPerMinute = defaultRateLimitPerMinute,
  });

  /// The limit the database gives every new key.
  static const defaultRateLimitPerMinute = 120;

  final String id;
  final String userId;
  final String name;
  final String keyPrefix;
  final String? boardId;
  final List<String> scopes;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;

  /// When the key stops working, or null if it never expires.
  final DateTime? expiresAt;

  /// Requests the key may make per minute before the API answers 429.
  final int rateLimitPerMinute;

  bool get isRevoked => revokedAt != null;

  /// Whether the key has passed its expiry at [now] (default: the current
  /// time).
  bool isExpiredAt([DateTime? now]) =>
      expiresAt != null && !expiresAt!.isAfter(now ?? DateTime.now());

  /// Whether the API accepts the key at [now].
  bool isActiveAt([DateTime? now]) => !isRevoked && !isExpiredAt(now);

  factory ApiKeyItem.fromRow(Map<String, dynamic> row) {
    return ApiKeyItem(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String? ?? 'Untitled Key',
      keyPrefix: row['key_prefix'] as String? ?? 'ngn_live_...',
      boardId: row['board_id'] as String?,
      scopes:
          (row['scopes'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          ['*'],
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now(),
      lastUsedAt:
          row['last_used_at'] != null
              ? DateTime.tryParse(row['last_used_at'].toString())
              : null,
      revokedAt:
          row['revoked_at'] != null
              ? DateTime.tryParse(row['revoked_at'].toString())
              : null,
      expiresAt:
          row['expires_at'] != null
              ? DateTime.tryParse(row['expires_at'].toString())
              : null,
      rateLimitPerMinute:
          (row['rate_limit_per_minute'] as num?)?.toInt() ??
          defaultRateLimitPerMinute,
    );
  }
}
