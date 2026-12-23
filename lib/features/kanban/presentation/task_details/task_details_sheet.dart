import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;
import 'package:uuid/uuid.dart';

import '../../../../core/utils/friendly_error_message.dart';
import '../../../../core/widgets/app_markdown_text.dart';
import '../../../auth/data/auth_providers.dart';
import '../../../drive_links/data/drive_link_providers.dart';
import '../../../drive_links/presentation/drive_link_preview_block.dart';
import '../../data/kanban_providers.dart';
import '../../domain/kanban_done_stage.dart';
import '../../domain/kanban_task.dart';
import '../attachments/attachment_image.dart';
import '../attachments/image_drop_zone.dart';
import '../attachments/image_files.dart';
import '../kanban_board.dart';
import '../task_card/task_card_content.dart';
import '../task_card/task_visuals.dart';
import '../task_editor_sheet.dart';
import 'task_details_widgets.dart';

part 'task_details_state_base.dart';
part 'task_details_actions.dart';
part 'task_details_hierarchy_actions.dart';
part 'task_details_main_content.dart';
part 'task_details_sidebar.dart';

class TaskDetailsSheet extends ConsumerStatefulWidget {
  const TaskDetailsSheet({
    super.key,
    required this.task,
    required this.canEdit,
    required this.onEdit,
  });

  final KanbanTask task;
  final bool canEdit;
  final VoidCallback onEdit;

  @override
  ConsumerState<TaskDetailsSheet> createState() => _TaskDetailsSheetState();
}

