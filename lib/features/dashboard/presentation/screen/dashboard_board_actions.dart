part of '../dashboard_screen.dart';

/// Sheets and dialogs opened from the dashboard (chat, AI, tasks, boards).
mixin _DashboardBoardActions on _DashboardStateBase {
  void _showGemini(BuildContext context, String boardId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (_) => AiCommandSheet(boardId: boardId),
    );
  }

  void _showChat(BuildContext context, String boardId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (_) => BoardChatSheet(boardId: boardId),
    );
  }

  void _showTask(BuildContext context, String boardId, KanbanTask task) {
    showTaskModalSheet<void>(
      context: context,
      builder:
          (_) => TaskEditorSheet(
            boardId: boardId,
            initialStatus: task.status,
            task: task,
          ),
    );
  }

  void _showCollaborators(BuildContext context, KanbanBoard board) {
    showDialog<void>(
      context: context,
      builder: (_) => CollaboratorsDialog(board: board),
    );
  }

  void _showActivity(BuildContext context, String boardId) {
    showDialog<void>(
      context: context,
      builder: (_) => ActivityDialog(boardId: boardId),
    );
  }

  void _showPendingInvites(BuildContext context) {
    ref
        .read(activityRepositoryProvider)
        .markNotificationsRead(notificationType: 'invite');
    ref.invalidate(notificationsProvider);
    showDialog<void>(
      context: context,
      builder: (_) => const PendingInvitesDialog(),
    );
  }

  void _showAddTask(BuildContext context, String boardId) {
    showTaskModalSheet<void>(
      context: context,
      builder: (_) => TaskEditorSheet(boardId: boardId, initialStatus: 'To Do'),
    );
  }

  void _showRenameBoard(
    BuildContext context,
    WidgetRef ref,
    KanbanBoard board,
  ) {
    final controller = TextEditingController(text: board.name);
    var boardType = board.boardType;
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: board.name.length,
    );

    showDialog(
      context: context,
      builder:
          (context) => StatefulBuilder(
            builder:
                (context, setDialogState) => AlertDialog(
                  title: const Text('Board Settings'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: controller,
                        decoration: const InputDecoration(
                          labelText: 'Board name',
                        ),
                        autofocus: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted:
                            (_) => _renameBoard(
                              context,
                              ref,
                              board,
                              controller.text,
                              boardType,
                            ),
                      ),
                      const SizedBox(height: 16),
                      BoardTypeSelector(
                        value: boardType,
                        onChanged:
                            (value) => setDialogState(() => boardType = value),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed:
                          () => _renameBoard(
                            context,
                            ref,
                            board,
                            controller.text,
                            boardType,
                          ),
                      child: const Text('Save'),
                    ),
                  ],
                ),
          ),
    );
  }

  Future<void> _renameBoard(
    BuildContext context,
    WidgetRef ref,
    KanbanBoard board,
    String name,
    String boardType,
  ) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty ||
        (trimmedName == board.name && boardType == board.boardType)) {
      Navigator.pop(context);
      return;
    }

    try {
      await ref
          .read(boardRepositoryProvider)
          .renameBoard(
            boardId: board.id,
            name: trimmedName,
            boardType: boardType,
          );
      invalidateKanban(ref, boardId: board.id);

      if (context.mounted) {
        Navigator.pop(context);
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detailedErrorMessage(error, fallback: 'Could not rename board.'),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  void _showDeleteBoard(
    BuildContext context,
    WidgetRef ref,
    KanbanBoard board,
  ) {
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Delete Board'),
            content: Text(
              'Are you sure you want to delete "${board.name}"? This will also remove all its tasks.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    final selectedId = ref.read(selectedBoardIdProvider);
                    await ref
                        .read(boardRepositoryProvider)
                        .deleteBoard(board.id);
                    invalidateKanban(ref, boardId: board.id);

                    if (selectedId == board.id) {
                      ref.read(selectedBoardIdProvider.notifier).state =
                          demoBoardId;
                    }

                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    if (context.mounted &&
                        (Scaffold.maybeOf(context)?.isDrawerOpen ?? false)) {
                      Navigator.pop(context);
                    }
                    scaffoldMessenger.showSnackBar(
                      SnackBar(content: Text('Deleted "${board.name}".')),
                    );
                  } catch (error) {
                    scaffoldMessenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          detailedErrorMessage(
                            error,
                            fallback: 'Could not delete this board.',
                          ),
                        ),
                      ),
                    );
                  }
                },
                child: Text(
                  'Delete',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
    );
  }

  void _showLeaveBoard(BuildContext context, WidgetRef ref, KanbanBoard board) {
    showDialog(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Leave Board'),
            content: Text(
              'Leave "${board.name}"? You will lose access until the owner invites you again.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    final selectedId = ref.read(selectedBoardIdProvider);
                    await ref
                        .read(boardMembershipRepositoryProvider)
                        .leaveBoard(board.id);
                    invalidateKanban(ref, boardId: board.id);
                    invalidateBoardCollaboration(ref, board.id);

                    if (selectedId == board.id) {
                      ref.read(selectedBoardIdProvider.notifier).state =
                          demoBoardId;
                    }

                    if (context.mounted) Navigator.pop(context);
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            detailedErrorMessage(
                              error,
                              fallback: 'Could not leave board.',
                            ),
                          ),
                          backgroundColor: Theme.of(context).colorScheme.error,
                        ),
                      );
                    }
                  }
                },
                child: Text(
                  'Leave',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
    );
  }

  void _showAddBoard(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder:
          (_) => NewBoardDialog(
            onCreated: (boardId) {
              _selectBoard(boardId);
            },
          ),
    );
  }
}
