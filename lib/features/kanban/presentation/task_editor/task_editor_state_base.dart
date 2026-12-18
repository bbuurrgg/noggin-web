part of '../task_editor_sheet.dart';

/// Form state, lifecycle and small helpers shared by the task editor mixins.
abstract class _TaskEditorStateBase extends ConsumerState<TaskEditorSheet> {
  Future<void> _toggleListening();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _tagsController;
  late final TextEditingController _storyPointsController;
  final _criterionController = TextEditingController();
  final _commentController = TextEditingController();
  final _aiController = TextEditingController();
  late String _itemType;
  String? _parentTaskId;
  int? _storyPoints;
  late List<StoryAcceptanceCriterion> _acceptanceCriteria;
  late String _status;
  late String _priority;
  String? _assigneeId;
  DateTime? _dueAt;
  late final String _draftTaskId = widget.task?.id ?? const Uuid().v4();
  late List<String> _attachmentUrls;
  bool _postingComment = false;
  bool _saving = false;
  bool _deleting = false;
  bool _runningAi = false;
  bool _uploadingAttachment = false;
  final _speechToText = SpeechToText();
  bool _isListening = false;
  bool _previewDescriptionMarkdown = false;

  void _insertMarkdownSnippet(String prefix, [String suffix = '']) {
    final text = _descriptionController.text;
    final selection = _descriptionController.selection;
    final start = selection.start >= 0 ? selection.start : text.length;
    final end = selection.end >= 0 ? selection.end : text.length;
    final selectedText = text.substring(start, end);

    final replacement = '$prefix$selectedText$suffix';
    final newText = text.replaceRange(start, end, replacement);

    _descriptionController.value = TextEditingValue(
      text: newText,
      selection: TextSelection(
        baseOffset: start + prefix.length,
        extentOffset: start + prefix.length + selectedText.length,
      ),
    );
    setState(() {});
  }

  bool get _isEditing => widget.task != null;
  bool get _canModify => widget.canEdit;
  bool get _isEpic => _itemType == KanbanItemType.epic;
  bool get _isStory => _itemType == KanbanItemType.story;
  bool get _isTask => _itemType == KanbanItemType.task;
  bool get _isBug => _itemType == KanbanItemType.bug;
  String get _itemLabel => KanbanItemType.label(_itemType);

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _titleController = TextEditingController(text: task?.title ?? '');
    _descriptionController = TextEditingController(
      text: task?.description ?? '',
    );
    _tagsController = TextEditingController(
      text: (task?.tags ?? []).join(', '),
    );
    _itemType = KanbanItemType.normalize(
      task?.itemType ?? widget.initialItemType,
    );
    _parentTaskId = task?.parentTaskId ?? widget.initialParentTaskId;
    _storyPoints = task?.storyPoints;
    _storyPointsController = TextEditingController(
      text: task?.storyPoints != null ? task!.storyPoints.toString() : '',
    );
    _acceptanceCriteria = List<StoryAcceptanceCriterion>.from(
      task?.acceptanceCriteria ?? const [],
    );
    _status = task == null ? widget.initialStatus : task.status;
    _priority = TaskPriority.normalize(task?.priority);
    _assigneeId = task?.assigneeId;
    _dueAt = task?.dueAt;
    _attachmentUrls = List<String>.from(task?.attachmentUrls ?? const []);

    if (widget.initialVoiceMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _toggleListening());
    }

    if (task != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        ref
            .read(activityRepositoryProvider)
            .markNotificationsRead(boardId: widget.boardId, taskId: task.id);
        ref.invalidate(notificationsProvider);
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _tagsController.dispose();
    _storyPointsController.dispose();
    _criterionController.dispose();
    _commentController.dispose();
    _aiController.dispose();
    _speechToText.stop();
    super.dispose();
  }

  String? _memberEmail(Map<String, KanbanBoardMember> members, String? id) {
    if (id == null || id.isEmpty) {
      return null;
    }
    return members[id]?.displayLabel;
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.month}/${local.day}/${local.year} $hour:$minute';
  }

  String _formatDate(DateTime value) {
    final local = value.toLocal();
    return '${local.month}/${local.day}/${local.year}';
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
}
