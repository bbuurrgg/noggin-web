part of '../task_editor_sheet.dart';

/// Left pane: title, description, acceptance criteria, children, attachments,
/// AI instruction and comments.
mixin _TaskEditorContentPane on _TaskEditorStateBase, _TaskEditorActions {
  /// How many of [items] are in their board's done stage.
  int _doneCount(List<KanbanTask> items) {
    final stages =
        ref.watch(stagesProvider(widget.boardId)).valueOrNull ?? const [];
    return items.where((item) => isTaskDone(item, stages)).length;
  }

  List<Widget> _buildContentPane(
    BuildContext context, {
    required Map<String, KanbanBoardMember> memberById,
    required List<KanbanTask> childTasks,
    required AsyncValue<List<KanbanTaskComment>>? commentsValue,
    required User? currentUser,
    required KanbanTask? task,
  }) {
    return <Widget>[
      TaskEditorSection(
        title:
            _isEpic
                ? 'Epic Content'
                : _isStory
                ? 'Story Content'
                : _isBug
                ? 'Bug Content'
                : 'Task Content',
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(
                  value: KanbanItemType.epic,
                  label: Text('Epic'),
                  icon: Icon(Icons.shield_rounded),
                ),
                ButtonSegment<String>(
                  value: KanbanItemType.story,
                  label: Text('Story'),
                  icon: Icon(Icons.bookmark_rounded),
                ),
                ButtonSegment<String>(
                  value: KanbanItemType.task,
                  label: Text('Task'),
                  icon: Icon(Icons.check_circle_outline_rounded),
                ),
                ButtonSegment<String>(
                  value: KanbanItemType.bug,
                  label: Text('Bug'),
                  icon: Icon(Icons.bug_report_outlined),
                ),
              ],
              selected: {_itemType},
              onSelectionChanged:
                  _canModify
                      ? (selection) {
                        if (selection.isEmpty) {
                          return;
                        }
                        setState(() {
                          _itemType = KanbanItemType.normalize(selection.first);
                        });
                      }
                      : null,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titleController,
            autofocus: _canModify,
            readOnly: !_canModify,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText:
                  _isEpic
                      ? 'Epic Title'
                      : _isStory
                      ? 'Story Title'
                      : _isBug
                      ? 'Bug Summary'
                      : 'Title',
              hintText:
                  _isEpic
                      ? 'e.g. Mobile Redesign, Q3 Infrastructure'
                      : _isStory
                      ? 'As a user, I want to...'
                      : _isBug
                      ? 'e.g. Null pointer exception on login screen'
                      : null,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                _isEpic
                    ? 'Epic Scope & Objectives'
                    : _isStory
                    ? 'User Story / Narrative'
                    : 'Description',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('Write'),
                    icon: Icon(Icons.edit_note_rounded, size: 16),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('Preview'),
                    icon: Icon(Icons.visibility_rounded, size: 16),
                  ),
                ],
                selected: {_previewDescriptionMarkdown},
                onSelectionChanged: (selection) {
                  setState(() => _previewDescriptionMarkdown = selection.first);
                },
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          if (!_previewDescriptionMarkdown && _canModify) ...[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  MarkdownToolbarButton(
                    tooltip: 'Bold (**text**)',
                    label: 'B',
                    textStyle: const TextStyle(fontWeight: FontWeight.bold),
                    onPressed: () => _insertMarkdownSnippet('**', '**'),
                  ),
                  const SizedBox(width: 4),
                  MarkdownToolbarButton(
                    tooltip: 'Italic (*text*)',
                    label: 'I',
                    textStyle: const TextStyle(fontStyle: FontStyle.italic),
                    onPressed: () => _insertMarkdownSnippet('*', '*'),
                  ),
                  const SizedBox(width: 4),
                  MarkdownToolbarButton(
                    tooltip: 'Heading (### Title)',
                    label: 'H3',
                    textStyle: const TextStyle(fontWeight: FontWeight.bold),
                    onPressed: () => _insertMarkdownSnippet('### '),
                  ),
                  const SizedBox(width: 4),
                  MarkdownToolbarButton(
                    tooltip: 'Inline code (`code`)',
                    label: '</>',
                    onPressed: () => _insertMarkdownSnippet('`', '`'),
                  ),
                  const SizedBox(width: 4),
                  MarkdownToolbarButton(
                    tooltip: 'Code block',
                    icon: Icons.data_object_rounded,
                    onPressed: () => _insertMarkdownSnippet('```\n', '\n```'),
                  ),
                  const SizedBox(width: 4),
                  MarkdownToolbarButton(
                    tooltip: 'Bullet list (- item)',
                    icon: Icons.format_list_bulleted_rounded,
                    onPressed: () => _insertMarkdownSnippet('- '),
                  ),
                  const SizedBox(width: 4),
                  MarkdownToolbarButton(
                    tooltip: 'Checklist (- [ ] item)',
                    icon: Icons.checklist_rounded,
                    onPressed: () => _insertMarkdownSnippet('- [ ] '),
                  ),
                  const SizedBox(width: 4),
                  MarkdownToolbarButton(
                    tooltip: 'Link ([text](url))',
                    icon: Icons.link_rounded,
                    onPressed: () => _insertMarkdownSnippet('[', '](url)'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (_previewDescriptionMarkdown)
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 180),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child:
                  _descriptionController.text.trim().isEmpty
                      ? Text(
                        'Nothing to preview yet. Switch to Write to enter Markdown.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      )
                      : AppMarkdownText(data: _descriptionController.text),
            )
          else
            TextField(
              controller: _descriptionController,
              readOnly: !_canModify,
              minLines: 7,
              maxLines: 14,
              textAlignVertical: TextAlignVertical.top,
              decoration: InputDecoration(
                alignLabelWithHint: true,
                hintText:
                    _isEpic
                        ? 'Broad project milestone, objective, and architectural goals (Markdown supported).'
                        : _isStory
                        ? 'As a <persona>, I want <goal> so that <benefit> (Markdown supported).'
                        : _isBug
                        ? 'Reproduction steps, expected vs actual behavior, and logs/screenshots (Markdown supported).'
                        : 'Task description (Markdown supported).',
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          if (_isStory) ...[
            const SizedBox(height: 16),
            Text(
              'Acceptance Criteria',
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (_acceptanceCriteria.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Define checklist conditions required to complete this story.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ...List.generate(_acceptanceCriteria.length, (index) {
              final criterion = _acceptanceCriteria[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        value: criterion.isCompleted,
                        onChanged:
                            _canModify
                                ? (value) =>
                                    _toggleAcceptanceCriterion(index, value)
                                : null,
                      ),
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
                      if (_canModify)
                        IconButton(
                          tooltip: 'Remove criterion',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => _removeAcceptanceCriterion(index),
                        ),
                    ],
                  ),
                ),
              );
            }),
            if (_canModify)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _criterionController,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: 'Add acceptance criterion',
                        hintText: 'e.g. User receives confirmation email',
                        prefixIcon: const Icon(Icons.checklist_rounded),
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _addAcceptanceCriterion(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Add criterion',
                    onPressed: _addAcceptanceCriterion,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
          ],
        ],
      ),
      if (_isEditing && (_isStory || _isEpic)) ...[
        const SizedBox(height: 18),
        TaskEditorSection(
          title:
              childTasks.isEmpty
                  ? (_isEpic ? 'Child Stories' : 'Child Tasks')
                  : '${_isEpic ? 'Child Stories' : 'Child Tasks'} (${_doneCount(childTasks)}/${childTasks.length})',
          children: [
            if (childTasks.isEmpty)
              Text(
                _isEpic
                    ? 'No stories linked to this epic yet.'
                    : 'No child tasks linked to this story yet.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            else ...[
              ...childTasks.map((child) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          if (child.itemNumber != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    child.isStory
                                        ? const Color(
                                          0xFF0F766E,
                                        ).withValues(alpha: 0.2)
                                        : Theme.of(
                                          context,
                                        ).colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '#${child.itemNumber}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color:
                                      child.isStory
                                          ? const Color(0xFF0F766E)
                                          : Theme.of(
                                            context,
                                          ).colorScheme.onPrimaryContainer,
                                ),
                              ),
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
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              child.status,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
            if (_canModify) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  final currentItem = widget.task;
                  if (currentItem == null) return;
                  Navigator.of(context).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    showTaskModalSheet<void>(
                      context: context,
                      builder:
                          (_) => TaskEditorSheet(
                            boardId: currentItem.boardId,
                            initialStatus: currentItem.status,
                            canEdit: _canModify,
                            initialItemType:
                                _isEpic
                                    ? KanbanItemType.story
                                    : KanbanItemType.task,
                            initialParentTaskId: currentItem.id,
                          ),
                    );
                  });
                },
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(_isEpic ? 'Add Child Story' : 'Add Child Task'),
              ),
            ],
          ],
        ),
      ],
      const SizedBox(height: 18),
      ImageDropZone(
        enabled: _canModify && !_uploadingAttachment,
        onFiles: _attachImages,
        child: TaskAttachmentsEditor(
          urls: _attachmentUrls,
          canEdit: _canModify,
          uploading: _uploadingAttachment,
          onUpload: _uploadAttachment,
          onRemove: _removeAttachment,
        ),
      ),
      if (_isEditing) ...[
        if (_canModify && FeatureFlags.offlineAiEnabled) ...[
          const SizedBox(height: 18),
          TextField(
            controller: _aiController,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Offline AI for this task',
              hintText: '/addDescription Details, /move Done, /delete',
              filled: true,
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _isListening ? 'Stop listening' : 'Voice command',
                    icon: Icon(
                      _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    ),
                    color:
                        _isListening
                            ? Theme.of(context).colorScheme.error
                            : null,
                    onPressed:
                        _runningAi || _saving || _deleting
                            ? null
                            : _toggleListening,
                  ),
                  IconButton(
                    tooltip: 'Run offline AI',
                    icon:
                        _runningAi
                            ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(Icons.auto_awesome_rounded),
                    onPressed: _runningAi ? null : _runAiOnTask,
                  ),
                ],
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (_) => _runAiOnTask(),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          'Comments',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        commentsValue!.when(
          loading:
              () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(),
              ),
          error:
              (error, _) => Text(
                friendlyErrorMessage(
                  error,
                  fallback: 'Could not load comments.',
                ),
              ),
          data:
              (comments) => Column(
                children: [
                  if (comments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('No comments yet.'),
                      ),
                    ),
                  ...comments.map((comment) {
                    final author =
                        comment.authorEmail ??
                        memberById[comment.authorId]?.displayLabel ??
                        'Collaborator';
                    final canDelete =
                        _canModify && comment.authorId == currentUser?.id;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        child: Icon(Icons.chat_bubble_outline_rounded),
                      ),
                      title: Text(comment.body),
                      subtitle: Text(author),
                      trailing:
                          canDelete
                              ? IconButton(
                                tooltip: 'Delete comment',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () => _deleteComment(comment),
                              )
                              : null,
                    );
                  }),
                ],
              ),
        ),
        if (_canModify) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _commentController,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Add comment',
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
                onPressed: _postingComment ? null : _addComment,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (_) => _addComment(),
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
    ];
  }
}
