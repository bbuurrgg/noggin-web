part of 'task_details_sheet.dart';

/// Main column: readiness banner, description, acceptance criteria, child
/// items, attachments and comments.
mixin _TaskDetailsMainContent
    on
        _TaskDetailsStateBase,
        _TaskDetailsActions,
        _TaskDetailsHierarchyActions {
  List<Widget> _buildMainContent(
    BuildContext context, {
    required List<KanbanTask> boardTasks,
    required KanbanTask task,
    required List<KanbanTask> childTasks,
    required int completedChildrenCount,
    required int completedCriteriaCount,
    required bool canEdit,
    required User? currentUser,
    required AsyncValue<List<KanbanTaskComment>> commentsValue,
    required Map<String, KanbanBoardMember> memberById,
    required String? description,
    required List<KanbanStage> stages,
    required bool isStoryReady,
    required bool isEpicReady,
  }) {
    return <Widget>[
      if (isStoryReady) ...[
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF16A34A),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All child tasks & criteria completed',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'This story is ready to be marked as Done.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(),
                    ),
                  ],
                ),
              ),
              if (canEdit)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _resolveItem(task, stages),
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('Mark Done'),
                ),
            ],
          ),
        ),
      ] else if (isEpicReady) ...[
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.verified_rounded,
                color: Color(0xFF7C3AED),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All child stories completed',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'All stories under this epic are completed.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(),
                    ),
                  ],
                ),
              ),
              if (canEdit)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _resolveItem(task, stages),
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('Resolve Epic'),
                ),
            ],
          ),
        ),
      ],
      TaskDetailsSection(
        title:
            task.isEpic
                ? 'Epic Scope & Objectives'
                : task.isStory
                ? 'User Story'
                : 'Description',
        child: DriveLinkPreviewBlock(
          text: description,
          emptyText:
              task.isEpic
                  ? 'No epic scope defined.'
                  : task.isStory
                  ? 'No user story narrative.'
                  : 'No description.',
          linksValue: ref.watch(driveLinksForTaskProvider(task.id)),
        ),
      ),
      if (task.isStory) ...[
        const SizedBox(height: 14),
        TaskDetailsSection(
          title:
              task.acceptanceCriteria.isEmpty
                  ? 'Acceptance Criteria'
                  : 'Acceptance Criteria ($completedCriteriaCount/${task.acceptanceCriteria.length})',
          child:
              task.acceptanceCriteria.isEmpty
                  ? Text(
                    'No acceptance criteria defined.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                  : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value:
                              completedCriteriaCount /
                              task.acceptanceCriteria.length,
                          color: storyAccentColor,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...List.generate(task.acceptanceCriteria.length, (index) {
                        final criterion = task.acceptanceCriteria[index];
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap:
                              canEdit
                                  ? () => _toggleAcceptanceCriterion(
                                    task,
                                    index,
                                    !criterion.isCompleted,
                                  )
                                  : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: criterion.isCompleted,
                                  visualDensity: VisualDensity.compact,
                                  onChanged:
                                      canEdit
                                          ? (value) =>
                                              _toggleAcceptanceCriterion(
                                                task,
                                                index,
                                                value,
                                              )
                                          : null,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: AppMarkdownText(
                                    data: criterion.text,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium?.copyWith(
                                      decoration:
                                          criterion.isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                      color:
                                          criterion.isCompleted
                                              ? Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant
                                              : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
        ),
      ],
      if (task.isStory || task.isEpic) ...[
        const SizedBox(height: 14),
        TaskDetailsSection(
          title:
              childTasks.isEmpty
                  ? (task.isEpic ? 'Child Stories' : 'Child Tasks')
                  : '${task.isEpic ? 'Child Stories' : 'Child Tasks'} ($completedChildrenCount/${childTasks.length})',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (childTasks.isEmpty)
                Text(
                  task.isEpic
                      ? 'No stories linked to this epic yet.'
                      : 'No child tasks linked to this story yet.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: completedChildrenCount / childTasks.length,
                    color:
                        (isStoryReady || isEpicReady)
                            ? const Color(0xFF10B981)
                            : task.isEpic
                            ? epicAccentColor
                            : storyAccentColor,
                  ),
                ),
                const SizedBox(height: 10),
                ...childTasks.map((child) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _openChildTaskDetails(child),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              if (child.isStory)
                                const Padding(
                                  padding: EdgeInsets.only(right: 6),
                                  child: TaskBadge(
                                    label: 'Story',
                                    color: storyAccentColor,
                                    icon: Icons.bookmark_rounded,
                                  ),
                                ),
                              if (child.itemNumber != null) ...[
                                TaskBadge(
                                  label: '#${child.itemNumber}',
                                  color:
                                      child.isStory
                                          ? storyAccentColor
                                          : Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  child.title,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              TaskBadge(
                                label: child.status,
                                color: fallbackStatusColor(child.status),
                              ),
                              if (canEdit && task.isEpic) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  icon: const Icon(
                                    Icons.link_off_rounded,
                                    size: 18,
                                  ),
                                  tooltip: 'Detach from Epic (make standalone)',
                                  visualDensity: VisualDensity.compact,
                                  onPressed:
                                      () => _detachChildStoryFromEpic(
                                        child,
                                        task,
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
              if (canEdit) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _openAddChildTaskSheet(task),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        task.isEpic ? 'Add Child Story' : 'Add Child Task',
                      ),
                    ),
                    if (task.isEpic)
                      OutlinedButton.icon(
                        onPressed:
                            () => _openLinkExistingStorySheet(task, boardTasks),
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: const Text('Link Existing Story'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
      const SizedBox(height: 14),
      ImageDropZone(
        enabled: canEdit && !_uploadingAttachment,
        onFiles: (batch) => _attachImagesToTask(task, batch),
        child: TaskDetailsSection(
          title: 'Images',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (task.attachmentUrls.isEmpty) ...[
                Text(
                  emptyImagesHint(canEdit: canEdit),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed:
                        _uploadingAttachment
                            ? null
                            : () => _uploadImageForTask(task),
                    icon:
                        _uploadingAttachment
                            ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(Icons.upload_file_rounded, size: 16),
                    label: const Text('Add Image'),
                  ),
                ],
              ] else ...[
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children:
                      task.attachmentUrls.map((url) {
                        return Stack(
                          children: [
                            Tooltip(
                              message: 'Click to view full image',
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => showAttachmentImage(context, url),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: AttachmentImage(
                                    url: url,
                                    width: 132,
                                    height: 132,
                                    fit: BoxFit.cover,
                                    loadingBuilder: (
                                      context,
                                      child,
                                      loadingProgress,
                                    ) {
                                      if (loadingProgress == null) return child;
                                      return Container(
                                        width: 132,
                                        height: 132,
                                        color:
                                            Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                        child: const Center(
                                          child: SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            Container(
                                              width: 132,
                                              height: 132,
                                              color:
                                                  Theme.of(context)
                                                      .colorScheme
                                                      .surfaceContainerHighest,
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(
                                                    Icons.broken_image_outlined,
                                                    size: 28,
                                                    color:
                                                        Theme.of(
                                                          context,
                                                        ).colorScheme.outline,
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'Image error',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          fontSize: 10,
                                                          color:
                                                              Theme.of(context)
                                                                  .colorScheme
                                                                  .outline,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                  ),
                                ),
                              ),
                            ),
                            if (canEdit)
                              Positioned(
                                top: 4,
                                right: 4,
                                child: IconButton.filledTonal(
                                  tooltip: 'Remove image',
                                  iconSize: 14,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 28,
                                    height: 28,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed:
                                      () => _removeImageFromTask(task, url),
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ),
                          ],
                        );
                      }).toList(),
                ),
                if (canEdit) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed:
                        _uploadingAttachment
                            ? null
                            : () => _uploadImageForTask(task),
                    icon:
                        _uploadingAttachment
                            ? const SizedBox.square(
                              dimension: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(
                              Icons.add_photo_alternate_rounded,
                              size: 16,
                            ),
                    label: const Text('Add Image'),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      TaskDetailsSection(
        title: 'Comments',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            commentsValue.when(
              loading:
                  () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: LinearProgressIndicator(),
                  ),
              error:
                  (error, _) => Text(
                    friendlyErrorMessage(
                      error,
                      fallback: 'Could not load comments.',
                    ),
                  ),
              data: (comments) {
                if (comments.isEmpty) {
                  return Text(
                    'No comments yet.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  );
                }

                return Column(
                  children: [
                    for (var i = 0; i < comments.length; i++) ...[
                      TaskCommentTile(
                        body: comments[i].body,
                        author:
                            comments[i].authorEmail ??
                            _memberName(memberById, comments[i].authorId) ??
                            'Collaborator',
                        createdAt: comments[i].createdAt,
                        canDelete:
                            canEdit && comments[i].authorId == currentUser?.id,
                        onDelete: () => _deleteComment(comments[i]),
                      ),
                      if (i != comments.length - 1) const Divider(height: 18),
                    ],
                  ],
                );
              },
            ),
            if (canEdit) ...[
              const SizedBox(height: 14),
              TextField(
                controller: _commentController,
                focusNode: _commentFocusNode,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Add comment',
                  hintText: 'Write a comment... (Enter or Send)',
                  filled: true,
                  suffixIcon: IconButton(
                    tooltip: 'Post comment',
                    icon:
                        _postingComment
                            ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(Icons.send_rounded),
                    onPressed: _postingComment ? null : () => _addComment(task),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => _addComment(task),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text(
                'Viewers can read comments but cannot add new ones.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    ];
  }
}
