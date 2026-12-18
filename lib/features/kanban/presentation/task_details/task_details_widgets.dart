import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../task_card/task_visuals.dart';

class TaskDetailChip extends StatelessWidget {
  const TaskDetailChip({
    super.key,
    required this.icon,
    required this.label,
    this.color,
    this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final chip = TaskOutlineLabel(icon: icon, label: label, color: color);

    if (onTap == null) {
      return chip;
    }

    return Tooltip(
      message: tooltip ?? 'Click to edit',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

class TaskDetailsSection extends StatelessWidget {
  const TaskDetailsSection({
    super.key,
    required this.title,
    required this.child,
    this.expanded,
    this.onExpansionChanged,
  });

  final String title;
  final Widget child;
  final bool? expanded;
  final ValueChanged<bool>? onExpansionChanged;

  @override
  Widget build(BuildContext context) {
    final isCollapsible = expanded != null && onExpansionChanged != null;
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius + 2),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap:
                    isCollapsible
                        ? () => onExpansionChanged!(!expanded!)
                        : null,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    if (isCollapsible)
                      Icon(
                        expanded!
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
              if (!isCollapsible || expanded!) ...[
                const SizedBox(height: 12),
                child,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class TaskMetaTile extends StatelessWidget {
  const TaskMetaTile({
    super.key,
    required this.width,
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.trailing,
  });

  final double width;
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: onTap != null ? Theme.of(context).colorScheme.primary : null,
            decoration: onTap != null ? TextDecoration.underline : null,
          ),
        ),
      ],
    );

    final textWidget =
        onTap == null
            ? Expanded(child: textColumn)
            : Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: textColumn,
                ),
              ),
            );

    final tileContent = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        textWidget,
        if (trailing != null) ...[const SizedBox(width: 4), trailing!],
      ],
    );

    return SizedBox(width: width, child: tileContent);
  }
}

class TaskCommentTile extends StatelessWidget {
  const TaskCommentTile({
    super.key,
    required this.body,
    required this.author,
    required this.createdAt,
    this.canDelete = false,
    this.onDelete,
  });

  final String body;
  final String author;
  final DateTime createdAt;
  final bool canDelete;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    author,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    formatTaskDateTime(createdAt),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                body,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.35),
              ),
            ],
          ),
        ),
        if (canDelete && onDelete != null)
          IconButton(
            tooltip: 'Delete comment',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: onDelete,
          ),
      ],
    );
  }
}

/// Hairline-bordered label with an optional coloured icon; replaces Material
/// chips in the task sheets.
class TaskOutlineLabel extends StatelessWidget {
  const TaskOutlineLabel({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(AppTheme.radius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color ?? colorScheme.onSurfaceVariant),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: color ?? colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
