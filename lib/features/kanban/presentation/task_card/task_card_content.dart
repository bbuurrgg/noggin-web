import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../drive_links/data/google_drive_url_parser.dart';
import '../../domain/kanban_task.dart';
import '../attachments/attachment_image.dart';
import '../kanban_board.dart';
import '../task_details/task_details_sheet.dart';
import '../task_editor_sheet.dart';
import 'task_visuals.dart';

class TaskCardContent extends StatelessWidget {
  const TaskCardContent({
    super.key,
    required this.task,
    required this.canDrag,
    this.parentStoryLabel,
    this.parentItemId,
    this.parentIsEpic = false,
    this.childTaskTotal = 0,
    this.childTaskDone = 0,
    this.isReadyToResolve = false,
    this.boardTasks = const [],
    this.showStatus = false,
  });

  final KanbanTask task;
  final bool canDrag;
  final String? parentStoryLabel;
  final String? parentItemId;
  final bool parentIsEpic;
  final int childTaskTotal;
  final int childTaskDone;

  /// Whether the database says this story or epic is ready to resolve.
  final bool isReadyToResolve;
  final List<KanbanTask> boardTasks;

  /// Shows the item's status; off on the board, where the column says it.
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final visibleDescription = GoogleDriveUrlParser.removeDriveUrls(
      task.description ?? '',
    );
    final hasDescription = visibleDescription.isNotEmpty;
    final dueAt = task.dueAt;
    final isOverdue =
        dueAt != null &&
        DateTime(dueAt.year, dueAt.month, dueAt.day).isBefore(
          DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          ),
        );
    final totalCriteria = task.acceptanceCriteria.length;
    final completedCriteria =
        task.acceptanceCriteria.where((c) => c.isCompleted).length;
    final isStoryReady = task.isStory && isReadyToResolve;
    final isEpicReady = task.isEpic && isReadyToResolve;

    final colorScheme = Theme.of(context).colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final readyColor = const Color(0xFF16A34A);
    final typeColor =
        task.isEpic
            ? epicAccentColor
            : task.isStory
            ? storyAccentColor
            : task.isBug
            ? bugAccentColor
            : muted;
    final normalizedPriority = TaskPriority.normalize(task.priority);
    final isPressingPriority =
        normalizedPriority == TaskPriority.high ||
        normalizedPriority == TaskPriority.urgent;
    final hasProgress =
        (task.isStory || task.isEpic) &&
        (totalCriteria > 0 || childTaskTotal > 0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  task.title,
                  style: Theme.of(context).textTheme.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (canDrag) ...[
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Long-press and drag to move',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      size: 16,
                      color: colorScheme.outline,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (hasDescription) ...[
            const SizedBox(height: 4),
            Text(
              visibleDescription,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (task.attachmentUrls.isNotEmpty) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: AttachmentImage(
                url: task.attachmentUrls.first,
                height: 110,
                width: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    height: 110,
                    width: double.infinity,
                    color: colorScheme.surfaceContainerHighest,
                    child: const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                },
                errorBuilder:
                    (context, error, stackTrace) => Container(
                      height: 40,
                      width: double.infinity,
                      color: colorScheme.surfaceContainerHighest,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.broken_image_outlined,
                            size: 16,
                            color: muted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Image unavailable',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (task.isEpic)
                const TaskBadge(
                  label: 'Epic',
                  color: epicAccentColor,
                  icon: Icons.shield_outlined,
                ),
              if (task.isStory)
                const TaskBadge(
                  label: 'Story',
                  color: storyAccentColor,
                  icon: Icons.bookmark_outline_rounded,
                ),
              if (task.isBug)
                const TaskBadge(
                  label: 'Bug',
                  color: bugAccentColor,
                  icon: Icons.bug_report_outlined,
                ),
              if (task.itemNumber != null)
                TaskBadge(label: '#${task.itemNumber}', color: muted),
              if (showStatus)
                TaskBadge(
                  label: task.status,
                  color: fallbackStatusColor(task.status),
                  icon: Icons.fiber_manual_record,
                ),
              if (isStoryReady || isEpicReady)
                TaskBadge(
                  label: isEpicReady ? 'Stories complete' : 'Ready to resolve',
                  color: readyColor,
                  icon: Icons.check_circle_outline_rounded,
                ),
              TaskBadge(
                label: TaskPriority.label(task.priority),
                color:
                    isPressingPriority ? priorityColor(task.priority) : muted,
                icon:
                    normalizedPriority == TaskPriority.urgent
                        ? Icons.priority_high_rounded
                        : isPressingPriority
                        ? Icons.arrow_upward_rounded
                        : Icons.remove_rounded,
              ),
              if (task.isStory && task.storyPoints != null)
                TaskBadge(label: '${task.storyPoints} pts', color: muted),
              if (parentStoryLabel != null)
                TaskBadge(
                  label: parentStoryLabel!,
                  color: muted,
                  icon:
                      parentIsEpic
                          ? Icons.shield_outlined
                          : Icons.bookmark_outline_rounded,
                  onTap:
                      parentItemId != null ? () => _openParent(context) : null,
                ),
              if (task.isStory && totalCriteria > 0)
                TaskBadge(
                  icon: Icons.checklist_rounded,
                  label: '$completedCriteria/$totalCriteria AC',
                  color: muted,
                ),
              if ((task.isStory || task.isEpic) && childTaskTotal > 0)
                TaskBadge(
                  icon: Icons.account_tree_outlined,
                  label:
                      '$childTaskDone/$childTaskTotal ${task.isEpic ? 'stories' : 'tasks'}',
                  color: (isStoryReady || isEpicReady) ? readyColor : muted,
                ),
              if (dueAt != null)
                TaskBadge(
                  icon: Icons.event_outlined,
                  label: DateFormat('MMM d').format(dueAt),
                  color: isOverdue ? colorScheme.error : muted,
                ),
              if (task.attachmentUrls.isNotEmpty)
                TaskBadge(
                  icon: Icons.image_outlined,
                  label: '${task.attachmentUrls.length}',
                  color: muted,
                ),
              for (final tag in task.tags)
                TaskBadge(label: '#$tag', color: muted),
            ],
          ),
          if (hasProgress) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                minHeight: 3,
                value:
                    (completedCriteria + childTaskDone) /
                    (totalCriteria + childTaskTotal),
                color: (isStoryReady || isEpicReady) ? readyColor : typeColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _openParent(BuildContext context) {
    final parentTask =
        boardTasks.where((t) => t.id == parentItemId).firstOrNull;
    if (parentTask == null) {
      return;
    }
    showTaskModalSheet<void>(
      context: context,
      builder:
          (sheetContext) => TaskDetailsSheet(
            task: parentTask,
            canEdit: canDrag,
            onEdit: () {
              Navigator.of(sheetContext).pop();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                showTaskModalSheet<void>(
                  context: context,
                  builder:
                      (_) => TaskEditorSheet(
                        boardId: parentTask.boardId,
                        initialStatus: parentTask.status,
                        task: parentTask,
                        canEdit: canDrag,
                      ),
                );
              });
            },
          ),
    );
  }
}

