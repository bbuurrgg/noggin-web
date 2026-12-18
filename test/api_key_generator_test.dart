import 'dart:math';

import 'package:crane_task/features/settings/data/api_key_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiKeyGenerator', () {
    test('produces a prefixed 256-bit hex token', () {
      final key = ApiKeyGenerator().generate();

      expect(key.token, startsWith(ApiKeyGenerator.tokenPrefix));
      expect(
        key.token.substring(ApiKeyGenerator.tokenPrefix.length),
        matches(RegExp(r'^[0-9a-f]{64}$')),
      );
    });

    test('hash matches the server-side SHA-256 lookup', () {
      final key = ApiKeyGenerator().generate();

      expect(key.hash, ApiKeyGenerator.hashToken(key.token));
      expect(key.hash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(key.hash, isNot(contains(key.token)));
    });

    test('prefix reveals only the start of the token', () {
      final key = ApiKeyGenerator().generate();

      expect(key.prefix, '${key.token.substring(0, 16)}...');
    });

    test('generates distinct tokens', () {
      final generator = ApiKeyGenerator(random: Random(42));
      final tokens = {for (var i = 0; i < 50; i++) generator.generate().token};

      expect(tokens, hasLength(50));
    });
  });
}
