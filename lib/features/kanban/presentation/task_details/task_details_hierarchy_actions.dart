part of 'task_details_sheet.dart';

/// Epic / story / child task navigation and re-parenting dialogs.
mixin _TaskDetailsHierarchyActions on _TaskDetailsStateBase {
  void _openAddChildTaskSheet(KanbanTask parentItem) {
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showTaskModalSheet<void>(
        context: context,
        builder:
            (_) => TaskEditorSheet(
              boardId: parentItem.boardId,
              initialStatus: parentItem.status,
              canEdit: widget.canEdit,
              initialItemType:
                  parentItem.isEpic
                      ? KanbanItemType.story
                      : KanbanItemType.task,
              initialParentTaskId: parentItem.id,
            ),
      );
    });
  }

  void _openTaskDetails(KanbanTask target) {
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showTaskModalSheet<void>(
        context: context,
        builder:
            (sheetContext) => TaskDetailsSheet(
              task: target,
              canEdit: widget.canEdit,
              onEdit: () {
                Navigator.of(sheetContext).pop();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) {
                    return;
                  }
                  showTaskModalSheet<void>(
                    context: context,
                    builder:
                        (_) => TaskEditorSheet(
                          boardId: target.boardId,
                          initialStatus: target.status,
                          task: target,
                          canEdit: widget.canEdit,
                        ),
                  );
                });
              },
            ),
      );
    });
  }

  void _openChildTaskDetails(KanbanTask childTask) =>
      _openTaskDetails(childTask);

  Future<void> _promptChangeStoryPoints(KanbanTask currentTask) async {
    final controller = TextEditingController(
      text:
          currentTask.storyPoints != null
              ? currentTask.storyPoints.toString()
              : '',
    );
    int? selectedPoints = currentTask.storyPoints;

    final updated = await showDialog<bool>(
      context: context,
      builder:
          (dialogCtx) => StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: const Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: storyAccentColor),
                    SizedBox(width: 8),
                    Text('Story Points'),
                  ],
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Enter story points (blank = unestimated):'),
                      const SizedBox(height: 10),
                      TextField(
                        controller: controller,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          hintText: 'Add points (e.g. 5)',
                          prefixIcon: const Icon(Icons.bolt_rounded),
                          suffixIcon:
                              controller.text.isNotEmpty
                                  ? IconButton(
                                    icon: const Icon(
                                      Icons.clear_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      controller.clear();
                                      setDialogState(
                                        () => selectedPoints = null,
                                      );
                                    },
                                  )
                                  : null,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onChanged: (val) {
                          final trimmed = val.trim();
                          setDialogState(() {
                            selectedPoints =
                                trimmed.isEmpty ? null : int.tryParse(trimmed);
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Quick Presets:',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children:
                            [1, 2, 3, 5, 8, 13, 20].map((pts) {
                              final isSelected = selectedPoints == pts;
                              return ChoiceChip(
                                label: Text('$pts pts'),
                                selected: isSelected,
                                onSelected: (sel) {
                                  setDialogState(() {
                                    if (sel) {
                                      selectedPoints = pts;
                                      controller.text = pts.toString();
                                    } else {
                                      selectedPoints = null;
                                      controller.clear();
                                    }
                                  });
                                },
                              );
                            }).toList(),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogCtx, true),
                    child: const Text('Save'),
                  ),
                ],
              );
            },
          ),
    );

    if (updated == true && mounted) {
      final points =
          controller.text.trim().isEmpty
              ? null
              : int.tryParse(controller.text.trim());
      await ref
          .read(kanbanRepositoryProvider)
          .updateTask(
            taskId: currentTask.id,
            storyPoints: points,
            clearStoryPoints: points == null,
          );
      invalidateBoardTaskSideEffects(ref, currentTask.boardId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              points != null
                  ? 'Story points updated to $points pts'
                  : 'Story points cleared (unestimated)',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _promptSelectParentEpic(
    KanbanTask story,
    List<KanbanTask> boardTasks,
  ) async {
    final availableEpics =
        boardTasks
            .where((candidate) => candidate.isEpic && candidate.id != story.id)
            .toList();

    if (availableEpics.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No Epics found in this project. Create an Epic first.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    String? selectedEpicId = story.parentTaskId;

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogCtx) => StatefulBuilder(
            builder: (context, setDialogState) {
              return AlertDialog(
                title: Row(
                  children: [
                    const Icon(Icons.shield_rounded, color: epicAccentColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        story.parentTaskId != null
                            ? 'Change Parent Epic'
                            : 'Assign to Parent Epic',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 480,
                  child: SingleChildScrollView(
                    child: RadioGroup<String?>(
                      groupValue: selectedEpicId,
                      onChanged:
                          (val) => setDialogState(() => selectedEpicId = val),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RadioListTile<String?>(
                            value: null,
                            title: const Text(
                              'None (No Epic) - Standalone Story',
                            ),
                            subtitle: const Text('Remove from parent Epic'),
                            secondary: const Icon(
                              Icons.link_off_rounded,
                              color: Colors.grey,
                            ),
                          ),
                          const Divider(),
                          ...availableEpics.map((epic) {
                            final epicLabel =
                                epic.itemNumber != null
                                    ? 'Epic #${epic.itemNumber} · ${epic.title}'
                                    : epic.title;
                            return RadioListTile<String?>(
                              value: epic.id,
                              title: Text(
                                epicLabel,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text('Status: ${epic.status}'),
                              secondary: const Icon(
                                Icons.shield_rounded,
                                color: epicAccentColor,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogCtx, true),
                    child: const Text('Save'),
                  ),
                ],
              );
            },
          ),
    );

    if (confirmed == true && mounted) {
      if (selectedEpicId == null) {
        await ref
            .read(kanbanRepositoryProvider)
            .updateTask(taskId: story.id, clearParentTaskId: true);
        invalidateBoardTaskSideEffects(ref, story.boardId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Story "${story.title}" detached from Epic.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        await ref
            .read(kanbanRepositoryProvider)
            .updateTask(taskId: story.id, parentTaskId: selectedEpicId);
        invalidateBoardTaskSideEffects(ref, story.boardId);
        final assignedEpic = availableEpics.firstWhere(
          (e) => e.id == selectedEpicId,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Story moved into "${assignedEpic.title}".'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _detachChildStoryFromEpic(
    KanbanTask childStory,
    KanbanTask epic,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Detach story?'),
            content: Text(
              'Remove "${childStory.title}" from "${epic.title}"? The story will remain on the board as a standalone story.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Detach'),
              ),
            ],
          ),
    );

    if (confirmed == true && mounted) {
      await ref
          .read(kanbanRepositoryProvider)
          .updateTask(taskId: childStory.id, clearParentTaskId: true);
      invalidateBoardTaskSideEffects(ref, epic.boardId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Removed "${childStory.title}" from "${epic.title}".',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _openLinkExistingStorySheet(
    KanbanTask epic,
    List<KanbanTask> boardTasks,
  ) async {
    final unlinkedStories =
        boardTasks
            .where((item) => item.isStory && item.parentTaskId != epic.id)
            .toList();

    if (unlinkedStories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No other stories available to link in this board.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final selectedStoryId = await showDialog<String>(
      context: context,
      builder:
          (dialogCtx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.link_rounded, color: epicAccentColor),
                SizedBox(width: 8),
                Text('Link Story to Epic'),
              ],
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children:
                      unlinkedStories.map((story) {
                        final hasParent =
                            story.parentTaskId != null &&
                            story.parentTaskId!.isNotEmpty;
                        KanbanTask? otherParent;
                        if (hasParent) {
                          for (final t in boardTasks) {
                            if (t.id == story.parentTaskId) {
                              otherParent = t;
                              break;
                            }
                          }
                        }
                        final subtitleText =
                            hasParent
                                ? 'Currently in: ${otherParent?.title ?? "Another Epic"}'
                                : 'Standalone Story · ${story.status}';

                        return ListTile(
                          leading: const Icon(
                            Icons.bookmark_rounded,
                            color: storyAccentColor,
                          ),
                          title: Text(
                            story.itemNumber != null
                                ? 'Story #${story.itemNumber} · ${story.title}'
                                : story.title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(subtitleText),
                          trailing: const Icon(
                            Icons.add_circle_outline_rounded,
                            size: 20,
                          ),
                          onTap: () => Navigator.pop(dialogCtx, story.id),
                        );
                      }).toList(),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
            ],
          ),
    );

    if (selectedStoryId != null && mounted) {
      await ref
          .read(kanbanRepositoryProvider)
          .updateTask(taskId: selectedStoryId, parentTaskId: epic.id);
      invalidateBoardTaskSideEffects(ref, epic.boardId);
      final linkedStory = unlinkedStories.firstWhere(
        (s) => s.id == selectedStoryId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Linked "${linkedStory.title}" to this Epic.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}
