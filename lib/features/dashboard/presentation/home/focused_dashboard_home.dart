import 'package:flutter/material.dart';

import '../../../kanban/domain/kanban_done_stage.dart';
import '../../../kanban/domain/kanban_task.dart';
import '../screen/dashboard_view.dart';
import 'dashboard_cards.dart';
import 'dashboard_metrics.dart';
import 'dashboard_switchers.dart';

class FocusedDashboardHome extends StatelessWidget {
  const FocusedDashboardHome({
    super.key,
    required this.boards,
    required this.selectedBoard,
    required this.selectedBoardId,
    required this.tasks,
    this.stages = const [],
    required this.currentUserId,
    required this.displayName,
    required this.canEditBoard,
    required this.view,
    required this.onViewChanged,
    required this.onAddTask,
    required this.onOpenTask,
    this.onOpenChat,
    this.onOpenActivity,
  });

  final List<KanbanBoard> boards;
  final KanbanBoard? selectedBoard;
  final String selectedBoardId;
  final List<KanbanTask> tasks;

  /// The stages of the shown boards; the database marks each board's done
  /// stage.
  final List<KanbanStage> stages;
  final String? currentUserId;
  final String? displayName;
  final bool canEditBoard;
  final DashboardView view;
  final ValueChanged<DashboardView> onViewChanged;
  final VoidCallback onAddTask;
  final ValueChanged<KanbanTask> onOpenTask;
  final VoidCallback? onOpenChat;
  final VoidCallback? onOpenActivity;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final nextWeek = today.add(const Duration(days: 7));
    final projectBoardIds =
        boards
            .where((board) => board.id != demoBoardId && board.isProject)
            .map((board) => board.id)
            .toSet();
    final dashboardTasks =
        selectedBoardId == demoBoardId
            ? tasks
                .where((task) => projectBoardIds.contains(task.boardId))
                .toList()
            : tasks;
    final activeTasks =
        dashboardTasks.where((task) => !isTaskDone(task, stages)).toList();
    final myTasks =
        activeTasks
            .where(
              (task) =>
                  task.assigneeId != null && task.assigneeId == currentUserId,
            )
            .toList()
          ..sort(_taskPrioritySort);
    final overdue =
        activeTasks
            .where(
              (task) =>
                  task.dueAt != null && _dateOnly(task.dueAt!).isBefore(today),
            )
            .toList()
          ..sort(_taskPrioritySort);
    final dueSoon =
        activeTasks.where((task) {
            final dueAt = task.dueAt;
            if (dueAt == null) return false;
            final dueDate = _dateOnly(dueAt);
            return !dueDate.isBefore(today) && !dueDate.isAfter(nextWeek);
          }).toList()
          ..sort(_taskPrioritySort);
    final staleCutoff = now.subtract(const Duration(days: 7));
    final staleTasks =
        activeTasks
            .where((task) => task.updatedAt.isBefore(staleCutoff))
            .toList()
          ..sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    final needsDetails =
        activeTasks
            .where((task) => task.assigneeId == null || task.dueAt == null)
            .toList()
          ..sort(_taskPrioritySort);
    final upcomingDeadlines =
        activeTasks.where((task) => task.dueAt != null).toList()
          ..sort(_taskPrioritySort);
    final recent = [...dashboardTasks]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final boardName = selectedBoard?.name ?? 'Dashboard';
    final boardNames = {for (final board in boards) board.id: board.name};
    final focusTasks =
        [
          ...overdue,
          ...dueSoon.where(
            (task) => !overdue.any((item) => item.id == task.id),
          ),
          ...myTasks.where(
            (task) =>
                !overdue.any((item) => item.id == task.id) &&
                !dueSoon.any((item) => item.id == task.id),
          ),
        ].take(4).toList();

