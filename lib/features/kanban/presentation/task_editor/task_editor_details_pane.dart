part of '../task_editor_sheet.dart';

/// Right pane: stage, priority, points, parent, assignee, dates, tags and the
/// save button.
mixin _TaskEditorDetailsPane on _TaskEditorStateBase, _TaskEditorActions {
  List<Widget> _buildDetailsPane(
    BuildContext context, {
    required List<String> statusOptions,
    required List<KanbanBoardMember> members,
    required List<KanbanTask> availableEpics,
    required List<KanbanTask> availableStories,
    required KanbanTask? task,
    required String? createdBy,
    required String? updatedBy,
  }) {
    return <Widget>[
      TaskEditorSection(
        title: 'Details',
        children: [
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: InputDecoration(
              labelText: 'Stage',
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
            items:
                statusOptions
                    .map(
                      (status) => DropdownMenuItem(
                        value: status,
                        child: Text(status, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
            onChanged:
                _canModify
                    ? (value) {
                      if (value == null) {
                        return;
                      }
                      setState(() => _status = value);
                    }
                    : null,
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _priority,
            decoration: InputDecoration(
              labelText: 'Priority',
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
            items:
                TaskPriority.values
                    .map(
                      (priority) => DropdownMenuItem(
                        value: priority,
                        child: Text(TaskPriority.label(priority)),
                      ),
                    )
                    .toList(),
            onChanged:
                _canModify
                    ? (value) {
                      if (value == null) {
                        return;
                      }
                      setState(() {
                        _priority = TaskPriority.normalize(value);
                      });
                    }
                    : null,
          ),
          if (_isStory) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  'Story Points',
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                if (_storyPoints != null)
                  TextButton.icon(
                    onPressed:
                        _canModify
                            ? () {
                              _storyPointsController.clear();
                              setState(() => _storyPoints = null);
                            }
                            : null,
                    icon: const Icon(Icons.clear_rounded, size: 16),
                    label: const Text('Clear (Blank)'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _storyPointsController,
              enabled: _canModify,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: 'Add points (blank = unestimated)',
                prefixIcon: const Icon(Icons.bolt_rounded),
                suffixText: _storyPoints != null ? 'pts' : null,
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (value) {
                final trimmed = value.trim();
                if (trimmed.isEmpty) {
                  setState(() => _storyPoints = null);
                } else {
                  final parsed = int.tryParse(trimmed);
                  setState(() => _storyPoints = parsed);
                }
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...[1, 2, 3, 5, 8, 13, 20].map((points) {
                  final selected = _storyPoints == points;
                  return ChoiceChip(
                    label: Text('$points pts'),
                    selected: selected,
                    onSelected:
                        _canModify
                            ? (isSelected) {
                              setState(() {
                                if (isSelected) {
                                  _storyPoints = points;
                                  _storyPointsController.text =
                                      points.toString();
                                } else {
                                  _storyPoints = null;
                                  _storyPointsController.clear();
                                }
                              });
                            }
                            : null,
                  );
                }),
              ],
            ),
          ],
          if (_isStory) ...[
            const SizedBox(height: 14),
            if (availableEpics.isEmpty)
              InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Parent Epic',
                  prefixIcon: const Icon(Icons.shield_outlined),
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
                child: Text(
                  'No Epics in this project yet',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              DropdownButtonFormField<String>(
                initialValue:
                    availableEpics.any((epic) => epic.id == _parentTaskId)
                        ? _parentTaskId
                        : '',
                decoration: InputDecoration(
                  labelText: 'Parent Epic',
                  prefixIcon: const Icon(Icons.shield_outlined),
                  helperText:
                      _parentTaskId == null || _parentTaskId!.isEmpty
                          ? 'Standalone story (not in any Epic)'
                          : 'Linked to Epic',
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('None (No Epic) - Standalone'),
                  ),
                  ...availableEpics.map(
                    (epic) => DropdownMenuItem(
                      value: epic.id,
                      child: Text(
                        epic.itemNumber != null
                            ? 'Epic #${epic.itemNumber} · ${epic.title}'
                            : epic.title,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged:
                    _canModify
                        ? (value) {
                          setState(() {
                            _parentTaskId =
                                value == null || value.isEmpty ? null : value;
                          });
                        }
                        : null,
              ),
          ],
          if ((_isTask || _isBug) && availableStories.isNotEmpty) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue:
                  availableStories.any((story) => story.id == _parentTaskId)
                      ? _parentTaskId
                      : '',
              decoration: InputDecoration(
                labelText: 'Parent Story',
                prefixIcon: const Icon(Icons.bookmark_outline_rounded),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
              items: [
                DropdownMenuItem(
                  value: '',
                  child: Text('None (Standalone ${_isBug ? "Bug" : "Task"})'),
                ),
                ...availableStories.map(
                  (story) => DropdownMenuItem(
                    value: story.id,
                    child: Text(
                      story.itemNumber != null
                          ? 'Story #${story.itemNumber} · ${story.title}'
                          : story.title,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged:
                  _canModify
                      ? (value) {
                        setState(() {
                          _parentTaskId =
                              value == null || value.isEmpty ? null : value;
                        });
                      }
                      : null,
            ),
          ],
          if (members.isNotEmpty) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue:
                  members.any((member) => member.userId == _assigneeId)
                      ? _assigneeId
                      : '',
              decoration: InputDecoration(
                labelText: 'Assignee',
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('Unassigned')),
                ...members.map(
                  (member) => DropdownMenuItem(
                    value: member.userId,
                    child: Text(
                      member.displayLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged:
                  _canModify
                      ? (value) {
                        setState(() {
                          _assigneeId =
                              value == null || value.isEmpty ? null : value;
                        });
                      }
                      : null,
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _canModify ? _pickDueDate : null,
                  icon: const Icon(Icons.event_rounded),
                  label: Text(
                    _dueAt == null
                        ? 'Set due date'
                        : 'Due ${_formatDate(_dueAt!)}',
                  ),
                ),
              ),
              if (_dueAt != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Clear due date',
                  onPressed:
                      _canModify ? () => setState(() => _dueAt = null) : null,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _tagsController,
            readOnly: !_canModify,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Tags',
              hintText:
                  _isEpic || _isStory
                      ? 'Comma-separated tags'
                      : 'bug, frontend, blocked',
              prefixIcon: const Icon(Icons.sell_outlined),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          if (_isTask) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  ['bug', 'feature', 'blocked', 'docs'].map((tag) {
                    final selected = TaskTags.parse(
                      _tagsController.text,
                    ).contains(tag);
                    return FilterChip(
                      label: Text(tag),
                      avatar: const Icon(Icons.sell_outlined, size: 16),
                      selected: selected,
                      onSelected:
                          _canModify
                              ? (value) => _setTagEnabled(tag, value)
                              : null,
                    );
                  }).toList(),
            ),
          ],
          if (_isEditing) ...[
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TaskInfoChip(
                  icon: Icons.calendar_today_rounded,
                  label: 'Created ${_formatDateTime(widget.task!.createdAt)}',
                ),
                TaskInfoChip(
                  icon: Icons.update_rounded,
                  label: 'Updated ${_formatDateTime(widget.task!.updatedAt)}',
                ),
                if (createdBy != null)
                  TaskInfoChip(
                    icon: Icons.person_add_alt_1_rounded,
                    label: 'Created by $createdBy',
                  ),
                if (updatedBy != null)
                  TaskInfoChip(
                    icon: Icons.manage_accounts_rounded,
                    label: 'Last updated by $updatedBy',
                  ),
              ],
            ),
          ],
        ],
      ),
      if (_canModify) ...[
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            onPressed: _saving || _deleting ? null : _save,
            icon:
                _saving
                    ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : Icon(_isEditing ? Icons.save_rounded : Icons.add_rounded),
            label: Text(_isEditing ? 'Save $_itemLabel' : 'Add $_itemLabel'),
          ),
        ),
      ],
    ];
  }
}
