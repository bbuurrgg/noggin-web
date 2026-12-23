import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/debug_rebuild_counter.dart';
import '../../../../core/utils/friendly_error_message.dart';
import '../../data/kanban_providers.dart';
import '../../domain/kanban_done_stage.dart';
import '../../domain/kanban_task.dart';
import 'task_card_content.dart';

class TaskCardById extends ConsumerWidget {
  const TaskCardById({
    super.key,
    required this.boardId,
    required this.taskId,
    required this.onTap,
    required this.canEdit,
    this.stageScrollController,
  });

  final String boardId;
  final String taskId;
  final ValueChanged<KanbanTask> onTap;
  final bool canEdit;
  final ScrollController? stageScrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final taskValue = ref.watch(
      taskByIdProvider(TaskByIdRequest(boardId: boardId, taskId: taskId)),
    );

    return taskValue.when(
      data: (task) {
        if (task == null) {
          return const SizedBox.shrink();
        }
        return TaskCard(
          task: task,
          onTap: () => onTap(task),
          canEdit: canEdit,
          stageScrollController: stageScrollController,
        );
      },
      loading: () => const SizedBox.shrink(),
      error:
          (error, _) => Tooltip(
            message: friendlyErrorMessage(
              error,
              fallback: 'Could not load this task.',
            ),
            child: const SizedBox.shrink(),
          ),
    );
  }
}

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.onTap,
    required this.canEdit,
    this.draggable,
    this.stageScrollController,
    this.showStatus = false,
  });

  final KanbanTask task;
  final VoidCallback onTap;
  final bool canEdit;
  final bool? draggable;
  final ScrollController? stageScrollController;
  final bool showStatus;

  void _handleDragUpdate(BuildContext context, DragUpdateDetails details) {
    final controller = stageScrollController;
    if (controller == null || !controller.hasClients) {
      return;
    }
    final screenWidth = MediaQuery.sizeOf(context).width;
    const edgeThreshold = 64.0;
    const scrollStep = 14.0;
    final dx = details.globalPosition.dx;
    final position = controller.position;
    if (dx < edgeThreshold && position.pixels > position.minScrollExtent) {
      controller.jumpTo(
        (position.pixels - scrollStep).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    } else if (dx > screenWidth - edgeThreshold &&
        position.pixels < position.maxScrollExtent) {
      controller.jumpTo(
        (position.pixels + scrollStep).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canDrag = draggable ?? canEdit;
    final colorScheme = Theme.of(context).colorScheme;
    // Flat card with a hairline border; the item type is conveyed by the
    // coloured type label inside the card rather than by tinting the card.
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radius),
          onTap: onTap,
          child: _MemoizedTaskCardContent(
            task: task,
            canDrag: canDrag,
            showStatus: showStatus,
          ),
        ),
      ),
    );

    if (!canDrag) {
      return card;
    }

    final feedback = Material(
      color: Colors.transparent,
      elevation: 4,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(AppTheme.radius),
      child: SizedBox(width: 268, child: Opacity(opacity: 0.94, child: card)),
    );

    final isTouchPlatform =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    final longPressDelay =
        isTouchPlatform
            ? const Duration(milliseconds: 260)
            : const Duration(milliseconds: 160);

    return Stack(
      children: [
        LongPressDraggable<KanbanTask>(
          data: task,
          delay: longPressDelay,
          hapticFeedbackOnStart: true,
          maxSimultaneousDrags: 1,
          rootOverlay: true,
          onDragUpdate: (details) => _handleDragUpdate(context, details),
          feedback: feedback,
          childWhenDragging: Opacity(opacity: 0.35, child: card),
          child: card,
        ),
        Positioned(
          top: 2,
          right: 4,
          child: Draggable<KanbanTask>(
            data: task,
            maxSimultaneousDrags: 1,
            rootOverlay: true,
            onDragUpdate: (details) => _handleDragUpdate(context, details),
            feedback: feedback,
            childWhenDragging: const SizedBox(width: 34, height: 34),
            child: const Tooltip(
              message: 'Drag to move card',
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: _DragHandleHitBox(width: 34, height: 34),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DragHandleHitBox extends StatelessWidget {
  const _DragHandleHitBox({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.transparent,
      child: SizedBox(width: width, height: height),
    );
  }
}

class _MemoizedTaskCardContent extends ConsumerStatefulWidget {
  const _MemoizedTaskCardContent({
    required this.task,
    required this.canDrag,
    required this.showStatus,
  });

  final KanbanTask task;
  final bool canDrag;
  final bool showStatus;

  @override
  ConsumerState<_MemoizedTaskCardContent> createState() =>
      _MemoizedTaskCardContentState();
}

class _MemoizedTaskCardContentState
    extends ConsumerState<_MemoizedTaskCardContent> {
  TaskCardSignature? _signature;
  bool? _showStatus;
  Widget? _content;

  @override
  Widget build(BuildContext context) {
    final boardTasks =
        ref.watch(boardTasksProvider(widget.task.boardId)).valueOrNull ??
        const <KanbanTask>[];
    final stages =
        ref.watch(stagesProvider(widget.task.boardId)).valueOrNull ??
        const <KanbanStage>[];
    final isReadyToResolve = ref.watch(
      readyToResolveProvider(
        widget.task.boardId,
      ).select((ready) => ready.valueOrNull?.contains(widget.task.id) ?? false),
    );

    String? parentItemLabel;
    String? parentItemId;
    bool parentIsEpic = false;
    if ((widget.task.isTask || widget.task.isStory || widget.task.isBug) &&
        widget.task.parentTaskId != null &&
        widget.task.parentTaskId!.isNotEmpty) {
      for (final candidate in boardTasks) {
        if (candidate.id == widget.task.parentTaskId) {
          parentIsEpic = candidate.isEpic;
          parentItemId = candidate.id;
          parentItemLabel =
              candidate.itemNumber != null
                  ? '${candidate.isEpic ? "Epic" : "Story"} #${candidate.itemNumber}'
                  : candidate.title;
          break;
        }
      }
    }

    var childItemTotal = 0;
    var childItemDone = 0;
    if (widget.task.isStory || widget.task.isEpic) {
      for (final candidate in boardTasks) {
        if (candidate.parentTaskId == widget.task.id) {
          childItemTotal++;
          if (isTaskDone(candidate, stages)) {
            childItemDone++;
          }
        }
      }
    }

    final signature = TaskCardSignature.from(
      widget.task,
      canDrag: widget.canDrag,
      parentStoryLabel: parentItemLabel,
      childTaskTotal: childItemTotal,
      childTaskDone: childItemDone,
      isReadyToResolve: isReadyToResolve,
    );
    final cachedContent = _content;
    if (_signature == signature &&
        _showStatus == widget.showStatus &&
        cachedContent != null) {
      return cachedContent;
    }

    DebugRebuildCounter.mark('TaskCard:${widget.task.id}', logEvery: 25);

    _signature = signature;
    _showStatus = widget.showStatus;
    _content = TaskCardContent(
      showStatus: widget.showStatus,
      task: widget.task,
      canDrag: widget.canDrag,
      parentStoryLabel: parentItemLabel,
      parentItemId: parentItemId,
      parentIsEpic: parentIsEpic,
      childTaskTotal: childItemTotal,
      childTaskDone: childItemDone,
      isReadyToResolve: isReadyToResolve,
      boardTasks: boardTasks,
    );
    return _content!;
  }
}