class TaskCardSignature {
  const TaskCardSignature({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.updatedDay,
    required this.assigneeId,
    required this.dueAt,
    required this.attachmentUrls,
    required this.tags,
    required this.canDrag,
    this.itemNumber,
    required this.itemType,
    this.parentTaskId,
    this.parentStoryLabel,
    this.storyPoints,
    required this.acceptanceCriteriaHash,
    required this.childTaskTotal,
    required this.childTaskDone,
    this.isReadyToResolve = false,
  });

  factory TaskCardSignature.from(
    KanbanTask task, {
    required bool canDrag,
    String? parentStoryLabel,
    int childTaskTotal = 0,
    int childTaskDone = 0,
    bool isReadyToResolve = false,
  }) {
    return TaskCardSignature(
      id: task.id,
      title: task.title,
      description: task.description,
      status: task.status,
      priority: task.priority,
      updatedDay: DateTime(
        task.updatedAt.year,
        task.updatedAt.month,
        task.updatedAt.day,
      ),
      assigneeId: task.assigneeId,
      dueAt: task.dueAt,
      attachmentUrls: Object.hashAll(task.attachmentUrls),
      tags: Object.hashAll(task.tags),
      canDrag: canDrag,
      itemNumber: task.itemNumber,
      itemType: task.itemType,
      parentTaskId: task.parentTaskId,
      parentStoryLabel: parentStoryLabel,
      storyPoints: task.storyPoints,
      acceptanceCriteriaHash: Object.hashAll(task.acceptanceCriteria),
      childTaskTotal: childTaskTotal,
      childTaskDone: childTaskDone,
      isReadyToResolve: isReadyToResolve,
    );
  }

  final String id;
  final String title;
  final String? description;
  final String status;
  final String priority;
  final DateTime updatedDay;
  final String? assigneeId;
  final DateTime? dueAt;
  final int attachmentUrls;
  final int tags;
  final bool canDrag;
  final int? itemNumber;
  final String itemType;
  final String? parentTaskId;
  final String? parentStoryLabel;
  final int? storyPoints;
  final int acceptanceCriteriaHash;
  final int childTaskTotal;
  final int childTaskDone;
  final bool isReadyToResolve;

  @override
  bool operator ==(Object other) {
    return other is TaskCardSignature &&
        other.id == id &&
        other.title == title &&
        other.description == description &&
        other.status == status &&
        other.priority == priority &&
        other.updatedDay == updatedDay &&
        other.assigneeId == assigneeId &&
        other.dueAt == dueAt &&
        other.attachmentUrls == attachmentUrls &&
        other.tags == tags &&
        other.canDrag == canDrag &&
        other.itemNumber == itemNumber &&
        other.itemType == itemType &&
        other.parentTaskId == parentTaskId &&
        other.parentStoryLabel == parentStoryLabel &&
        other.storyPoints == storyPoints &&
        other.acceptanceCriteriaHash == acceptanceCriteriaHash &&
        other.childTaskTotal == childTaskTotal &&
        other.childTaskDone == childTaskDone &&
        other.isReadyToResolve == isReadyToResolve;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      title,
      description,
      status,
      priority,
      updatedDay,
      assigneeId,
      dueAt,
      attachmentUrls,
      tags,
      canDrag,
      itemNumber,
      itemType,
      parentTaskId,
      parentStoryLabel,
      storyPoints,
      acceptanceCriteriaHash,
      childTaskTotal,
      childTaskDone,
      isReadyToResolve,
    );
  }
}

/// Compact icon-and-text label used for item metadata. Colour is reserved
/// for information that needs attention (type, high priority, overdue).
class TaskBadge extends StatelessWidget {
  const TaskBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.onTap,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final badge = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );

    if (onTap == null) {
      return badge;
    }

    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: badge,
    );
  }
}