    final myWorkSection = DashboardTaskSection(
      title: 'My work',
      emptyText: 'No active tasks assigned to you.',
      tasks: myTasks.take(5).toList(),
      boardNames: boardNames,
      showBoardName: selectedBoardId == demoBoardId,
      onOpenTask: onOpenTask,
      minHeight: 176,
    );
    final urgentSection = DashboardTaskSection(
      title: overdue.isEmpty ? 'Due soon' : 'Overdue',
      emptyText:
          overdue.isEmpty
              ? 'Nothing due in the next 7 days.'
              : 'No overdue tasks. Nice.',
      tasks: (overdue.isEmpty ? dueSoon : overdue).take(5).toList(),
      boardNames: boardNames,
      showBoardName: selectedBoardId == demoBoardId,
      highlightOverdue: overdue.isNotEmpty,
      onOpenTask: onOpenTask,
      minHeight: 176,
    );
    final recentSection = DashboardTaskSection(
      title: 'Recently updated',
      emptyText: 'No tasks yet.',
      tasks: recent.take(6).toList(),
      boardNames: boardNames,
      showBoardName: selectedBoardId == demoBoardId,
      onOpenTask: onOpenTask,
      minHeight: 362,
    );
    final staleSection = DashboardTaskSection(
      title: 'Stale tasks',
      emptyText: 'Nothing has gone quiet for 7+ days.',
      tasks: staleTasks.take(5).toList(),
      boardNames: boardNames,
      showBoardName: selectedBoardId == demoBoardId,
      onOpenTask: onOpenTask,
      minHeight: 176,
    );
    final needsDetailsSection = DashboardTaskSection(
      title: 'Needs details',
      emptyText: 'All active tasks have an assignee and due date.',
      tasks: needsDetails.take(5).toList(),
      boardNames: boardNames,
      showBoardName: selectedBoardId == demoBoardId,
      onOpenTask: onOpenTask,
      minHeight: 176,
    );
    final upcomingDeadlinesSection = UpcomingDeadlinesCard(
      tasks: upcomingDeadlines.take(6).toList(),
      boardNames: boardNames,
      showBoardName: selectedBoardId == demoBoardId,
      onOpenTask: onOpenTask,
    );
    final stayOnTrackSection = StayOnTrackCard(
      tasks: dashboardTasks,
      stages: stages,
    );
    final calendarSection = DashboardCalendarCard(
      tasks: dashboardTasks,
      stages: stages,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 80),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_timeGreeting(DateTime.now())}, ${_displayFirstName(displayName)}',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    selectedBoardId == demoBoardId
                        ? 'Here is what needs attention across every board.'
                        : 'Here is what needs attention in $boardName.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            DashboardViewSwitcher(view: view, onChanged: onViewChanged),
          ],
        ),
        const SizedBox(height: 14),
        DashboardMetricStrip(
          metrics: [
            DashboardMetricData(
              icon: Icons.assignment_ind_rounded,
              label: 'Mine',
              value: '${myTasks.length}',
              color: Theme.of(context).colorScheme.primary,
            ),
            DashboardMetricData(
              icon: Icons.warning_amber_rounded,
              label: 'Overdue',
              value: '${overdue.length}',
              color: Colors.red.shade700,
            ),
            if (showDueSoonDashboardMetric)
              DashboardMetricData(
                icon: Icons.event_available_rounded,
                label: 'Due soon',
                value: '${dueSoon.length}',
                color: Colors.orange.shade800,
              ),
            DashboardMetricData(
              icon: Icons.task_alt_rounded,
              label: 'Active',
              value: '${activeTasks.length}',
              color: Colors.green.shade700,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (canEditBoard && selectedBoardId != demoBoardId)
              FilledButton.icon(
                onPressed: onAddTask,
                icon: const Icon(Icons.add_task_rounded),
                label: const Text('New Task'),
              ),
            if (onOpenChat != null)
              TextButton.icon(
                onPressed: onOpenChat,
                icon: const Icon(Icons.forum_rounded),
                label: const Text('Board Chat'),
              ),
            if (onOpenActivity != null)
              TextButton.icon(
                onPressed: onOpenActivity,
                icon: const Icon(Icons.history_rounded),
                label: const Text('Activity'),
              ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 860) {
              return Column(
                children: [
                  TodaysFocusCard(
                    tasks: focusTasks,
                    boardNames: boardNames,
                    showBoardName: selectedBoardId == demoBoardId,
                    onOpenTask: onOpenTask,
                  ),
                  const SizedBox(height: 10),
                  myWorkSection,
                  const SizedBox(height: 10),
                  urgentSection,
                  const SizedBox(height: 10),
                  upcomingDeadlinesSection,
                  const SizedBox(height: 10),
                  recentSection,
                  const SizedBox(height: 10),
                  staleSection,
                  const SizedBox(height: 10),
                  needsDetailsSection,
                  const SizedBox(height: 10),
                  stayOnTrackSection,
                  const SizedBox(height: 10),
                  calendarSection,
                ],
              );
            }
            if (constraints.maxWidth < 1160) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [
                        TodaysFocusCard(
                          tasks: focusTasks,
                          boardNames: boardNames,
                          showBoardName: selectedBoardId == demoBoardId,
                          onOpenTask: onOpenTask,
                        ),
                        const SizedBox(height: 10),
                        myWorkSection,
                        const SizedBox(height: 10),
                        urgentSection,
                        const SizedBox(height: 10),
                        upcomingDeadlinesSection,
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: Column(
                      children: [
                        recentSection,
                        const SizedBox(height: 10),
                        staleSection,
                        const SizedBox(height: 10),
                        needsDetailsSection,
                        const SizedBox(height: 10),
                        stayOnTrackSection,
                        const SizedBox(height: 10),
                        calendarSection,
                      ],
                    ),
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    children: [
                      TodaysFocusCard(
                        tasks: focusTasks,
                        boardNames: boardNames,
                        showBoardName: selectedBoardId == demoBoardId,
                        onOpenTask: onOpenTask,
                      ),
                      const SizedBox(height: 10),
                      myWorkSection,
                      const SizedBox(height: 10),
                      urgentSection,
                      const SizedBox(height: 10),
                      upcomingDeadlinesSection,
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: Column(
                    children: [
                      recentSection,
                      const SizedBox(height: 10),
                      staleSection,
                      const SizedBox(height: 10),
                      needsDetailsSection,
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: Column(
                    children: [
                      stayOnTrackSection,
                      const SizedBox(height: 10),
                      calendarSection,
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  static DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  static String _displayFirstName(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return 'there';
    }
    return trimmed.split(RegExp(r'\s+')).first;
  }

  static String _timeGreeting(DateTime now) {
    if (now.hour >= 5 && now.hour < 18) {
      return 'Good day';
    }
    return 'Good evening';
  }

  static int _taskPrioritySort(KanbanTask a, KanbanTask b) {
    final aDue = a.dueAt;
    final bDue = b.dueAt;
    if (aDue == null && bDue == null) {
      return b.updatedAt.compareTo(a.updatedAt);
    }
    if (aDue == null) return 1;
    if (bDue == null) return -1;
    return aDue.compareTo(bDue);
  }
}
