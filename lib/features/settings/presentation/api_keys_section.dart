import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/friendly_error_message.dart';
import '../../auth/data/auth_providers.dart';
import '../../kanban/data/kanban_providers.dart';
import '../../kanban/domain/kanban_task.dart';
import '../data/api_key_repository.dart';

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
  });

  final String id;
  final String userId;
  final String name;
  final String keyPrefix;
  final String? boardId;
  final List<String> scopes;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;

  bool get isRevoked => revokedAt != null;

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
    );
  }
}

final apiKeysProvider = FutureProvider.autoDispose<List<ApiKeyItem>>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) {
    return [];
  }

  final response = await ref
      .watch(supabaseClientProvider)
      .from('api_keys')
      .select()
      .eq('user_id', user.id)
      .order('created_at', ascending: false);

  final rows = (response as List<dynamic>).cast<Map<String, dynamic>>();
  return rows.map(ApiKeyItem.fromRow).toList();
});

class _CreateKeyFormResult {
  const _CreateKeyFormResult({
    required this.name,
    required this.boardId,
    required this.scopes,
  });

  final String name;
  final String? boardId;
  final List<String> scopes;
}

class _GeneratedKeyResult {
  const _GeneratedKeyResult({
    required this.id,
    required this.token,
    required this.name,
  });

  final String id;
  final String token;
  final String name;
}

class ApiKeysSection extends ConsumerStatefulWidget {
  const ApiKeysSection({super.key});

  @override
  ConsumerState<ApiKeysSection> createState() => _ApiKeysSectionState();
}

