import 'package:flutter/material.dart';

import '../../../kanban/domain/kanban_task.dart';
import 'dashboard_metrics.dart';

class StayOnTrackCard extends StatelessWidget {
  const StayOnTrackCard({super.key, required this.tasks});

  final List<KanbanTask> tasks;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final total = tasks.length;
    final completed = tasks.where(_isDone).length;
    final progress = total == 0 ? 0.0 : completed / total;
    final percent = (progress * 100).round();

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 138),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stay on track',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      total == 0
                          ? 'Create your first task to start tracking progress.'
                          : progress >= 0.75
                          ? "You're doing great."
                          : 'Keep moving through the active work.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$completed of $total tasks completed',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 72,
                height: 72,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 72,
                      height: 72,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 7,
                        strokeCap: StrokeCap.round,
                        backgroundColor: colorScheme.surfaceContainerHighest,
                      ),
                    ),
                    Text(
                      '$percent%',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static bool _isDone(KanbanTask task) {
    final status = task.status.toLowerCase();
    return status == 'done' ||
        status == 'complete' ||
        status == 'completed' ||
        status.contains('done');
  }
}

class DashboardCalendarCard extends StatelessWidget {
  const DashboardCalendarCard({super.key, required this.tasks});

  final List<KanbanTask> tasks;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final today = DateTime(now.year, now.month, now.day);
    final firstVisible = monthStart.subtract(
      Duration(days: monthStart.weekday % DateTime.daysPerWeek),
    );
    final dueDays = <DateTime>{};
    final overdueDays = <DateTime>{};

    for (final task in tasks) {
      final dueAt = task.dueAt;
      if (dueAt == null || _isDone(task)) continue;
      final day = DateTime(dueAt.year, dueAt.month, dueAt.day);
      dueDays.add(day);
      if (day.isBefore(today)) {
        overdueDays.add(day);
      }
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 278),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Calendar',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    _formatMonth(now),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children:
                    const ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                        .map(
                          (day) => Expanded(
                            child: Center(
                              child: Text(
                                day,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
              ),
              const SizedBox(height: 8),
              ...List.generate(6, (weekIndex) {
                return Padding(
                  padding: EdgeInsets.only(top: weekIndex == 0 ? 0 : 4),
                  child: Row(
                    children: List.generate(7, (dayIndex) {
                      final date = firstVisible.add(
                        Duration(days: weekIndex * 7 + dayIndex),
                      );
                      final day = DateTime(date.year, date.month, date.day);

                      return Expanded(
                        child: _CalendarDayCell(
                          day: date.day,
                          muted: date.month != now.month,
                          selected: day == today,
                          hasDueTask: dueDays.contains(day),
                          overdue: overdueDays.contains(day),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  static bool _isDone(KanbanTask task) {
    final status = task.status.toLowerCase();
    return status == 'done' ||
        status == 'complete' ||
        status == 'completed' ||
        status.contains('done');
  }

  static String _formatMonth(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.day,
    required this.muted,
    required this.selected,
    required this.hasDueTask,
    required this.overdue,
  });

  final int day;
  final bool muted;
  final bool selected;
  final bool hasDueTask;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground =
        selected
            ? colorScheme.onPrimary
            : muted
            ? colorScheme.onSurfaceVariant.withValues(alpha: 0.45)
            : colorScheme.onSurface;

    return SizedBox(
      height: 30,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: selected ? colorScheme.primary : Colors.transparent,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              '$day',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: foreground,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w600,
              ),
            ),
          ),
          if (hasDueTask)
            Positioned(
              bottom: 1,
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: overdue ? colorScheme.error : colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class UpcomingDeadlinesCard extends StatelessWidget {
  const UpcomingDeadlinesCard({
    super.key,
    required this.tasks,
    required this.boardNames,
    required this.showBoardName,
    required this.onOpenTask,
  });

  final List<KanbanTask> tasks;
  final Map<String, String> boardNames;
  final bool showBoardName;
  final ValueChanged<KanbanTask> onOpenTask;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 176),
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
                'Upcoming deadlines',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              if (tasks.isEmpty)
                const DashboardEmptyState(text: 'No dated active tasks.')
              else
                ...tasks.map(
                  (task) => _DeadlineTimelineTile(
                    task: task,
                    boardName: showBoardName ? boardNames[task.boardId] : null,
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

class _DeadlineTimelineTile extends StatelessWidget {
  const _DeadlineTimelineTile({
    required this.task,
    required this.onTap,
    this.boardName,
  });

  final KanbanTask task;
  final String? boardName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dueAt = task.dueAt!;
    final today = DateTime.now();
    final label = _deadlineLabel(dueAt, today);
    final overdue = _dateOnly(
      dueAt,
    ).isBefore(DateTime(today.year, today.month, today.day));

    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(horizontal: -4, vertical: -3),
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Icon(
        Icons.event_rounded,
        size: 18,
        color: overdue ? colorScheme.error : colorScheme.primary,
      ),
      title: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [if (boardName != null) boardName, task.status].join(' - '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: SizedBox(
        width: 92,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.right,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: overdue ? colorScheme.error : colorScheme.onSurfaceVariant,
            fontWeight: overdue ? FontWeight.w600 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  static DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  static String _deadlineLabel(DateTime dueAt, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final dueDate = _dateOnly(dueAt);
    final days = dueDate.difference(today).inDays;
    if (days < 0) return 'Overdue';
    if (days == 0) return 'Today';
    if (days == 1) return 'Tomorrow';
    if (days <= 7) return 'This week';
    return _formatDate(dueAt);
  }

  static String _formatDate(DateTime date) {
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

class TodaysFocusCard extends StatelessWidget {
  const TodaysFocusCard({
    super.key,
    required this.tasks,
    required this.boardNames,
    required this.showBoardName,
    required this.onOpenTask,
  });

  final List<KanbanTask> tasks;
  final Map<String, String> boardNames;
  final bool showBoardName;
  final ValueChanged<KanbanTask> onOpenTask;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 176),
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
                "Today's focus",
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              if (tasks.isEmpty)
                const DashboardEmptyState(
                  text: 'No dated priorities right now.',
                )
              else
                ...tasks.map(
                  (task) => DashboardTaskTile(
                    task: task,
                    boardName: showBoardName ? boardNames[task.boardId] : null,
                    highlightOverdue: _isOverdue(task),
                    onTap: () => onOpenTask(task),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static bool _isOverdue(KanbanTask task) {
    final dueAt = task.dueAt;
    if (dueAt == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(dueAt.year, dueAt.month, dueAt.day).isBefore(today);
  }
}

class DashboardLoading extends StatelessWidget {
  const DashboardLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('images/logo_256.png', height: 56),
          const SizedBox(height: 20),
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Loading workspace',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
