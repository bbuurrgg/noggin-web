import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;
import 'package:uuid/uuid.dart';

import '../../../core/config/feature_flags.dart';
import '../../../core/utils/debug_rebuild_counter.dart';
import '../../../core/utils/friendly_error_message.dart';
import '../../../core/widgets/app_markdown_text.dart';
import '../../ai_control/data/ai_control_providers.dart';
import '../../ai_control/data/on_device_llm_task_command_service.dart';
import '../../ai_control/domain/ai_task_command.dart';
import '../../auth/data/auth_providers.dart';
import '../data/kanban_providers.dart';
import '../domain/kanban_done_stage.dart';
import '../domain/kanban_task.dart';
import 'attachments/image_drop_zone.dart';
import 'attachments/image_files.dart';
import 'task_editor/task_editor_widgets.dart';

export 'task_editor/task_editor_widgets.dart' show showAttachmentImage;

part 'task_editor/task_editor_actions.dart';
part 'task_editor/task_editor_content_pane.dart';
part 'task_editor/task_editor_details_pane.dart';
part 'task_editor/task_editor_state_base.dart';

const kTaskModalConstraints = BoxConstraints(maxWidth: 2400);

final workspaceSideMenuWidthProvider = StateProvider<double>((ref) => 64.0);

Future<T?> showTaskModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final screenSize = MediaQuery.sizeOf(context);
  if (screenSize.width >= 720) {
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Consumer(
          builder: (context, ref, _) {
            final width = MediaQuery.sizeOf(context).width;
            final sideMenuWidth =
                width >= 900 ? ref.watch(workspaceSideMenuWidthProvider) : 0.0;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(sideMenuWidth + 8, 8, 8, 8),
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  elevation: 16,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.escape): () {
                        Navigator.of(dialogContext).maybePop();
                      },
                    },
                    child: SizedBox.expand(child: builder(dialogContext)),
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.98, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: kTaskModalConstraints,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder:
        (sheetContext) => CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () {
              Navigator.of(sheetContext).maybePop();
            },
          },
          child: builder(sheetContext),
        ),
  );
}

class TaskEditorSheet extends ConsumerStatefulWidget {
  const TaskEditorSheet({
    super.key,
    required this.boardId,
    required this.initialStatus,
    this.task,
    this.initialVoiceMode = false,
    this.canEdit = true,
    this.initialItemType = KanbanItemType.task,
    this.initialParentTaskId,
  });

  final String boardId;
  final String initialStatus;
  final KanbanTask? task;
  final bool initialVoiceMode;
  final bool canEdit;
  final String initialItemType;
  final String? initialParentTaskId;

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends _TaskEditorStateBase
    with _TaskEditorActions, _TaskEditorContentPane, _TaskEditorDetailsPane {
  @override
  Widget build(BuildContext context) {
    DebugRebuildCounter.mark(
      'TaskEditorSheet:${widget.task?.id ?? 'new'}',
      logEvery: 5,
    );

    final stages = ref.watch(stagesProvider(widget.boardId)).value ?? [];
    final statusOptions =
        {_status, ...stages.map((stage) => stage.name)}.toList();
    final members = ref.watch(boardMembersProvider(widget.boardId)).value ?? [];
    final memberById = {for (final member in members) member.userId: member};
    final boardTasks =
        ref.watch(boardTasksProvider(widget.boardId)).value ?? [];
    final childTasks =
        _isEditing && (_isStory || _isEpic)
            ? boardTasks
                .where((item) => item.parentTaskId == widget.task!.id)
                .toList()
            : const <KanbanTask>[];
    final availableEpics =
        boardTasks
            .where((item) => item.isEpic && item.id != widget.task?.id)
            .toList();
    final availableStories =
        boardTasks
            .where((item) => item.isStory && item.id != widget.task?.id)
            .toList();
    KanbanTask? activeParentItem;
    if (_parentTaskId != null && _parentTaskId!.isNotEmpty) {
      for (final candidate in boardTasks) {
        if (candidate.id == _parentTaskId) {
          activeParentItem = candidate;
          break;
        }
      }
    }
    final commentsValue =
        _isEditing ? ref.watch(taskCommentsProvider(widget.task!.id)) : null;
    final currentUser = ref.watch(currentUserProvider);
    final task = widget.task;
    final createdBy = _memberEmail(memberById, task?.createdBy);
    final updatedBy = _memberEmail(memberById, task?.updatedBy);

    final leftPaneChildren = _buildContentPane(
      context,
      memberById: memberById,
      childTasks: childTasks,
      commentsValue: commentsValue,
      currentUser: currentUser,
      task: task,
    );
    final rightDetailsChildren = _buildDetailsPane(
      context,
      statusOptions: statusOptions,
      members: members,
      availableEpics: availableEpics,
      availableStories: availableStories,
      task: task,
      createdBy: createdBy,
      updatedBy: updatedBy,
    );

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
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
                          _isEditing
                              ? _canModify
                                  ? (widget.task?.itemNumber != null
                                      ? 'Edit $_itemLabel #${widget.task!.itemNumber}'
                                      : 'Edit $_itemLabel')
                                  : (widget.task?.itemNumber != null
                                      ? 'View $_itemLabel #${widget.task!.itemNumber}'
                                      : 'View $_itemLabel')
                              : 'Add $_itemLabel',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (activeParentItem != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                activeParentItem.isEpic
                                    ? Icons.shield_rounded
                                    : Icons.bookmark_rounded,
                                size: 14,
                                color:
                                    activeParentItem.isEpic
                                        ? const Color(0xFF7C3AED)
                                        : const Color(0xFF0F766E),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                activeParentItem.itemNumber != null
                                    ? '${activeParentItem.isEpic ? "Epic" : "Story"} #${activeParentItem.itemNumber}'
                                    : activeParentItem.title,
                                style: Theme.of(
                                  context,
                                ).textTheme.labelMedium?.copyWith(
                                  color:
                                      activeParentItem.isEpic
                                          ? const Color(0xFF7C3AED)
                                          : const Color(0xFF0F766E),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: Theme.of(context).colorScheme.outline,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                widget.task?.itemNumber != null
                                    ? '$_itemLabel #${widget.task!.itemNumber}'
                                    : _itemLabel,
                                style: Theme.of(
                                  context,
                                ).textTheme.labelMedium?.copyWith(
                                  color:
                                      Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_isEditing)
                    IconButton(
                      tooltip: 'Share link to ${_itemLabel.toLowerCase()}',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: _shareItem,
                    ),
                  if (_isEditing && _canModify)
                    IconButton(
                      tooltip: 'Delete ${_itemLabel.toLowerCase()}',
                      color: Theme.of(context).colorScheme.error,
                      onPressed: _deleting || _saving ? null : _deleteTask,
                      icon:
                          _deleting
                              ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                              : const Icon(Icons.delete_outline_rounded),
                    ),
                  IconButton(
                    tooltip: 'Close (Esc)',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
                            ...leftPaneChildren,
                            const SizedBox(height: 18),
                            ...rightDetailsChildren,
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
                              children: leftPaneChildren,
                            ),
                          ),
                        ),
                        const VerticalDivider(width: 28, thickness: 1),
                        Expanded(
                          flex: 1,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(left: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: rightDetailsChildren,
                            ),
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
    );
  }
}
