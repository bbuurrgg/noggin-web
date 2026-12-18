import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/debug_rebuild_counter.dart';
import '../../../../core/utils/friendly_error_message.dart';
import '../../data/kanban_providers.dart';
import '../../domain/kanban_auto_completion.dart';
import '../../domain/kanban_task.dart';
import '../kanban_board.dart';
import '../task_card/task_card.dart';
import '../task_card/task_visuals.dart';
import '../task_editor_sheet.dart';
import 'all_tasks_by_board.dart';
import 'board_task_filters.dart';
import 'stage_scroll_lock.dart';

class KanbanColumn extends ConsumerStatefulWidget {
  const KanbanColumn({
    super.key,
    required this.boardId,
    required this.canEdit,
    required this.reorderIndex,
    required this.stage,
    required this.stageScrollController,
    this.assigneeFilter,
    this.epicFilter,
  });

  final String boardId;
  final bool canEdit;
  final int reorderIndex;
  final KanbanStage stage;
  final ScrollController stageScrollController;
  final String? assigneeFilter;
  final String? epicFilter;

  @override
  ConsumerState<KanbanColumn> createState() => _KanbanColumnState();
}

class _KanbanColumnState extends ConsumerState<KanbanColumn> {
  final _taskScrollController = ScrollController();

  @override
  void dispose() {
    _taskScrollController.dispose();
    super.dispose();
  }

