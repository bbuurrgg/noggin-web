part of 'task_details_sheet.dart';

/// Fields, lifecycle, keyboard handling and lookups shared by the
/// task details mixins.
abstract class _TaskDetailsStateBase extends ConsumerState<TaskDetailsSheet> {
  bool _overviewExpanded = false;
  bool _updatingCriterion = false;
  bool _uploadingAttachment = false;
  final _commentController = TextEditingController();
  final _commentFocusNode = FocusNode();
  bool _postingComment = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleDetailsKeyEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref
          .read(activityRepositoryProvider)
          .markNotificationsRead(
            boardId: widget.task.boardId,
            taskId: widget.task.id,
          );
      ref.invalidate(notificationsProvider);
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
    HardwareKeyboard.instance.removeHandler(_handleDetailsKeyEvent);
    super.dispose();
  }

  bool _handleDetailsKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!mounted) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    // Esc: Close details modal (or unfocus comment field if focused)
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_commentFocusNode.hasFocus) {
        _commentFocusNode.unfocus();
        return true;
      }
      Navigator.of(context).maybePop();
      return true;
    }

    // Do not trigger 'e' quick edit if user is typing a comment or any text field is focused
    if (_commentFocusNode.hasFocus || isTextEditingFocused()) return false;

    final hasModifier =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed;
    if (hasModifier) return false;

    // 'e': Quick edit
    final isKeyE =
        event.logicalKey == LogicalKeyboardKey.keyE ||
        event.character == 'e' ||
        event.character == 'E';
    if (isKeyE && widget.canEdit) {
      widget.onEdit();
      return true;
    }

    return false;
  }

  String? _imageContentType(String? extension) {
    return switch (extension?.toLowerCase()) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => null,
    };
  }

  String? _memberName(Map<String, KanbanBoardMember> members, String? id) {
    if (id == null || id.isEmpty) {
      return null;
    }
    return members[id]?.displayLabel;
  }

  String? _boardName(List<KanbanBoard> boards, String id) {
    for (final board in boards) {
      if (board.id == id) {
        return board.name;
      }
    }
    return null;
  }
}