class _TaskDetailsSheetState extends _TaskDetailsStateBase
    with
        _TaskDetailsActions,
        _TaskDetailsHierarchyActions,
        _TaskDetailsMainContent,
        _TaskDetailsSidebar {
  @override
  Widget build(BuildContext context) {
    final boardTasks =
        ref.watch(boardTasksProvider(widget.task.boardId)).value ?? const [];
    KanbanTask task = widget.task;
    for (final candidate in boardTasks) {
      if (candidate.id == widget.task.id) {
        task = candidate;
        break;
      }
    }
    KanbanTask? parentItem;
    if (task.parentTaskId != null && task.parentTaskId!.isNotEmpty) {
      for (final candidate in boardTasks) {
        if (candidate.id == task.parentTaskId) {
          parentItem = candidate;
          break;
        }
      }
    }
    final childTasks =
        (task.isStory || task.isEpic)
            ? boardTasks
                .where((candidate) => candidate.parentTaskId == task.id)
                .toList()
            : const <KanbanTask>[];
    final stages = ref.watch(stagesProvider(task.boardId)).value ?? const [];
    final completedChildrenCount =
        childTasks.where((child) => isTaskDone(child, stages)).length;
    final completedCriteriaCount =
        task.acceptanceCriteria.where((c) => c.isCompleted).length;
    final itemLabel = KanbanItemType.label(task.itemType);

    final canEdit = widget.canEdit;
    final currentUser = ref.watch(currentUserProvider);
    final boards = ref.watch(allBoardsProvider).value ?? const [];
    final members = ref.watch(boardMembersProvider(task.boardId)).value ?? [];
    final commentsValue = ref.watch(taskCommentsProvider(task.id));
    final memberById = {for (final member in members) member.userId: member};
    final boardName = _boardName(boards, task.boardId) ?? 'Board';
    final assignee = _memberName(memberById, task.assigneeId) ?? 'Unassigned';
    final createdBy = _memberName(memberById, task.createdBy);
    final updatedBy = _memberName(memberById, task.updatedBy);
    final description = task.description?.trim();
    final dueAt = task.dueAt;
    final readyToResolve =
        ref.watch(readyToResolveProvider(task.boardId)).value ??
        const <String>{};
    final isStoryReady = task.isStory && readyToResolve.contains(task.id);
    final isEpicReady = task.isEpic && readyToResolve.contains(task.id);

    final leftMainChildren = _buildMainContent(
      context,
      boardTasks: boardTasks,
      task: task,
      childTasks: childTasks,
      completedChildrenCount: completedChildrenCount,
      completedCriteriaCount: completedCriteriaCount,
      canEdit: canEdit,
      currentUser: currentUser,
      commentsValue: commentsValue,
      memberById: memberById,
      description: description,
      stages: stages,
      isStoryReady: isStoryReady,
      isEpicReady: isEpicReady,
    );

    Widget buildDetailsSidebar({required bool collapsible}) =>
        _buildDetailsSidebar(
          context,
          collapsible: collapsible,
          boardTasks: boardTasks,
          task: task,
          parentItem: parentItem,
          itemLabel: itemLabel,
          canEdit: canEdit,
          boardName: boardName,
          assignee: assignee,
          createdBy: createdBy,
          updatedBy: updatedBy,
          dueAt: dueAt,
        );

    // SelectionArea makes every Text in the read-only details view
    // (title, description, criteria, comments, metadata) selectable/copyable
    // without having to open the editor.
    return SelectionArea(
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            14,
            24,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.92,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.max,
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
                            task.title,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (parentItem != null)
                                InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () {
                                    final parent = parentItem!;
                                    Navigator.of(context).pop();
                                    WidgetsBinding.instance.addPostFrameCallback((
                                      _,
                                    ) {
                                      showTaskModalSheet<void>(
                                        context: context,
                                        builder:
                                            (sheetContext) => TaskDetailsSheet(
                                              task: parent,
                                              canEdit: canEdit,
                                              onEdit: () {
                                                Navigator.of(
                                                  sheetContext,
                                                ).pop();
                                                WidgetsBinding.instance
                                                    .addPostFrameCallback((_) {
                                                      showTaskModalSheet<void>(
                                                        context: context,
                                                        builder:
                                                            (
                                                              _,
                                                            ) => TaskEditorSheet(
                                                              boardId:
                                                                  parent
                                                                      .boardId,
                                                              initialStatus:
                                                                  parent.status,
                                                              task: parent,
                                                              canEdit: canEdit,
                                                            ),
                                                      );
                                                    });
                                              },
                                            ),
                                      );
                                    });
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 3,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          parentItem.isEpic
                                              ? Icons.shield_rounded
                                              : Icons.bookmark_rounded,
                                          size: 14,
                                          color:
                                              parentItem.isEpic
                                                  ? epicAccentColor
                                                  : storyAccentColor,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          parentItem.itemNumber != null
                                              ? '${parentItem.isEpic ? "Epic" : "Story"} #${parentItem.itemNumber}'
                                              : parentItem.title,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelMedium?.copyWith(
                                            color:
                                                parentItem.isEpic
                                                    ? epicAccentColor
                                                    : storyAccentColor,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 15,
                                          color:
                                              Theme.of(
                                                context,
                                              ).colorScheme.outline,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              TaskDetailChip(
                                icon:
                                    task.isStory
                                        ? Icons.bookmark_rounded
                                        : task.isEpic
                                        ? Icons.shield_rounded
                                        : Icons.check_circle_outline_rounded,
                                label: itemLabel,
                                color:
                                    task.isEpic
                                        ? epicAccentColor
                                        : task.isStory
                                        ? storyAccentColor
                                        : Theme.of(
                                          context,
                                        ).colorScheme.secondary,
                              ),
                              if (task.itemNumber != null)
                                TaskDetailChip(
                                  icon: Icons.tag_rounded,
                                  label: '#${task.itemNumber}',
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              if (task.isStory && task.storyPoints != null)
                                TaskDetailChip(
                                  icon: Icons.bolt_rounded,
                                  label: '${task.storyPoints} pts',
                                  color: storyAccentColor,
                                ),
                              ...task.tags.map(
                                (tag) => TaskDetailChip(
                                  icon: Icons.sell_outlined,
                                  label: tag,
                                  color: Theme.of(context).colorScheme.tertiary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Share link to ${itemLabel.toLowerCase()}',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => _shareItem(task),
                    ),
                    if (canEdit)
                      IconButton(
                        tooltip: 'Delete ${itemLabel.toLowerCase()}',
                        color: Theme.of(context).colorScheme.error,
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => _confirmAndDeleteTask(context, ref),
                      ),
                    IconButton(
                      tooltip: 'Close (Esc)',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 16),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 720;
                      if (!isWide) {
                        return SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ...leftMainChildren,
                              const SizedBox(height: 14),
                              buildDetailsSidebar(collapsible: true),
                            ],
                          ),
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 4,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(right: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: leftMainChildren,
                              ),
                            ),
                          ),
                          const VerticalDivider(width: 28, thickness: 1),
                          Expanded(
                            flex: 1,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(left: 4),
                              child: buildDetailsSidebar(collapsible: false),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
