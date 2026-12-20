import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/data/auth_providers.dart';
import '../domain/api_key.dart';
import '../domain/api_key_repository.dart';
import '../domain/api_key_request.dart';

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

/// API keys in Supabase. Row-level security limits rows to their owner, and
/// a trigger limits what the owner may change.
class SupabaseApiKeyRepository implements ApiKeyRepository {
  SupabaseApiKeyRepository(this._client, {ApiKeyGenerator? generator})
    : _generator = generator ?? ApiKeyGenerator();

  final SupabaseClient _client;
  final ApiKeyGenerator _generator;

  @override
  Future<({String id, String token})> create({
    required String userId,
    required String name,
    required List<String> scopes,
    String? boardId,
    DateTime? expiresAt,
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
              'expires_at': expiresAt?.toUtc().toIso8601String(),
            })
            .select('id')
            .single();
    return (id: row['id'] as String, token: key.token);
  }

  @override
  Future<List<ApiKeyItem>> listForUser(String userId) async {
    final rows = await _client
        .from('api_keys')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return rows.map(ApiKeyItem.fromRow).toList();
  }

  @override
  Future<void> revoke(String keyId) {
    return _client
        .from('api_keys')
        .update({'revoked_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', keyId);
  }

  @override
  Future<List<ApiKeyRequest>> recentRequests(
    String keyId, {
    int limit = 50,
  }) async {
    final rows = await _client
        .from('api_key_requests')
        .select('method, path, status, ip_address, created_at')
        .eq('key_id', keyId)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(ApiKeyRequest.fromRow).toList();
  }
}

final apiKeyRepositoryProvider = Provider<ApiKeyRepository>((ref) {
  return SupabaseApiKeyRepository(ref.watch(supabaseClientProvider));
});

/// API keys of the signed-in user.
final apiKeysProvider = FutureProvider.autoDispose<List<ApiKeyItem>>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.watch(apiKeyRepositoryProvider).listForUser(user.id);
});

/// Recent requests made with one key, newest first.
final apiKeyRequestsProvider = FutureProvider.autoDispose
    .family<List<ApiKeyRequest>, String>((ref, keyId) {
      return ref.watch(apiKeyRepositoryProvider).recentRequests(keyId);
    });
