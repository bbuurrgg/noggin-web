import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/data/auth_providers.dart';
import '../domain/api_key.dart';

/// A newly minted API key. [token] is shown to the user exactly once; only
/// [hash] and [prefix] are persisted.
class GeneratedApiKey {
  const GeneratedApiKey({
    required this.token,
    required this.hash,
    required this.prefix,
  });

  final String token;
  final String hash;
  final String prefix;
}

/// Creates high-entropy API keys in the `ngn_live_<hex>` format that the REST
/// API and MCP server recognise.
class ApiKeyGenerator {
  ApiKeyGenerator({Random? random}) : _random = random ?? Random.secure();

  static const tokenPrefix = 'ngn_live_';
  static const _secretBytes = 32;
  static const _visiblePrefixLength = 16;

  final Random _random;

  GeneratedApiKey generate() {
    final secret =
        List<int>.generate(
          _secretBytes,
          (_) => _random.nextInt(256),
        ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    final token = '$tokenPrefix$secret';
    return GeneratedApiKey(
      token: token,
      hash: hashToken(token),
      prefix: '${token.substring(0, _visiblePrefixLength)}...',
    );
  }

  /// SHA-256 hex digest, matching the server-side lookup.
  static String hashToken(String token) =>
      sha256.convert(utf8.encode(token)).toString();
}

/// Persists API keys. Row-level security restricts rows to their owner.
class ApiKeyRepository {
  ApiKeyRepository(this._client, {ApiKeyGenerator? generator})
    : _generator = generator ?? ApiKeyGenerator();

  final SupabaseClient _client;
  final ApiKeyGenerator _generator;

  /// Creates a key and returns its id together with the one-time token.
  Future<({String id, String token})> create({
    required String userId,
    required String name,
    required List<String> scopes,
    String? boardId,
  }) async {
    final key = _generator.generate();
    final row =
        await _client
            .from('api_keys')
            .insert({
              'user_id': userId,
              'board_id': boardId,
              'name': name,
              'key_prefix': key.prefix,
              'key_hash': key.hash,
              'scopes': scopes,
            })
            .select('id')
            .single();
    return (id: row['id'] as String, token: key.token);
  }

  /// All keys of [userId], newest first, including revoked ones.
  Future<List<ApiKeyItem>> listForUser(String userId) async {
    final rows = await _client
        .from('api_keys')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return rows.map(ApiKeyItem.fromRow).toList();
  }

  /// Revokes a key. The API rejects it from the next request on.
  Future<void> revoke(String keyId) {
    return _client
        .from('api_keys')
        .update({'revoked_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', keyId);
  }
}

final apiKeyRepositoryProvider = Provider<ApiKeyRepository>((ref) {
  return ApiKeyRepository(ref.watch(supabaseClientProvider));
});

/// API keys of the signed-in user.
final apiKeysProvider = FutureProvider.autoDispose<List<ApiKeyItem>>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(apiKeyRepositoryProvider).listForUser(user.id);
});