class _ApiKeysSectionState extends ConsumerState<ApiKeysSection> {
  int _selectedSnippetIndex = 0;
  final Map<String, String> _sessionTokens = {};
  final Set<String> _revealedSessionKeys = {};

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final keysAsync = ref.watch(apiKeysProvider);
    final boardsAsync = ref.watch(allBoardsProvider);
    final boards = boardsAsync.valueOrNull ?? const [];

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
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Generate API keys to integrate external apps, landing pages, or automated scripts to create tasks, upload images, and read backlog items.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  friendlyErrorMessage(
                    error,
                    fallback: 'Could not load API keys.',
                  ),
                  style: TextStyle(color: colorScheme.onErrorContainer),
                ),
              ),
          data: (keys) {
            if (keys.isEmpty) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.3,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.key_rounded,
                      size: 36,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No API keys yet',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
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

            return Column(
              children:
                  keys.map((key) {
                    final board =
                        boards.where((b) => b.id == key.boardId).firstOrNull;
                    final boardScopeText =
                        key.boardId == null
                            ? 'All Workspaces (Full Account)'
                            : 'Scoped to: ${board?.name ?? key.boardId}';

                    final sessionToken = _sessionTokens[key.id];
                    final isRevealed = _revealedSessionKeys.contains(key.id);
                    final displayText =
                        sessionToken != null
                            ? (isRevealed
                                ? sessionToken
                                : '${sessionToken.substring(0, 16)}••••••••••••••••')
                            : key.keyPrefix;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color:
                              key.isRevoked
                                  ? colorScheme.outlineVariant.withValues(
                                    alpha: 0.4,
                                  )
                                  : colorScheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color:
                                  key.isRevoked
                                      ? colorScheme.surfaceContainerHighest
                                      : colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.vpn_key_rounded,
                              size: 20,
                              color:
                                  key.isRevoked
                                      ? colorScheme.onSurfaceVariant
                                      : colorScheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      key.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        decoration:
                                            key.isRevoked
                                                ? TextDecoration.lineThrough
                                                : null,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (key.isRevoked)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colorScheme.error.withValues(
                                            alpha: 0.1,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          'Revoked',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: colorScheme.error,
                                          ),
                                        ),
                                      )
                                    else
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.green.withValues(
                                            alpha: 0.1,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: const Text(
                                          'Active',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.green,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                // Key display row with copy and reveal buttons
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.4),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: colorScheme.outlineVariant
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: SelectableText(
                                          displayText,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall?.copyWith(
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w600,
                                            color:
                                                key.isRevoked
                                                    ? colorScheme
                                                        .onSurfaceVariant
                                                    : colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (sessionToken != null) ...[
                                        InkWell(
                                          onTap: () {
                                            setState(() {
                                              if (isRevealed) {
                                                _revealedSessionKeys.remove(
                                                  key.id,
                                                );
                                              } else {
                                                _revealedSessionKeys.add(
                                                  key.id,
                                                );
                                              }
                                            });
                                          },
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(4),
                                            child: Icon(
                                              isRevealed
                                                  ? Icons
                                                      .visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                              size: 16,
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      InkWell(
                                        onTap: () {
                                          final textToCopy =
                                              sessionToken ?? key.keyPrefix;
                                          Clipboard.setData(
                                            ClipboardData(text: textToCopy),
                                          );
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                sessionToken != null
                                                    ? 'Full API key copied to clipboard!'
                                                    : 'Key prefix copied to clipboard!',
                                              ),
                                              duration: const Duration(
                                                seconds: 2,
                                              ),
                                            ),
                                          );
                                        },
                                        borderRadius: BorderRadius.circular(4),
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.copy_rounded,
                                                size: 15,
                                                color: colorScheme.primary,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                sessionToken != null
                                                    ? 'Copy Key'
                                                    : 'Copy Prefix',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: colorScheme.primary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.tune_rounded,
                                          size: 13,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          boardScopeText,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.calendar_today_rounded,
                                          size: 13,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Created ${DateFormat.yMMMd().format(key.createdAt)}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (key.lastUsedAt != null)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.access_time_rounded,
                                            size: 13,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Used ${DateFormat.yMMMd().add_jm().format(key.lastUsedAt!)}',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (!key.isRevoked)
                            OutlinedButton.icon(
                              onPressed: () => _confirmRevokeKey(key),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colorScheme.error,
                                side: BorderSide(
                                  color: colorScheme.error.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                              icon: const Icon(Icons.block_rounded, size: 16),
                              label: const Text('Revoke'),
                            ),
                        ],
                      ),
                    );
                  }).toList(),
            );
          },
        ),
        const SizedBox(height: 20),
        _buildCodeSnippetsCard(context, colorScheme),
      ],
    );
  }

  Widget _buildCodeSnippetsCard(BuildContext context, ColorScheme colorScheme) {
    final snippets = [
      _CodeSnippet(
        title: '1. Create Story',
        curl:
            '''curl -X POST "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/stories" \\
  -H "Authorization: Bearer YOUR_API_KEY" \\
  -H "Content-Type: application/json" \\
  -d '{
    "title": "Customer feedback widget",
    "description": "User requested export to PDF",
    "story_points": 3,
    "acceptance_criteria": ["PDF matches export design", "Handles UTF-8"]
  }\'''',
        js: '''const response = await fetch("http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/stories", {
  method: "POST",
  headers: {
    "Authorization": "Bearer YOUR_API_KEY",
    "Content-Type": "application/json"
  },
  body: JSON.stringify({
    title: "Customer feedback widget",
    description: "User requested export to PDF",
    story_points: 3,
    acceptance_criteria: ["PDF matches export design", "Handles UTF-8"]
  })
});
const data = await response.json();
console.log("Story created:", data.item.id);''',
      ),
      _CodeSnippet(
        title: '2. Upload Image (Pre-save)',
        curl: '''# Upload an image before creating the task to get a hosted URL
curl -X POST "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/uploads" \\
  -H "Authorization: Bearer YOUR_API_KEY" \\
  -H "Content-Type: application/json" \\
  -d '{
    "fileName": "screenshot.png",
    "base64": "iVBORw0KGgoAAAANSUhEUgAA...",
    "mimeType": "image/png"
  }\'''',
        js: '''// Read file from an HTML <input type="file"> and upload
const reader = new FileReader();
reader.onload = async () => {
  const base64Data = reader.result.split(",")[1];
  const uploadRes = await fetch("http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/uploads", {
    method: "POST",
    headers: {
      "Authorization": "Bearer YOUR_API_KEY",
      "Content-Type": "application/json"
    },
    body: JSON.stringify({
      fileName: file.name,
      base64: base64Data,
      mimeType: file.type
    })
  });
  const { url } = await uploadRes.json();
  console.log("Uploaded image URL:", url);
};
reader.readAsDataURL(file);''',
      ),
      _CodeSnippet(
        title: '3. List Backlog Items',
        curl:
            '''curl -X GET "http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/items?item_type=story" \\
  -H "Authorization: Bearer YOUR_API_KEY"''',
        js: '''const res = await fetch("http://localhost:3000/api/v1/boards/YOUR_BOARD_ID/items?item_type=story", {
  headers: {
    "Authorization": "Bearer YOUR_API_KEY"
  }
});
const { items } = await res.json();
console.log("Backlog stories:", items);''',
      ),
    ];

    final current = snippets[_selectedSnippetIndex];

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.terminal_rounded,
                size: 20,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'API Integration Quick Reference',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: List.generate(
                  snippets.length,
                  (index) => ButtonSegment(
                    value: index,
                    label: Text(
                      snippets[index].title,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                selected: {_selectedSnippetIndex},
                onSelectionChanged: (set) {
                  setState(() => _selectedSnippetIndex = set.single);
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SnippetCodeBlock(language: 'cURL', code: current.curl),
          const SizedBox(height: 10),
          _SnippetCodeBlock(language: 'JavaScript fetch()', code: current.js),
        ],
      ),
    );
  }

  Future<void> _openCreateKeyFlow(List<KanbanBoard> boards) async {
    final formResult = await showDialog<_CreateKeyFormResult>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => _CreateKeyDialog(boards: boards),
    );

    if (formResult == null || !mounted) {
      return;
    }

    final generated = await _generateAndSaveKey(
      name: formResult.name,
      boardId: formResult.boardId,
      scopes: formResult.scopes,
    );

    if (generated != null && mounted) {
      setState(() {
        _sessionTokens[generated.id] = generated.token;
        _revealedSessionKeys.add(generated.id);
      });

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder:
            (ctx) => _TokenCreatedDialog(
              token: generated.token,
              keyName: generated.name,
            ),
      );
    }
  }

  Future<_GeneratedKeyResult?> _generateAndSaveKey({
    required String name,
    required String? boardId,
    required List<String> scopes,
  }) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return null;

    try {
      final created = await ApiKeyRepository(
        ref.read(supabaseClientProvider),
      ).create(userId: user.id, boardId: boardId, name: name, scopes: scopes);
      final fullToken = created.token;
      final keyId = created.id;

      ref.invalidate(apiKeysProvider);
      return _GeneratedKeyResult(id: keyId, token: fullToken, name: name);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: 'Could not create API key.'),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      return null;
    }
  }

  Future<void> _confirmRevokeKey(ApiKeyItem key) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogCtx) => AlertDialog(
            title: const Text('Revoke API Key?'),
            content: Text(
              'Are you sure you want to revoke "${key.name}"? Any external application or script using this key will immediately be denied access.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                child: const Text('Revoke Key'),
              ),
            ],
          ),
    );

    if (confirmed == true && mounted) {
      try {
        await ref
            .read(supabaseClientProvider)
            .from('api_keys')
            .update({'revoked_at': DateTime.now().toIso8601String()})
            .eq('id', key.id);

        ref.invalidate(apiKeysProvider);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Key "${key.name}" revoked.')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                friendlyErrorMessage(e, fallback: 'Could not revoke API key.'),
              ),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
      }
    }
  }
}

