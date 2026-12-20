import 'package:flutter/material.dart';

import '../../../kanban/domain/kanban_task.dart';
import '../../domain/api_key.dart';

/// What the user chose in [CreateApiKeyDialog].
class CreateApiKeyRequest {
  const CreateApiKeyRequest({
    required this.name,
    required this.boardId,
    required this.scopes,
    required this.expiresAt,
  });

  final String name;

  /// The only board the key may reach, or null for all of the user's boards.
  final String? boardId;
  final List<String> scopes;

  /// Null when the key never expires.
  final DateTime? expiresAt;
}

/// How long a new key lasts. Keys can be revoked or given an earlier expiry
/// later, but never extended: a longer-lived key means a new key.
enum ApiKeyLifetime {
  days30('30 days', Duration(days: 30)),
  days90('90 days', Duration(days: 90)),
  year('1 year', Duration(days: 365)),
  never('Never expires', null);

  const ApiKeyLifetime(this.label, this.duration);

  final String label;
  final Duration? duration;

  DateTime? expiresFrom(DateTime now) =>
      duration == null ? null : now.add(duration!);
}

/// Asks for a new key's name, board, permissions and lifetime. Pops a
/// [CreateApiKeyRequest], or null when cancelled.
class CreateApiKeyDialog extends StatefulWidget {
  const CreateApiKeyDialog({super.key, required this.boards});

  final List<KanbanBoard> boards;

  @override
  State<CreateApiKeyDialog> createState() => _CreateApiKeyDialogState();
}

class _CreateApiKeyDialogState extends State<CreateApiKeyDialog> {
  final _nameController = TextEditingController(text: 'Website Integration');
  String? _boardId;
  bool _readOnly = false;
  ApiKeyLifetime _lifetime = ApiKeyLifetime.days90;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(
      CreateApiKeyRequest(
        name: name,
        boardId: _boardId,
        scopes: _readOnly ? const ['read'] : const ['*', 'read', 'write'],
        expiresAt: _lifetime.expiresFrom(DateTime.now()),
      ),
    );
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
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _boardId,
              decoration: const InputDecoration(
                labelText: 'Workspace Scope',
                prefixIcon: Icon(Icons.folder_shared_outlined),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All Workspaces (Full Account Access)'),
                ),
                for (final board in widget.boards)
                  DropdownMenuItem<String?>(
                    value: board.id,
                    child: Text('${board.name} (${board.boardType})'),
                  ),
              ],
              onChanged: (value) => setState(() => _boardId = value),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<bool>(
              isExpanded: true,
              initialValue: _readOnly,
              decoration: const InputDecoration(
                labelText: 'Permission Scope',
                prefixIcon: Icon(Icons.security_rounded),
              ),
              items: const [
                DropdownMenuItem(
                  value: false,
                  child: Text('Read & Write (Full management)'),
                ),
                DropdownMenuItem(
                  value: true,
                  child: Text('Read Only (List boards and tasks)'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _readOnly = value);
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<ApiKeyLifetime>(
              isExpanded: true,
              initialValue: _lifetime,
              decoration: const InputDecoration(
                labelText: 'Expires after',
                prefixIcon: Icon(Icons.event_busy_rounded),
              ),
              items: [
                for (final lifetime in ApiKeyLifetime.values)
                  DropdownMenuItem(
                    value: lifetime,
                    child: Text(lifetime.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _lifetime = value);
              },
            ),
            const SizedBox(height: 12),
            Text(
              'Send the key in the Authorization (Bearer) or X-API-Key header. '
              'Each key may make ${ApiKeyItem.defaultRateLimitPerMinute} '
              'requests a minute. An expiry cannot be '
              'extended later; create a new key instead.',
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
        FilledButton(onPressed: _submit, child: const Text('Generate Key')),
      ],
    );
  }
}
