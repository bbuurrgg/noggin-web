import 'package:crane_task/features/settings/data/api_key_repository.dart';
import 'package:crane_task/features/settings/domain/api_key.dart';
import 'package:crane_task/features/settings/domain/api_key_repository.dart';
import 'package:crane_task/features/settings/domain/api_key_request.dart';
import 'package:crane_task/features/settings/presentation/api_keys_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_kanban_repository.dart';

final _now = DateTime.now();

ApiKeyItem _key(
  String id,
  String name, {
  DateTime? expiresAt,
  DateTime? revokedAt,
}) => ApiKeyItem(
  id: id,
  userId: 'u1',
  name: name,
  keyPrefix: 'ngn_live_$id...',
  scopes: const ['read'],
  createdAt: _now.subtract(const Duration(days: 40)),
  expiresAt: expiresAt,
  revokedAt: revokedAt,
);

class _FakeApiKeys implements ApiKeyRepository {
  final requested = <String>[];

  @override
  Future<List<ApiKeyRequest>> recentRequests(
    String keyId, {
    int limit = 50,
  }) async {
    requested.add(keyId);
    return [
      ApiKeyRequest(
        method: 'POST',
        path: '/api/v1/boards/b1/items',
        status: 201,
        ipAddress: '203.0.113.9',
        createdAt: _now,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('_FakeApiKeys.${invocation.memberName}');
}

Future<_FakeApiKeys> _pump(WidgetTester tester, List<ApiKeyItem> keys) async {
  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final apiKeys = _FakeApiKeys();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...testOverrides(FakeKanbanRepository()),
        apiKeyRepositoryProvider.overrideWithValue(apiKeys),
        apiKeysProvider.overrideWith((ref) async => keys),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: ApiKeysSection())),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return apiKeys;
}

void main() {
  group('ApiKeyItem', () {
    test('reads expiry and limit from a row', () {
      final key = ApiKeyItem.fromRow({
        'id': 'k1',
        'user_id': 'u1',
        'name': 'Site',
        'key_prefix': 'ngn_live_abc...',
        'scopes': ['read'],
        'created_at': '2026-12-01T00:00:00Z',
        'expires_at': '2027-03-01T00:00:00Z',
        'rate_limit_per_minute': 30,
      });

      expect(key.expiresAt, DateTime.utc(2027, 3));
      expect(key.rateLimitPerMinute, 30);
      expect(key.isActiveAt(DateTime.utc(2027, 2, 28)), isTrue);
      expect(key.isActiveAt(DateTime.utc(2027, 3)), isFalse);
    });

    test('a key without an expiry or limit never expires and gets 120', () {
      final key = ApiKeyItem.fromRow({
        'id': 'k1',
        'user_id': 'u1',
        'name': 'Site',
        'created_at': '2026-12-01T00:00:00Z',
      });

      expect(key.isExpiredAt(DateTime.utc(2100)), isFalse);
      expect(key.rateLimitPerMinute, ApiKeyItem.defaultRateLimitPerMinute);
    });
  });

  group('ApiKeysSection', () {
    testWidgets('shows each key\'s status and expiry', (tester) async {
      await _pump(tester, [
        _key('a', 'Website', expiresAt: _now.add(const Duration(days: 60))),
        _key(
          'b',
          'Old script',
          expiresAt: _now.subtract(const Duration(days: 1)),
        ),
        _key('c', 'Leaked', revokedAt: _now),
        _key('d', 'Cron job', expiresAt: _now.add(const Duration(days: 3))),
        _key('e', 'Forever'),
      ]);

      expect(find.text('Active'), findsNWidgets(2));
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Revoked'), findsOneWidget);
      expect(find.text('Expires soon'), findsOneWidget);
      expect(find.text('Never expires'), findsNWidgets(2));
      expect(find.textContaining('120 requests/min'), findsNWidgets(5));
      // Only keys that still work can be revoked.
      expect(find.text('Revoke'), findsNWidgets(4));
    });

    testWidgets('Activity lists the key\'s recent requests', (tester) async {
      final apiKeys = await _pump(tester, [_key('a', 'Website')]);

      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();

      expect(apiKeys.requested, ['a']);
      expect(find.text('Activity: Website'), findsOneWidget);
      expect(find.text('/api/v1/boards/b1/items'), findsOneWidget);
      expect(find.text('201'), findsOneWidget);
      expect(find.textContaining('203.0.113.9'), findsOneWidget);
    });

    testWidgets('the create dialog defaults to a 90-day expiry', (
      tester,
    ) async {
      await _pump(tester, const []);

      expect(find.text('No API keys yet'), findsOneWidget);
      await tester.tap(find.text('Generate API Key'));
      await tester.pumpAndSettle();

      expect(find.text('90 days'), findsOneWidget);
    });
  });
}