class _CreateKeyDialog extends StatefulWidget {
  const _CreateKeyDialog({required this.boards});

  final List<KanbanBoard> boards;

  @override
  State<_CreateKeyDialog> createState() => _CreateKeyDialogState();
}

class _CreateKeyDialogState extends State<_CreateKeyDialog> {
  final _nameController = TextEditingController(text: 'Website Integration');
  String? _selectedBoardId;
  String _selectedPermission = '*';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      title: const Text('Generate API Key'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Key Name / Description',
                hintText: 'e.g. Website Contact Form, Mobile Webhook',
                prefixIcon: Icon(Icons.label_outline_rounded),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              initialValue: _selectedBoardId,
              decoration: const InputDecoration(
                labelText: 'Workspace Scope',
                prefixIcon: Icon(Icons.folder_shared_outlined),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All Workspaces (Full Account Access)'),
                ),
                ...widget.boards.map(
                  (b) => DropdownMenuItem<String?>(
                    value: b.id,
                    child: Text('${b.name} (${b.boardType})'),
                  ),
                ),
              ],
              onChanged: (val) {
                setState(() => _selectedBoardId = val);
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedPermission,
              decoration: const InputDecoration(
                labelText: 'Permission Scope',
                prefixIcon: Icon(Icons.security_rounded),
              ),
              items: const [
                DropdownMenuItem(
                  value: '*',
                  child: Text('Read & Write (Full management)'),
                ),
                DropdownMenuItem(
                  value: 'read',
                  child: Text('Read Only (List boards and tasks)'),
                ),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _selectedPermission = val);
                }
              },
            ),
            const SizedBox(height: 12),
            Text(
              'The key will authenticate requests using the Bearer or X-API-Key header.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) return;

            Navigator.of(context).pop(
              _CreateKeyFormResult(
                name: name,
                boardId: _selectedBoardId,
                scopes:
                    _selectedPermission == '*'
                        ? ['*', 'read', 'write']
                        : ['read'],
              ),
            );
          },
          child: const Text('Generate Key'),
        ),
      ],
    );
  }
}

