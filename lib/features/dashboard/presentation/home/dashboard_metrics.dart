import 'package:flutter/material.dart';

import '../../../kanban/domain/kanban_task.dart';

class DashboardMetricData {
  const DashboardMetricData({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
}

class DashboardMetricStrip extends StatelessWidget {
  const DashboardMetricStrip({super.key, required this.metrics});

  final List<DashboardMetricData> metrics;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 620;
            if (compact) {
              return Wrap(
                runSpacing: 6,
                children:
                    metrics
                        .map(
                          (metric) => SizedBox(
                            width: constraints.maxWidth / 2,
                            child: _DashboardMetricItem(metric: metric),
                          ),
                        )
                        .toList(),
              );
            }

            return Row(
              children: [
                for (var index = 0; index < metrics.length; index++) ...[
                  Expanded(child: _DashboardMetricItem(metric: metrics[index])),
                  if (index != metrics.length - 1)
                    SizedBox(
                      height: 34,
                      child: VerticalDivider(
                        width: 16,
                        thickness: 1,
                        color: colorScheme.outlineVariant,
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DashboardMetricItem extends StatelessWidget {
  const _DashboardMetricItem({required this.metric});

  final DashboardMetricData metric;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(metric.icon, color: metric.color, size: 16),
          const SizedBox(width: 8),
          Flexible(
            child: RichText(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.1,
                ),
                children: [
                  TextSpan(
                    text: metric.value,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                      height: 1,
                    ),
                  ),
                  TextSpan(text: '  ${metric.label}'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DashboardWorkspaceSurface extends StatelessWidget {
  const DashboardWorkspaceSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(color: theme.scaffoldBackgroundColor),
      child: child,
    );
  }
}

class DashboardTaskSection extends StatelessWidget {
  const DashboardTaskSection({
    super.key,
    required this.title,
    required this.emptyText,
    required this.tasks,
    required this.boardNames,
    required this.showBoardName,
    required this.onOpenTask,
    this.highlightOverdue = false,
    this.minHeight = 176,
  });

  final String title;
  final String emptyText;
  final List<KanbanTask> tasks;
  final Map<String, String> boardNames;
  final bool showBoardName;
  final ValueChanged<KanbanTask> onOpenTask;
  final bool highlightOverdue;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              if (tasks.isEmpty)
                DashboardEmptyState(text: emptyText)
              else
                ...tasks.map(
                  (task) => DashboardTaskTile(
                    task: task,
                    boardName: showBoardName ? boardNames[task.boardId] : null,
                    highlightOverdue: highlightOverdue,
                    onTap: () => onOpenTask(task),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardEmptyState extends StatelessWidget {
  const DashboardEmptyState({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: 18,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DashboardTaskTile extends StatelessWidget {
  const DashboardTaskTile({
    super.key,
    required this.task,
    required this.onTap,
    this.boardName,
    this.highlightOverdue = false,
  });

  final KanbanTask task;
  final String? boardName;
  final VoidCallback onTap;
  final bool highlightOverdue;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dueAt = task.dueAt;
    final dueText = dueAt == null ? null : 'Due ${_formatDate(dueAt)}';
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Icon(
        Icons.radio_button_unchecked_rounded,
        size: 18,
        color: highlightOverdue ? colorScheme.error : colorScheme.primary,
      ),
      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [if (boardName != null) boardName, task.status].join(' - '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing:
          dueText == null
              ? null
              : SizedBox(
                width: 92,
                child: Text(
                  dueText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color:
                        highlightOverdue
                            ? colorScheme.error
                            : colorScheme.onSurfaceVariant,
                    fontWeight:
                        highlightOverdue ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }
}
