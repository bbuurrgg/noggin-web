import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/friendly_error_message.dart';
import '../../auth/data/auth_providers.dart';
import '../../kanban/data/kanban_providers.dart';
import '../../kanban/domain/kanban_task.dart';
import '../data/api_key_repository.dart';
import '../domain/api_key.dart';
import 'api_keys/api_key_activity_dialog.dart';
import 'api_keys/api_key_card.dart';
import 'api_keys/api_key_created_dialog.dart';
import 'api_keys/api_snippets_card.dart';
import 'api_keys/create_api_key_dialog.dart';

/// Settings section for REST API keys: create, list, revoke and inspect
/// keys, plus usage examples.
class ApiKeysSection extends ConsumerStatefulWidget {
  const ApiKeysSection({super.key});

  @override
  ConsumerState<ApiKeysSection> createState() => _ApiKeysSectionState();
}

class _ApiKeysSectionState extends ConsumerState<ApiKeysSection> {
  /// Tokens of keys created in this session, keyed by key id. The server
  /// never returns a token again, so these are only kept in memory.
  final Map<String, String> _sessionTokens = {};
  final Set<String> _revealedSessionKeys = {};

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final keysAsync = ref.watch(apiKeysProvider);
    final boards = ref.watch(allBoardsProvider).valueOrNull ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Developer & REST API',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Generate API keys to integrate external apps, landing pages, or automated scripts to create tasks, upload images, and read backlog items.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: () => _openCreateKeyFlow(boards),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Generate API Key'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        keysAsync.when(
          loading:
              () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
          error:
              (error, _) => Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
                child: Text(
                  friendlyErrorMessage(
                    error,
                    fallback: 'Could not load API keys.',
                  ),
                  style: TextStyle(color: colorScheme.onErrorContainer),
                ),
              ),
          data:
              (keys) =>
                  keys.isEmpty
                      ? const _NoKeys()
                      : Column(
                        children: [
                          for (final key in keys)
                            ApiKeyCard(
                              key: ValueKey(key.id),
                              apiKey: key,
                              scopeLabel: _scopeLabel(key, boards),
                              sessionToken: _sessionTokens[key.id],
                              tokenRevealed: _revealedSessionKeys.contains(
                                key.id,
                              ),
                              onToggleReveal: () => _toggleReveal(key.id),
                              onShowActivity: () => _showActivity(key),
                              onRevoke: () => _confirmRevokeKey(key),
                            ),
                        ],
                      ),
        ),
        const SizedBox(height: 20),
        const ApiSnippetsCard(),
      ],
    );
  }

  static String _scopeLabel(ApiKeyItem key, List<KanbanBoard> boards) {
    if (key.boardId == null) return 'All Workspaces (Full Account)';
    final board = boards.where((b) => b.id == key.boardId).firstOrNull;
    return 'Scoped to: ${board?.name ?? key.boardId}';
  }

  void _toggleReveal(String keyId) {
    setState(() {
      if (!_revealedSessionKeys.remove(keyId)) _revealedSessionKeys.add(keyId);
    });
  }

  Future<void> _showActivity(ApiKeyItem key) {
    return showDialog<void>(
      context: context,
      builder: (_) => ApiKeyActivityDialog(apiKey: key),
    );
  }

  Future<void> _openCreateKeyFlow(List<KanbanBoard> boards) async {
    final request = await showDialog<CreateApiKeyRequest>(
      context: context,
      builder: (_) => CreateApiKeyDialog(boards: boards),
    );
    if (request == null || !mounted) return;

    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final ({String id, String token}) created;
    try {
      created = await ref
          .read(apiKeyRepositoryProvider)
          .create(
            userId: user.id,
            name: request.name,
            boardId: request.boardId,
            scopes: request.scopes,
            expiresAt: request.expiresAt,
          );
    } catch (error) {
      _showError(error, 'Could not create API key.');
      return;
    }
    ref.invalidate(apiKeysProvider);
    if (!mounted) return;

    setState(() {
      _sessionTokens[created.id] = created.token;
      _revealedSessionKeys.add(created.id);
    });
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder:
          (_) =>
              ApiKeyCreatedDialog(token: created.token, keyName: request.name),
    );
  }

  Future<void> _confirmRevokeKey(ApiKeyItem key) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Revoke API Key?'),
            content: Text(
              'Are you sure you want to revoke "${key.name}"? Any external application or script using this key will immediately be denied access. A revoked key cannot be restored.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Revoke Key'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(apiKeyRepositoryProvider).revoke(key.id);
    } catch (error) {
      _showError(error, 'Could not revoke API key.');
      return;
    }
    ref.invalidate(apiKeysProvider);
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Key "${key.name}" revoked.')));
    }
  }

  void _showError(Object error, String fallback) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(friendlyErrorMessage(error, fallback: fallback)),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

class _NoKeys extends StatelessWidget {
  const _NoKeys();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(AppTheme.largeRadius),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(
            Icons.key_rounded,
            size: 36,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 8),
          Text(
            'No API keys yet',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Generate an API key to securely call Noggin from external websites, webhooks, or MCP tools.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