class _TokenCreatedDialog extends StatefulWidget {
  const _TokenCreatedDialog({required this.token, required this.keyName});

  final String token;
  final String keyName;

  @override
  State<_TokenCreatedDialog> createState() => _TokenCreatedDialogState();
}

class _TokenCreatedDialogState extends State<_TokenCreatedDialog> {
  bool _copied = false;
  bool _revealed = true;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      icon: const Icon(
        Icons.check_circle_rounded,
        color: Colors.green,
        size: 44,
      ),
      title: Text('API Key Generated: ${widget.keyName}'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.amber.shade900,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Copy this key now. It is stored in memory during your active session, but for security, the full secret cannot be retrieved from the server once closed.',
                      style: TextStyle(
                        color: Colors.amber.shade900,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Your API Key:',
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      _revealed
                          ? widget.token
                          : '${widget.token.substring(0, 16)}••••••••••••••••',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _revealed ? 'Hide key' : 'Show key',
                    icon: Icon(
                      _revealed
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _revealed = !_revealed),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      _copied ? Colors.green.shade700 : colorScheme.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: widget.token));
                  setState(() => _copied = true);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('API key copied to clipboard!'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
                icon: Icon(
                  _copied ? Icons.check_rounded : Icons.copy_rounded,
                  size: 18,
                ),
                label: Text(
                  _copied ? 'Copied to Clipboard!' : 'Copy API Key',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('I Have Saved My Key'),
        ),
      ],
    );
  }
}

class _CodeSnippet {
  const _CodeSnippet({
    required this.title,
    required this.curl,
    required this.js,
  });

  final String title;
  final String curl;
  final String js;
}

class _SnippetCodeBlock extends StatelessWidget {
  const _SnippetCodeBlock({required this.language, required this.code});

  final String language;
  final String code;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color:
            Theme.of(context).brightness == Brightness.dark
                ? Colors.black26
                : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                language,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.primary,
                ),
              ),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: code));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$language snippet copied!'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Copy',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            code,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
