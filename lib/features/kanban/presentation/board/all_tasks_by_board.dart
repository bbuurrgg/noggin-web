import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/friendly_error_message.dart';
import '../../data/kanban_providers.dart';
import '../../domain/kanban_task.dart';
import '../kanban_board.dart';
import '../task_card/task_card.dart';
import '../task_editor_sheet.dart';
import 'board_toolbar.dart';
import 'stage_scroll_lock.dart';

class AllTasksByBoard extends ConsumerStatefulWidget {
  const AllTasksByBoard({super.key});

  @override
  ConsumerState<AllTasksByBoard> createState() => _AllTasksByBoardState();
}

class _AllTasksByBoardState extends ConsumerState<AllTasksByBoard> {
  final _boardScrollController = ScrollController();

  @override
  void dispose() {
    _boardScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boardsValue = ref.watch(allBoardsProvider);
    final tasksValue = ref.watch(allTasksProvider);

    final boards =
        boardsValue.valueOrNull
            ?.where((board) => board.id != demoBoardId)
            .toList();
    final tasks = tasksValue.valueOrNull;

    if (boards == null && boardsValue.hasError) {
      return Center(
        child: Text(
          friendlyErrorMessage(
            boardsValue.error!,
            fallback: 'Could not load boards.',
          ),
        ),
      );
    }

    if (tasks == null && tasksValue.hasError) {
      return Center(
        child: Text(
          friendlyErrorMessage(
            tasksValue.error!,
            fallback: 'Could not load tasks.',
          ),
        ),
      );
    }

    if (boards == null || tasks == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final projectBoards =
        boards.where((board) => board.isProject).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    if (projectBoards.isEmpty) {
      return const Center(child: Text('No project boards yet.'));
    }

    final projectBoardIds = projectBoards.map((board) => board.id).toSet();
    final tasksByBoard = <String, List<KanbanTask>>{};
    for (final task in tasks.where(
      (task) => projectBoardIds.contains(task.boardId),
    )) {
      tasksByBoard.putIfAbsent(task.boardId, () => []).add(task);
    }

    return Listener(
      onPointerSignal:
          (event) =>
              handleHorizontalStagePointerSignal(event, _boardScrollController),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.trackpad,
          },
        ),
        child: Scrollbar(
          controller: _boardScrollController,
          thumbVisibility: true,
          child: ListView.builder(
            controller: _boardScrollController,
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18,
              MediaQuery.sizeOf(context).width < 900 ||
                      defaultTargetPlatform == TargetPlatform.android ||
                      defaultTargetPlatform == TargetPlatform.iOS
                  ? 10
                  : 80,
            ),
            itemCount: projectBoards.length,
            itemBuilder: (context, index) {
              final board = projectBoards[index];
              final boardTasks = tasksByBoard[board.id] ?? const [];
              return Padding(
                key: ValueKey(board.id),
                padding: const EdgeInsets.only(right: 14),
                child: SizedBox(
                  width: 340,
                  child: _BoardTaskColumn(
                    board: board,
                    tasks: boardTasks,
                    boardScrollController: _boardScrollController,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BoardTaskColumn extends ConsumerStatefulWidget {
  const _BoardTaskColumn({
    required this.board,
    required this.tasks,
    required this.boardScrollController,
  });

  final KanbanBoard board;
  final List<KanbanTask> tasks;
  final ScrollController boardScrollController;

  @override
  ConsumerState<_BoardTaskColumn> createState() => _BoardTaskColumnState();
}

class _BoardTaskColumnState extends ConsumerState<_BoardTaskColumn> {
  final _taskScrollController = ScrollController();

  @override
  void dispose() {
    _taskScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    final tasks = widget.tasks;
    final colorScheme = Theme.of(context).colorScheme;
    final canEdit = ref.watch(canEditBoardProvider(board.id)).value ?? false;
    final searchQuery = ref.watch(boardSearchQueryProvider(board.id));
    final filteredTasks =
        tasks.where((t) => matchesKanbanTaskSearch(t, searchQuery)).toList();
    final sortedTasks = [...filteredTasks]..sort((a, b) {
      final statusOrder = a.status.compareTo(b.status);
      if (statusOrder != 0) {
        return statusOrder;
      }
      return TaskPriority.compareTasks(a, b);
    });

    return StageTaskScrollLock(
      taskScrollController: _taskScrollController,
      stageScrollController: widget.boardScrollController,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colorScheme.outlineVariant),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.folder_rounded,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      board.name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TaskCountPill(count: sortedTasks.length),
                ],
              ),
              if (board.description?.trim().isNotEmpty ?? false) ...[
                const SizedBox(height: 8),
                Text(
                  board.description!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              ProjectSearchBar(boardId: board.id),
              const SizedBox(height: 12),
              Expanded(
                child:
                    sortedTasks.isEmpty
                        ? Center(
                          child: Text(
                            searchQuery.trim().isNotEmpty
                                ? 'No matching tasks.'
                                : 'No tasks in this board.',
                            textAlign: TextAlign.center,
                            style: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.copyWith(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                        : ListView.separated(
                          controller: _taskScrollController,
                          padding: const EdgeInsets.only(top: 2, bottom: 2),
                          itemCount: sortedTasks.length,
                          separatorBuilder:
                              (context, index) => const SizedBox(height: 14),
                          itemBuilder: (context, index) {
                            final task = sortedTasks[index];
                            return RepaintBoundary(
                              key: ValueKey('task-card-boundary-${task.id}'),
                              child: TaskCard(
                                showStatus: true,
                                task: task,
                                canEdit: canEdit,
                                draggable: false,
                                onTap:
                                    () => _showTaskDetails(
                                      context: context,
                                      boardId: board.id,
                                      task: task,
                                      canEdit: canEdit,
                                    ),
                              ),
                            );
                          },
                        ),
              ),
            ],
          ),
        ),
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

  void _showTaskEditor({
    required BuildContext context,
    required String boardId,
    required String initialStatus,
    KanbanTask? task,
    bool canEdit = true,
  }) {
    showTaskModalSheet<void>(
      context: context,
      builder:
          (_) => TaskEditorSheet(
            boardId: boardId,
            initialStatus: initialStatus,
            task: task,
            canEdit: canEdit,
          ),
    );
  }
}

class TaskCountPill extends StatelessWidget {
  const TaskCountPill({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$count',
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w400,
      ),
    );
  }
}
