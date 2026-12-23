part of '../task_editor_sheet.dart';

/// Save, delete, attachments, comments, AI and voice actions of the editor.
mixin _TaskEditorActions on _TaskEditorStateBase {
  void _addAcceptanceCriterion() {
    if (!_canModify) {
      return;
    }
    final text = _criterionController.text.trim();
    if (text.isEmpty) {
      return;
    }
    setState(() {
      _acceptanceCriteria = [
        ..._acceptanceCriteria,
        StoryAcceptanceCriterion(id: const Uuid().v4(), text: text),
      ];
      _criterionController.clear();
    });
  }

  void _toggleAcceptanceCriterion(int index, bool? isCompleted) {
    if (!_canModify || index < 0 || index >= _acceptanceCriteria.length) {
      return;
    }
    setState(() {
      final next = List<StoryAcceptanceCriterion>.from(_acceptanceCriteria);
      next[index] = next[index].copyWith(isCompleted: isCompleted ?? false);
      _acceptanceCriteria = next;
    });
  }

  void _removeAcceptanceCriterion(int index) {
    if (!_canModify || index < 0 || index >= _acceptanceCriteria.length) {
      return;
    }
    setState(() {
      final next = List<StoryAcceptanceCriterion>.from(_acceptanceCriteria)
        ..removeAt(index);
      _acceptanceCriteria = next;
    });
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    if (!_canModify || title.isEmpty || _saving) return;

    // Include any typed-but-not-yet-added acceptance criterion when saving a Story.
    final pendingCriterion = _criterionController.text.trim();
    if (_isStory && pendingCriterion.isNotEmpty) {
      _acceptanceCriteria = [
        ..._acceptanceCriteria,
        StoryAcceptanceCriterion(id: const Uuid().v4(), text: pendingCriterion),
      ];
      _criterionController.clear();
    }

    setState(() => _saving = true);

    if (_isEditing) {
      final canOverwrite = await _confirmOverwriteIfChanged();
      if (!canOverwrite) {
        if (mounted) {
          setState(() => _saving = false);
        }
        return;
      }

      await ref
          .read(taskRepositoryProvider)
          .updateTask(
            taskId: widget.task!.id,
            title: title,
            description: description,
            stageName: _status,
            priority: _priority,
            assigneeId: _assigneeId ?? '',
            dueAt: _dueAt,
            clearDueAt: _dueAt == null,
            attachmentUrls: _attachmentUrls,
            tags: TaskTags.parse(_tagsController.text),
            itemType: _itemType,
            parentTaskId: _isEpic ? null : _parentTaskId,
            clearParentTaskId:
                _isEpic || _parentTaskId == null || _parentTaskId!.isEmpty,
            storyPoints: _isStory ? _storyPoints : null,
            clearStoryPoints: !_isStory || _storyPoints == null,
            acceptanceCriteria:
                _isStory
                    ? _acceptanceCriteria
                    : const <StoryAcceptanceCriterion>[],
          );

      // Post any pending comment before closing.
      final pendingComment = _commentController.text.trim();
      if (!_postingComment && pendingComment.isNotEmpty) {
        _commentController.clear();
        await ref
            .read(commentRepositoryProvider)
            .addTaskComment(
              boardId: widget.boardId,
              taskId: widget.task!.id,
              body: pendingComment,
              commentId: const Uuid().v4(),
            );
      }
    } else {
      await ref
          .read(taskRepositoryProvider)
          .createTask(
            boardId: widget.boardId,
            title: title,
            description: description,
            stageName: _status,
            priority: _priority,
            assigneeId: _assigneeId,
            dueAt: _dueAt,
            tags: TaskTags.parse(_tagsController.text),
            itemType: _itemType,
            parentTaskId: _isEpic ? null : _parentTaskId,
            storyPoints: _isStory ? _storyPoints : null,
            acceptanceCriteria:
                _isStory
                    ? _acceptanceCriteria
                    : const <StoryAcceptanceCriterion>[],
            attachmentUrls: _attachmentUrls,
          );
    }
    invalidateBoardTaskSideEffects(ref, widget.boardId);

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<bool> _confirmOverwriteIfChanged() async {
    final originalTask = widget.task;
    if (originalTask == null) {
      return true;
    }

    final tasks = await ref
        .read(taskRepositoryProvider)
        .listTasks(originalTask.boardId);
    KanbanTask? latestTask;
    for (final task in tasks) {
      if (task.id == originalTask.id) {
        latestTask = task;
        break;
      }
    }

    if (latestTask == null ||
        !latestTask.updatedAt.isAfter(originalTask.updatedAt)) {
      return true;
    }

    if (!mounted) {
      return false;
    }

    final overwrite = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Task changed'),
            content: const Text(
              'Someone else updated this task after you opened it. Save your changes anyway?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Review'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save Anyway'),
              ),
            ],
          ),
    );

    return overwrite ?? false;
  }

  Future<void> _deleteTask() async {
    final task = widget.task;
    if (!_canModify || task == null || _deleting || _saving) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete task?'),
            content: Text(
              'This will permanently delete "${task.title}" and its comments.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _deleting = true);
    try {
      await ref.read(taskRepositoryProvider).deleteTask(task.id);
      invalidateBoardTaskSideEffects(ref, widget.boardId);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          detailedErrorMessage(error, fallback: 'Could not delete this task.'),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _deleting = false);
      }
    }
  }

  Future<void> _pickDueDate() async {
    if (!_canModify) {
      return;
    }

    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 10),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() => _dueAt = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _uploadAttachment() async {
    if (!_canModify || _uploadingAttachment) {
      return;
    }
    await _attachImages(await pickImageFiles());
  }

  /// Uploads the accepted images of [batch] (picked or dropped) and reports
  /// the refused files.
  Future<void> _attachImages(ImageFileBatch batch) async {
    if (!mounted || batch.isEmpty) {
      return;
    }
    final rejection = batch.rejectionMessage;
    if (!_canModify || _uploadingAttachment || batch.accepted.isEmpty) {
      if (rejection != null) _showMessage(rejection, isError: true);
      return;
    }

    setState(() => _uploadingAttachment = true);
    try {
      final repository = ref.read(taskRepositoryProvider);
      final uploaded = <String>[];
      for (final image in batch.accepted) {
        uploaded.add(
          await repository.uploadTaskAttachment(
            boardId: widget.boardId,
            taskId: _draftTaskId,
            fileName: image.fileName,
            bytes: image.bytes,
            contentType: image.contentType,
          ),
        );
      }
      final nextUrls = [..._attachmentUrls, ...uploaded];
      if (_isEditing && widget.task != null) {
        await repository.updateTask(
          taskId: widget.task!.id,
          attachmentUrls: nextUrls,
        );
        invalidateBoardTaskSideEffects(ref, widget.boardId);
      }
      if (!mounted) {
        return;
      }
      setState(() => _attachmentUrls = nextUrls);
      if (rejection != null) _showMessage(rejection, isError: true);
    } catch (error) {
      if (mounted) {
        _showMessage(
          detailedErrorMessage(error, fallback: 'Could not upload that image.'),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _uploadingAttachment = false);
      }
    }
  }

  void _shareItem() {
    final task = widget.task;
    if (task == null) return;
    final itemLabel = KanbanItemType.label(task.itemType);
    final itemNumberStr = task.itemNumber != null ? ' #${task.itemNumber}' : '';

    final baseUri = Uri.base;
    final shareUri = baseUri.replace(
      queryParameters: {
        ...baseUri.queryParameters,
        'boardId': task.boardId,
        'taskId': task.id,
      },
    );

    Clipboard.setData(ClipboardData(text: shareUri.toString()));

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Link to $itemLabel$itemNumberStr copied to clipboard!',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _removeAttachment(String url) async {
    if (!_canModify || _saving || _uploadingAttachment) {
      return;
    }

    final nextUrls = _attachmentUrls.where((item) => item != url).toList();
    setState(() => _attachmentUrls = nextUrls);
    if (_isEditing && widget.task != null) {
      await ref
          .read(taskRepositoryProvider)
          .updateTask(taskId: widget.task!.id, attachmentUrls: nextUrls);
      invalidateBoardTaskSideEffects(ref, widget.boardId);
    }
  }

  Future<void> _runAiOnTask() async {
    final task = widget.task;
    final instruction = _aiController.text.trim();
    if (isCommandHelpRequest(instruction)) {
      _showTaskCommandHelp();
      return;
    }
    if (!_canModify ||
        task == null ||
        instruction.isEmpty ||
        _runningAi ||
        _saving ||
        _deleting) {
      return;
    }

    setState(() => _runningAi = true);
    try {
      final stages = await ref
          .read(stageRepositoryProvider)
          .listStages(widget.boardId);
      final command = await ref
          .read(onDeviceLlmTaskCommandServiceProvider)
          .planSingleTaskCommand(
            instruction: instruction,
            task: KanbanTask(
              id: task.id,
              boardId: task.boardId,
              title: _titleController.text.trim(),
              description: _descriptionController.text.trim(),
              status: _status,
              priority: _priority,
              sortOrder: task.sortOrder,
              createdAt: task.createdAt,
              updatedAt: task.updatedAt,
              assigneeId: _assigneeId,
              createdBy: task.createdBy,
              updatedBy: task.updatedBy,
              dueAt: _dueAt,
              attachmentUrls: _attachmentUrls,
              tags: TaskTags.parse(_tagsController.text),
              itemNumber: task.itemNumber,
            ),
            stages: stages.map((stage) => stage.name).toList(),
          );

      if (!mounted) return;

      switch (command.type) {
        case AiTaskCommandType.move:
          if (command.status != null &&
              stages.any((stage) => stage.name == command.status)) {
            setState(() => _status = command.status!);
          }
          break;
        case AiTaskCommandType.edit:
          if (command.title != null && command.title!.isNotEmpty) {
            _titleController.text = command.title!;
          }
          if (command.description != null) {
            _descriptionController.text = command.description!;
          }
          if (command.status != null &&
              stages.any((stage) => stage.name == command.status)) {
            setState(() => _status = command.status!);
          }
          break;
        case AiTaskCommandType.clearDescription:
          _descriptionController.clear();
          break;
        case AiTaskCommandType.delete:
          await ref.read(taskRepositoryProvider).deleteTask(task.id);
          invalidateBoardTaskSideEffects(ref, widget.boardId);
          if (mounted) Navigator.of(context).pop();
          break;
        case AiTaskCommandType.createBoard:
        case AiTaskCommandType.renameBoard:
        case AiTaskCommandType.addStage:
        case AiTaskCommandType.openTask:
        case AiTaskCommandType.openBoard:
        case AiTaskCommandType.create:
        case AiTaskCommandType.createMany:
        case AiTaskCommandType.batch:
        case AiTaskCommandType.unknown:
          throw const AiCommandException(
            'AI returned an unsupported task action.',
          );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallback: 'Could not run that AI command.',
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _runningAi = false);
      }
    }
  }

  @override
  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speechToText.stop();
      if (mounted) {
        setState(() => _isListening = false);
      }
      return;
    }

    final available = await _speechToText.initialize();
    if (!available || !mounted) {
      _showMessage(
        'Microphone permission is required for spoken commands.',
        isError: true,
      );
      return;
    }

    setState(() => _isListening = true);
    await _speechToText.listen(
      listenOptions: SpeechListenOptions(
        listenFor: const Duration(minutes: 1),
        pauseFor: const Duration(seconds: 4),
      ),
      onResult: (result) {
        if (!result.finalResult) {
          _aiController.text = result.recognizedWords;
          return;
        }
        _handleFinalTranscript(result.recognizedWords);
      },
    );
  }

  Future<void> _handleFinalTranscript(String transcript) async {
    await _speechToText.stop();
    if (!mounted) {
      return;
    }

    _aiController.text = transcript;
    _aiController.selection = TextSelection.collapsed(
      offset: transcript.length,
    );
    setState(() => _isListening = false);
    await _runAiOnTask();
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : null,
      ),
    );
  }

  void _showTaskCommandHelp() {
    showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Task Commands'),
            content: const SingleChildScrollView(
              child: Text(
                'These commands apply to the open task:\n'
                '\n'
                '/description Description text\n'
                '/addDescription Description text\n'
                '/setDescription Description text\n'
                '/clearDescription\n'
                '/move Done\n'
                '/rename New task title\n'
                '/delete\n'
                '\n'
                'Use /commands or /help from the board command sheet to see board, project, and stage commands.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
    );
  }

  Future<void> _addComment() async {
    final task = widget.task;
    final body = _commentController.text.trim();
    if (!_canModify || task == null || body.isEmpty || _postingComment) {
      return;
    }

    final commentId = const Uuid().v4();
    setState(() => _postingComment = true);
    _commentController.clear();
    try {
      await ref
          .read(commentRepositoryProvider)
          .addTaskComment(
            boardId: widget.boardId,
            taskId: task.id,
            body: body,
            commentId: commentId,
          );
      ref.invalidate(boardActivityProvider(widget.boardId));
    } catch (error) {
      if (_commentController.text.trim().isEmpty) {
        _commentController.text = body;
      }
      if (mounted) {
        _showMessage(
          friendlyErrorMessage(error, fallback: 'Could not add that comment.'),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _postingComment = false);
      }
    }
  }

  Future<void> _deleteComment(KanbanTaskComment comment) async {
    if (!_canModify) {
      return;
    }
    await ref.read(commentRepositoryProvider).deleteTaskComment(comment.id);
    ref.invalidate(taskCommentsProvider(comment.taskId));
  }

  void _setTagEnabled(String tag, bool enabled) {
    final tags = TaskTags.parse(_tagsController.text).toSet();
    if (enabled) {
      tags.add(tag);
    } else {
      tags.remove(tag);
    }
    setState(() {
      _tagsController.text = tags.join(', ');
    });
  }
}
