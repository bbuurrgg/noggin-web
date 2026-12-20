import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/friendly_error_message.dart';
import '../../data/api_key_repository.dart';
import '../../domain/api_key.dart';
import '../../domain/api_key_request.dart';

/// The most recent requests made with a key, so its owner can see what it
/// did (for example before revoking a key that may have leaked).
class ApiKeyActivityDialog extends ConsumerWidget {
  const ApiKeyActivityDialog({super.key, required this.apiKey});

  final ApiKeyItem apiKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final requests = ref.watch(apiKeyRequestsProvider(apiKey.id));

    return AlertDialog(
      title: Text('Activity: ${apiKey.name}'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'The last 50 requests made with this key. History is kept for '
              '90 days. Requests refused for going over the limit are not '
              'listed.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: requests.when(
                loading:
                    () => const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                error:
                    (error, _) => Center(
                      child: Text(
                        friendlyErrorMessage(
                          error,
                          fallback: 'Could not load this key\'s activity.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                data:
                    (items) =>
                        items.isEmpty
                            ? Center(
                              child: Text(
                                'This key has not been used yet.',
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                            : ListView.separated(
                              itemCount: items.length,
                              separatorBuilder:
                                  (_, _) => const Divider(height: 1),
                              itemBuilder:
                                  (context, index) =>
                                      _RequestRow(request: items[index]),
                            ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => ref.invalidate(apiKeyRequestsProvider(apiKey.id)),
          child: const Text('Refresh'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.request});

  final ApiKeyRequest request;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final status = request.status;
    final statusColor =
        status == null
            ? colorScheme.onSurfaceVariant
            : request.succeeded
            ? AppTheme.success
            : status >= 500
            ? colorScheme.error
            : AppTheme.warning;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              request.method,
              style: textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.path,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                ),
                Text(
                  [
                    DateFormat.yMMMd().add_jms().format(request.createdAt),
                    if (request.ipAddress != null) request.ipAddress!,
                  ].join(' · '),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            status?.toString() ?? '—',
            style: textTheme.labelMedium?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
