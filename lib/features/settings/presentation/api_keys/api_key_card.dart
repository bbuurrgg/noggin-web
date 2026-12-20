import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/api_key.dart';

/// One API key in Settings: its status, a copyable prefix (or the full token
/// right after creation), what it can reach, and actions.
class ApiKeyCard extends StatelessWidget {
  const ApiKeyCard({
    super.key,
    required this.apiKey,
    required this.scopeLabel,
    required this.onShowActivity,
    required this.onRevoke,
    this.sessionToken,
    this.tokenRevealed = false,
    this.onToggleReveal,
  });

  final ApiKeyItem apiKey;

  /// What the key can reach, e.g. "All workspaces" or a board's name.
  final String scopeLabel;
  final VoidCallback onShowActivity;
  final VoidCallback onRevoke;

  /// The full token, only known in the session that created the key.
  final String? sessionToken;
  final bool tokenRevealed;
  final VoidCallback? onToggleReveal;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final active = apiKey.isActiveAt();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.largeRadius),
        border: Border.all(
          color:
              active
                  ? colorScheme.outlineVariant
                  : colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color:
                  active
                      ? colorScheme.primaryContainer
                      : colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppTheme.radius),
            ),
            child: Icon(
              Icons.vpn_key_rounded,
              size: 20,
              color:
                  active
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        apiKey.name,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration:
                              active ? null : TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusBadge(apiKey: apiKey),
                  ],
                ),
                const SizedBox(height: 6),
                _TokenField(
                  apiKey: apiKey,
                  sessionToken: sessionToken,
                  revealed: tokenRevealed,
                  onToggleReveal: onToggleReveal,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _Detail(icon: Icons.tune_rounded, text: scopeLabel),
                    _Detail(
                      icon: Icons.calendar_today_rounded,
                      text:
                          'Created ${DateFormat.yMMMd().format(apiKey.createdAt)}',
                    ),
                    _Detail(
                      icon: Icons.event_busy_rounded,
                      text: _expiryText(apiKey),
                    ),
                    _Detail(
                      icon: Icons.speed_rounded,
                      text: '${apiKey.rateLimitPerMinute} requests/min',
                    ),
                    if (apiKey.lastUsedAt != null)
                      _Detail(
                        icon: Icons.access_time_rounded,
                        text:
                            'Used ${DateFormat.yMMMd().add_jm().format(apiKey.lastUsedAt!.toLocal())}',
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: onShowActivity,
                icon: const Icon(Icons.history_rounded, size: 16),
                label: const Text('Activity'),
              ),
              if (!apiKey.isRevoked)
                TextButton.icon(
                  onPressed: onRevoke,
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.error,
                  ),
                  icon: const Icon(Icons.block_rounded, size: 16),
                  label: const Text('Revoke'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _expiryText(ApiKeyItem key) {
    final expiresAt = key.expiresAt;
    if (expiresAt == null) return 'Never expires';
    final date = DateFormat.yMMMd().format(expiresAt.toLocal());
    return key.isExpiredAt() ? 'Expired $date' : 'Expires $date';
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.apiKey});

  final ApiKeyItem apiKey;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final expiresSoon =
        apiKey.expiresAt != null &&
        apiKey.isActiveAt() &&
        apiKey.expiresAt!.difference(DateTime.now()).inDays < 7;
    final (label, color) = switch (apiKey) {
      ApiKeyItem(isRevoked: true) => ('Revoked', colorScheme.error),
      _ when apiKey.isExpiredAt() => ('Expired', colorScheme.error),
      _ when expiresSoon => ('Expires soon', AppTheme.warning),
      _ => ('Active', AppTheme.success),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _TokenField extends StatelessWidget {
  const _TokenField({
    required this.apiKey,
    required this.sessionToken,
    required this.revealed,
    required this.onToggleReveal,
  });

  final ApiKeyItem apiKey;
  final String? sessionToken;
  final bool revealed;
  final VoidCallback? onToggleReveal;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final token = sessionToken;
    final displayText =
        token == null
            ? apiKey.keyPrefix
            : revealed
            ? token
            : '${token.substring(0, 16)}••••••••••••••••';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SelectableText(
              displayText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color:
                    apiKey.isActiveAt()
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (token != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: revealed ? 'Hide key' : 'Show key',
              onPressed: onToggleReveal,
              icon: Icon(
                revealed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 16,
              ),
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: token != null ? 'Copy key' : 'Copy prefix',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: token ?? apiKey.keyPrefix));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    token != null ? 'API key copied.' : 'Key prefix copied.',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            icon: Icon(
              Icons.copy_rounded,
              size: 15,
              color: colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
