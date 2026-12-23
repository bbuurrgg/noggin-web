part of 'task_details_sheet.dart';

/// Share, resolve, acceptance criteria, attachments, comments and delete.
mixin _TaskDetailsActions on _TaskDetailsStateBase {
  void _shareItem(KanbanTask task) {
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

  Future<void> _resolveItem(KanbanTask itemToResolve) async {
    final stages =
        ref.read(stagesProvider(itemToResolve.boardId)).value ?? const [];
    final doneStage = doneStageOf(stages)?.name ?? 'done';
    try {
      await ref.read(taskRepositoryProvider).resolveItem(itemToResolve.id);
      invalidateBoardTaskSideEffects(ref, itemToResolve.boardId);
      if (mounted) {
        final label = KanbanItemType.label(itemToResolve.itemType);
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
                Text('$label marked as $doneStage!'),
              ],
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detailedErrorMessage(error, fallback: 'Could not resolve item.'),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  Future<void> _toggleAcceptanceCriterion(
    KanbanTask task,
    int index,
    bool? isCompleted,
  ) async {
    if (!widget.canEdit ||
        _updatingCriterion ||
        index < 0 ||
        index >= task.acceptanceCriteria.length) {
      return;
    }

    final updated = List<StoryAcceptanceCriterion>.from(
      task.acceptanceCriteria,
    );
    updated[index] = updated[index].copyWith(isCompleted: isCompleted ?? false);

    setState(() => _updatingCriterion = true);
    try {
      await ref
          .read(taskRepositoryProvider)
          .updateTask(taskId: task.id, acceptanceCriteria: updated);
      invalidateBoardTaskSideEffects(ref, task.boardId);

      if (mounted && task.isStory) {
        final updatedTask = task.copyWith(acceptanceCriteria: updated);
        final ready = await ref
            .read(taskRepositoryProvider)
            .listItemsReadyToResolve(task.boardId);
        if (!mounted) return;
        final stages = ref.read(stagesProvider(task.boardId)).value ?? const [];
        if (ready.contains(task.id)) {
          final doneStage = doneStageOf(stages)?.name ?? 'done';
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
                      'All acceptance criteria completed! Mark Story as $doneStage?',
                    ),
                  ),
                ],
              ),
              action: SnackBarAction(
                label: 'Mark Done',
                onPressed: () => _resolveItem(updatedTask),
              ),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detailedErrorMessage(
                error,
                fallback: 'Could not update acceptance criterion.',
              ),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _updatingCriterion = false);
      }
    }
  }

  Future<void> _uploadImageForTask(KanbanTask task) async {
    if (!widget.canEdit || _uploadingAttachment) return;
    await _attachImagesToTask(task, await pickImageFiles());
  }

  /// Uploads the accepted images of [batch] (picked or dropped) to [task]
  /// and reports the refused files.
  Future<void> _attachImagesToTask(
    KanbanTask task,
    ImageFileBatch batch,
  ) async {
    if (!mounted || batch.isEmpty) return;
    final rejection = batch.rejectionMessage;
    if (!widget.canEdit || _uploadingAttachment || batch.accepted.isEmpty) {
      if (rejection != null) _showAttachmentError(rejection);
      return;
    }

    setState(() => _uploadingAttachment = true);
    try {
      final repository = ref.read(taskRepositoryProvider);
      final uploaded = <String>[];
      for (final image in batch.accepted) {
        uploaded.add(
          await repository.uploadTaskAttachment(
            boardId: task.boardId,
            taskId: task.id,
            fileName: image.fileName,
            bytes: image.bytes,
            contentType: image.contentType,
          ),
        );
      }
      await repository.updateTask(
        taskId: task.id,
        attachmentUrls: [...task.attachmentUrls, ...uploaded],
      );
      invalidateBoardTaskSideEffects(ref, task.boardId);
      if (!mounted) return;
      if (rejection != null) {
        _showAttachmentError(rejection);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              uploaded.length == 1
                  ? 'Image added.'
                  : '${uploaded.length} images added.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        _showAttachmentError(
          friendlyErrorMessage(error, fallback: 'Could not upload that image.'),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _uploadingAttachment = false);
      }
    }
  }

  void _showAttachmentError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  Future<void> _removeImageFromTask(KanbanTask task, String url) async {
    if (!widget.canEdit) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Remove image?'),
            content: const Text(
              'Are you sure you want to remove this image from the task?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Remove'),
              ),
            ],
          ),
    );

    if (confirmed == true && mounted) {
      final nextUrls = task.attachmentUrls.where((u) => u != url).toList();
      await ref
          .read(taskRepositoryProvider)
          .updateTask(taskId: task.id, attachmentUrls: nextUrls);
      invalidateBoardTaskSideEffects(ref, task.boardId);
    }
  }

  Future<void> _addComment(KanbanTask task) async {
    final body = _commentController.text.trim();
    if (!widget.canEdit || body.isEmpty || _postingComment) {
      return;
    }

    final commentId = const Uuid().v4();
    setState(() => _postingComment = true);
    _commentController.clear();
    try {
      await ref
          .read(commentRepositoryProvider)
          .addTaskComment(
            boardId: task.boardId,
            taskId: task.id,
            body: body,
            commentId: commentId,
          );
      ref.invalidate(taskCommentsProvider(task.id));
      ref.invalidate(boardActivityProvider(task.boardId));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Comment posted!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error) {
      if (_commentController.text.trim().isEmpty) {
        _commentController.text = body;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: 'Could not add that comment.',
              ),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _postingComment = false);
      }
    }
  }

  Future<void> _deleteComment(KanbanTaskComment comment) async {
    if (!widget.canEdit) {
      return;
    }
    await ref.read(commentRepositoryProvider).deleteTaskComment(comment.id);
    ref.invalidate(taskCommentsProvider(comment.taskId));
  }

  Future<void> _confirmAndDeleteTask(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final task = widget.task;
    final itemLabel = KanbanItemType.label(task.itemType).toLowerCase();
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('Delete $itemLabel?'),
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

    if (confirmed != true || !context.mounted) {
      return;
    }

    try {
      await ref.read(taskRepositoryProvider).deleteTask(task.id);
      invalidateBoardTaskSideEffects(ref, task.boardId);
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detailedErrorMessage(
                error,
                fallback: 'Could not delete this task.',
              ),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }
}