  void _checkAutoCompletionAfterDrop({
    required KanbanTask droppedTask,
    required String targetStatus,
    required List<KanbanTask> boardTasks,
  }) {
    final stages = ref.read(stagesProvider(widget.boardId)).value ?? const [];
    final doneStage = findDoneStageName(stages);
    final isDone =
        targetStatus.trim().toLowerCase() == doneStage.trim().toLowerCase() ||
        targetStatus.trim().toLowerCase() == 'done' ||
        targetStatus.trim().toLowerCase().contains('done');
    if (!isDone) return;

    if (droppedTask.isTask && droppedTask.parentTaskId != null) {
      final parentStory =
          boardTasks.where((t) => t.id == droppedTask.parentTaskId).firstOrNull;
      if (parentStory != null &&
          parentStory.status.trim().toLowerCase() !=
              doneStage.trim().toLowerCase() &&
          parentStory.status.trim().toLowerCase() != 'done' &&
          willTaskCompletionFinishStory(
            completedTask: droppedTask,
            parentStory: parentStory,
            allBoardTasks: boardTasks,
          )) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'All tasks for Story "${parentStory.title}" completed! Mark as $doneStage?',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            action: SnackBarAction(
              label: 'Mark Done',
              onPressed: () async {
                await ref
                    .read(kanbanRepositoryProvider)
                    .updateTask(taskId: parentStory.id, status: doneStage);
                invalidateBoardTaskSideEffects(ref, widget.boardId);

                if (mounted && parentStory.parentTaskId != null) {
                  final updatedBoardTasks =
                      ref.read(boardTasksProvider(widget.boardId)).value ??
                      const [];
                  final parentEpic =
                      updatedBoardTasks
                          .where((t) => t.id == parentStory.parentTaskId)
                          .firstOrNull;
                  if (parentEpic != null &&
                      parentEpic.status.trim().toLowerCase() !=
                          doneStage.trim().toLowerCase() &&
                      parentEpic.status.trim().toLowerCase() != 'done' &&
                      willStoryCompletionFinishEpic(
                        completedStory: parentStory,
                        parentEpic: parentEpic,
                        allBoardTasks: updatedBoardTasks,
                      )) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Row(
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'All stories for Epic "${parentEpic.title}" completed! Mark as $doneStage?',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        action: SnackBarAction(
                          label: 'Resolve Epic',
                          onPressed: () async {
                            await ref
                                .read(kanbanRepositoryProvider)
                                .updateTask(
                                  taskId: parentEpic.id,
                                  status: doneStage,
                                );
                            invalidateBoardTaskSideEffects(ref, widget.boardId);
                          },
                        ),
                        behavior: SnackBarBehavior.floating,
                        duration: const Duration(seconds: 5),
                      ),
                    );
                  }
                }
              },
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        );
        return;
      }
    }

    if (droppedTask.isStory && droppedTask.parentTaskId != null) {
      final parentEpic =
          boardTasks.where((t) => t.id == droppedTask.parentTaskId).firstOrNull;
      if (parentEpic != null &&
          parentEpic.status.trim().toLowerCase() !=
              doneStage.trim().toLowerCase() &&
          parentEpic.status.trim().toLowerCase() != 'done' &&
          willStoryCompletionFinishEpic(
            completedStory: droppedTask,
            parentEpic: parentEpic,
            allBoardTasks: boardTasks,
          )) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.verified_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'All stories for Epic "${parentEpic.title}" completed! Mark as $doneStage?',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            action: SnackBarAction(
              label: 'Resolve Epic',
              onPressed: () async {
                await ref
                    .read(kanbanRepositoryProvider)
                    .updateTask(taskId: parentEpic.id, status: doneStage);
                invalidateBoardTaskSideEffects(ref, widget.boardId);
              },
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final boardId = widget.boardId;
    final canEdit = widget.canEdit;
    final reorderIndex = widget.reorderIndex;
    final stage = widget.stage;
    final assigneeFilter = widget.assigneeFilter;
    final epicFilter = widget.epicFilter;
    final allBoardTasks =
        ref.watch(boardTasksProvider(boardId)).value ?? const [];

    DebugRebuildCounter.mark('KanbanColumn:$boardId:${stage.name}');

    final tasksValue = ref.watch(
      tasksForStatusProvider(
        TasksForStatusRequest(boardId: boardId, status: stage.name),
      ),
    );
    final searchQuery = ref.watch(boardSearchQueryProvider(boardId));

    return StageTaskScrollLock(
      taskScrollController: _taskScrollController,
      stageScrollController: widget.stageScrollController,
      child: RepaintBoundary(
        child: DragTarget<KanbanTask>(
          onWillAcceptWithDetails: (_) => canEdit,
          onAcceptWithDetails: (details) async {
            if (!canEdit) {
              return;
            }
            final droppedTask = details.data;
            await ref
                .read(kanbanRepositoryProvider)
                .moveTask(taskId: droppedTask.id, status: stage.name);
            invalidateBoardTaskSideEffects(ref, boardId);

            if (mounted) {
              _checkAutoCompletionAfterDrop(
                droppedTask: droppedTask,
                targetStatus: stage.name,
                boardTasks: allBoardTasks,
              );
            }
          },
          builder: (context, candidateData, rejectedData) {
            final colorScheme = Theme.of(context).colorScheme;
            final isHovering = candidateData.isNotEmpty;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              margin: EdgeInsets.only(
                bottom: MediaQuery.sizeOf(context).width < 900 ? 6 : 12,
              ),
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              decoration: BoxDecoration(
                color:
                    isHovering
                        ? colorScheme.surfaceContainerHighest
                        : colorScheme.surface,
                borderRadius: BorderRadius.circular(AppTheme.radius + 2),
                border: Border.all(
                  color:
                      isHovering
                          ? colorScheme.outline
                          : colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(4, 0, 0, 2),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: colorScheme.outlineVariant),
                      ),
                    ),
                    child: Row(
                      children: [
                        StatusDot(
                          colorValue: stage.colorValue,
                          label: stage.name,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            stage.name,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        tasksValue.maybeWhen(
                          data: (allTasks) {
                            final count =
                                allTasks
                                    .where(
                                      (task) =>
                                          _matchesAssigneeFilter(
                                            task,
                                            assigneeFilter,
                                          ) &&
                                          matchesEpicFilter(
                                            task,
                                            epicFilter,
                                            allBoardTasks,
                                          ) &&
                                          matchesKanbanTaskSearch(
                                            task,
                                            searchQuery,
                                          ),
                                    )
                                    .length;
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: TaskCountPill(count: count),
                            );
                          },
                          orElse: () => const SizedBox.shrink(),
                        ),
                        const Spacer(),
                        if (boardId != demoBoardId && canEdit)
                          ReorderableDragStartListener(
                            index: reorderIndex,
                            child: Tooltip(
                              message: 'Move stage',
                              child: MouseRegion(
                                cursor: SystemMouseCursors.grab,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Icon(
                                    Icons.drag_indicator_rounded,
                                    size: 18,
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (boardId != demoBoardId && canEdit) ...[
                          IconButton(
                            tooltip: 'Add task or story (c)',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            onPressed:
                                () => _showTaskEditor(
                                  context: context,
                                  boardId: boardId,
                                  initialStatus: stage.name,
                                ),
                          ),
                          // Stage options menu
                          PopupMenuButton<void>(
                            icon: const Icon(
                              Icons.more_horiz_rounded,
                              size: 18,
                            ),
                            itemBuilder:
                                (context) => [
                                  PopupMenuItem(
                                    child: const Row(
                                      children: [
                                        Icon(Icons.shield_rounded, size: 18),
                                        SizedBox(width: 8),
                                        Text('Add Epic'),
                                      ],
                                    ),
                                    onTap:
                                        () => _showTaskEditor(
                                          context: context,
                                          boardId: boardId,
                                          initialStatus: stage.name,
                                          initialItemType: KanbanItemType.epic,
                                        ),
                                  ),
                                  PopupMenuItem(
                                    child: const Row(
                                      children: [
                                        Icon(Icons.bookmark_rounded, size: 18),
                                        SizedBox(width: 8),
                                        Text('Add Story'),
                                      ],
                                    ),
                                    onTap:
                                        () => _showTaskEditor(
                                          context: context,
                                          boardId: boardId,
                                          initialStatus: stage.name,
                                          initialItemType: KanbanItemType.story,
                                        ),
                                  ),
                                  PopupMenuItem(
                                    child: const Row(
                                      children: [
                                        Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 18,
                                        ),
                                        SizedBox(width: 8),
                                        Text('Add Task'),
                                      ],
                                    ),
                                    onTap:
                                        () => _showTaskEditor(
                                          context: context,
                                          boardId: boardId,
                                          initialStatus: stage.name,
                                          initialItemType: KanbanItemType.task,
                                        ),
                                  ),
                                  PopupMenuItem(
                                    child: const Row(
                                      children: [
                                        Icon(
                                          Icons.bug_report_outlined,
                                          size: 18,
                                        ),
                                        SizedBox(width: 8),
                                        Text('Add Bug'),
                                      ],
                                    ),
                                    onTap:
                                        () => _showTaskEditor(
                                          context: context,
                                          boardId: boardId,
                                          initialStatus: stage.name,
                                          initialItemType: KanbanItemType.bug,
                                        ),
                                  ),
                                  const PopupMenuDivider(),
                                  PopupMenuItem(
                                    child: const Text('Rename Stage'),
                                    onTap:
                                        () => _showRenameStageDialog(
                                          context,
                                          ref,
                                          stage,
                                        ),
                                  ),
                                  PopupMenuItem(
                                    // TODO: Add confirmation dialog for deleting stages with tasks
                                    child: const Text('Remove Stage'),
                                    onTap: () async {
                                      await ref
                                          .read(kanbanRepositoryProvider)
                                          .deleteStage(stage.id);
                                      invalidateBoard(ref, boardId);
                                    },
                                  ),
                                ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: tasksValue.when(
                      data: (tasks) {
                        final filteredTasks =
                            tasks
                                .where(
                                  (task) =>
                                      _matchesAssigneeFilter(
                                        task,
                                        assigneeFilter,
                                      ) &&
                                      matchesEpicFilter(
                                        task,
                                        epicFilter,
                                        allBoardTasks,
                                      ) &&
                                      matchesKanbanTaskSearch(
                                        task,
                                        searchQuery,
                                      ),
                                )
                                .toList();

                        if (filteredTasks.isEmpty) {
                          return Center(
                            child: Text(
                              searchQuery.trim().isNotEmpty
                                  ? 'No matching tasks.'
                                  : (assigneeFilter == null &&
                                          epicFilter == null
                                      ? 'No tasks yet.'
                                      : 'No matching tasks.'),
                              textAlign: TextAlign.center,
                              style: Theme.of(
                                context,
                              ).textTheme.bodySmall?.copyWith(
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          );
                        }

                        return ListView.separated(
                          controller: _taskScrollController,
                          padding: const EdgeInsets.only(top: 2, bottom: 2),
                          itemCount: filteredTasks.length,
                          separatorBuilder:
                              (context, index) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final task = filteredTasks[index];
                            final taskId = task.id;
                            final taskBoardId = task.boardId;
                            final taskCanEdit =
                                boardId == demoBoardId
                                    ? ref
                                            .watch(
                                              canEditBoardProvider(
                                                task.boardId,
                                              ),
                                            )
                                            .value ??
                                        false
                                    : canEdit;

                            return RepaintBoundary(
                              key: ValueKey('task-card-boundary-$taskId'),
                              child: TaskCardById(
                                boardId: taskBoardId,
                                taskId: taskId,
                                onTap:
                                    (latestTask) => _showTaskDetails(
                                      context: context,
                                      boardId: latestTask.boardId,
                                      task: latestTask,
                                      canEdit: taskCanEdit,
                                    ),
                                canEdit: taskCanEdit,
                                stageScrollController:
                                    widget.stageScrollController,
                              ),
                            );
                          },
                        );
                      },
                      loading:
                          () =>
                              const Center(child: CircularProgressIndicator()),
                      error:
                          (error, stackTrace) => Center(
                            child: Text(
                              friendlyErrorMessage(
                                error,
                                fallback: 'Could not load tasks.',
                              ),
                            ),
                          ),
                    ),
                  ),
                  if (boardId != demoBoardId && canEdit)
                    _AddItemRow(
                      onPressed:
                          () => _showTaskEditor(
                            context: context,
                            boardId: boardId,
                            initialStatus: stage.name,
                          ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  bool _matchesAssigneeFilter(KanbanTask task, String? filter) {
    if (filter == null) {
      return true;
    }
    if (filter == unassignedAssigneeFilter) {
      return task.assigneeId == null || task.assigneeId!.isEmpty;
    }
    return task.assigneeId == filter;
  }

  void _showTaskEditor({
    required BuildContext context,
    required String boardId,
    required String initialStatus,
    KanbanTask? task,
    bool initialVoiceMode = false,
    bool canEdit = true,
    String initialItemType = KanbanItemType.task,
    String? initialParentTaskId,
  }) {
    showTaskModalSheet<void>(
      context: context,
      builder:
          (_) => TaskEditorSheet(
            boardId: boardId,
            initialStatus: initialStatus,
            task: task,
            initialVoiceMode: initialVoiceMode,
            canEdit: canEdit,
            initialItemType: initialItemType,
            initialParentTaskId: initialParentTaskId,
          ),
    );
  }

  void _showTaskDetails({
    required BuildContext context,
    required String boardId,
    required KanbanTask task,
    required bool canEdit,
  }) {
    showTaskModalSheet<void>(
      context: context,
      builder:
          (sheetContext) => TaskDetailsSheet(
            task: task,
            canEdit: canEdit,
            onEdit: () {
              Navigator.of(sheetContext).pop();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!context.mounted) {
                  return;
                }

                _showTaskEditor(
                  context: context,
                  boardId: boardId,
                  initialStatus: task.status,
                  task: task,
                  canEdit: canEdit,
                );
              });
            },
          ),
    );
  }

  void _showRenameStageDialog(
    BuildContext context,
    WidgetRef ref,
    KanbanStage stage,
  ) {
    final boardId = widget.boardId;
    final controller = TextEditingController(text: stage.name);
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Rename Stage'),
            content: TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'New Stage Name'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  final newName = controller.text.trim();
                  if (newName.isNotEmpty && newName != stage.name) {
                    final stages =
                        ref.read(stagesProvider(boardId)).value ?? const [];
                    final duplicate = stages.any(
                      (existingStage) =>
                          existingStage.id != stage.id &&
                          existingStage.name.trim().toLowerCase() ==
                              newName.toLowerCase(),
                    );
                    if (duplicate) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text(
                            'A stage with that name already exists in this board.',
                          ),
                          backgroundColor: Theme.of(context).colorScheme.error,
                        ),
                      );
                      return;
                    }

                    try {
                      await ref
                          .read(kanbanRepositoryProvider)
                          .updateStageName(
                            stageId: stage.id,
                            oldName: stage.name,
                            newName: newName,
                            boardId: boardId,
                          );
                      invalidateBoard(ref, boardId);
                      if (context.mounted) {
                        Navigator.pop(context);
                      }
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              detailedErrorMessage(
                                error,
                                fallback: 'Could not rename that stage.',
                              ),
                            ),
                            backgroundColor:
                                Theme.of(context).colorScheme.error,
                          ),
                        );
                      }
                    }
                  }
                },
                child: const Text('Rename'),
              ),
            ],
          ),
    );
  }
}

/// Quiet "Add item" row at the bottom of a column.
class _AddItemRow extends StatelessWidget {
  const _AddItemRow({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: muted,
          alignment: Alignment.centerLeft,
          minimumSize: const Size.fromHeight(32),
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        icon: const Icon(Icons.add_rounded, size: 16),
        label: const Text('Add item'),
      ),
    );
  }
}
