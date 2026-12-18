part of 'task_details_sheet.dart';

/// Details sidebar: stage, assignee, dates, hierarchy and actions.
mixin _TaskDetailsSidebar
    on
        _TaskDetailsStateBase,
        _TaskDetailsActions,
        _TaskDetailsHierarchyActions {
  Widget _buildDetailsSidebar(
    BuildContext context, {
    required bool collapsible,
    required List<KanbanTask> boardTasks,
    required KanbanTask task,
    required KanbanTask? parentItem,
    required String itemLabel,
    required bool canEdit,
    required String boardName,
    required String assignee,
    required String? createdBy,
    required String? updatedBy,
    required DateTime? dueAt,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TaskDetailsSection(
          title: 'Details',
          expanded: collapsible ? _overviewExpanded : null,
          onExpansionChanged:
              collapsible
                  ? (expanded) => setState(() => _overviewExpanded = expanded)
                  : null,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TaskDetailChip(
                        icon: Icons.flag_rounded,
                        label: task.status,
                        color: fallbackStatusColor(task.status),
                      ),
                      TaskDetailChip(
                        icon: Icons.priority_high_rounded,
                        label: TaskPriority.label(task.priority),
                        color: priorityColor(task.priority),
                      ),
                      if (task.isStory)
                        TaskDetailChip(
                          icon: Icons.bolt_rounded,
                          label:
                              task.storyPoints != null
                                  ? '${task.storyPoints} pts'
                                  : 'Unestimated',
                          color: storyAccentColor,
                          onTap:
                              canEdit
                                  ? () => _promptChangeStoryPoints(task)
                                  : null,
                          tooltip:
                              canEdit ? 'Click to change story points' : null,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 12,
                    runSpacing: 14,
                    children: [
                      TaskMetaTile(
                        width: itemWidth,
                        icon: Icons.person_outline_rounded,
                        label: 'Assignee',
                        value: assignee,
                      ),
                      if (task.isStory)
                        TaskMetaTile(
                          width: itemWidth,
                          icon: Icons.shield_outlined,
                          label: 'Parent Epic',
                          value:
                              parentItem != null
                                  ? (parentItem.itemNumber != null
                                      ? 'Epic #${parentItem.itemNumber} · ${parentItem.title}'
                                      : parentItem.title)
                                  : 'None (No Epic)',
                          onTap:
                              parentItem != null
                                  ? () => _openTaskDetails(parentItem)
                                  : (canEdit
                                      ? () => _promptSelectParentEpic(
                                        task,
                                        boardTasks,
                                      )
                                      : null),
                          trailing:
                              canEdit
                                  ? (parentItem != null
                                      ? PopupMenuButton<String>(
                                        icon: const Icon(
                                          Icons.more_vert_rounded,
                                          size: 18,
                                        ),
                                        tooltip: 'Parent Epic Actions',
                                        onSelected: (choice) async {
                                          if (choice == 'view') {
                                            _openTaskDetails(parentItem);
                                          } else if (choice == 'change') {
                                            await _promptSelectParentEpic(
                                              task,
                                              boardTasks,
                                            );
                                          } else if (choice == 'detach') {
                                            final messenger =
                                                ScaffoldMessenger.of(context);
                                            await ref
                                                .read(kanbanRepositoryProvider)
                                                .updateTask(
                                                  taskId: task.id,
                                                  clearParentTaskId: true,
                                                );
                                            invalidateBoardTaskSideEffects(
                                              ref,
                                              task.boardId,
                                            );
                                            if (mounted) {
                                              messenger.showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Story detached from Epic.',
                                                  ),
                                                  behavior:
                                                      SnackBarBehavior.floating,
                                                ),
                                              );
                                            }
                                          }
                                        },
                                        itemBuilder:
                                            (ctx) => const [
                                              PopupMenuItem(
                                                value: 'change',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.swap_horiz_rounded,
                                                      size: 18,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Text('Change Epic'),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuItem(
                                                value: 'detach',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.link_off_rounded,
                                                      size: 18,
                                                      color: Colors.orange,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Text(
                                                      'Detach (Remove from Epic)',
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuItem(
                                                value: 'view',
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons.open_in_new_rounded,
                                                      size: 18,
                                                    ),
                                                    SizedBox(width: 8),
                                                    Text('View Epic Details'),
                                                  ],
                                                ),
                                              ),
                                            ],
                                      )
                                      : IconButton(
                                        icon: const Icon(
                                          Icons.add_link_rounded,
                                          size: 18,
                                        ),
                                        tooltip: 'Assign to Epic',
                                        visualDensity: VisualDensity.compact,
                                        onPressed:
                                            () => _promptSelectParentEpic(
                                              task,
                                              boardTasks,
                                            ),
                                      ))
                                  : null,
                        )
                      else if (parentItem != null)
                        TaskMetaTile(
                          width: itemWidth,
                          icon: Icons.bookmark_outline_rounded,
                          label: 'Parent Story',
                          value:
                              parentItem.itemNumber != null
                                  ? 'Story #${parentItem.itemNumber} · ${parentItem.title}'
                                  : parentItem.title,
                          onTap: () => _openTaskDetails(parentItem),
                        ),
                      TaskMetaTile(
                        width: itemWidth,
                        icon: Icons.event_rounded,
                        label: 'Due Date',
                        value:
                            dueAt == null
                                ? 'No due date'
                                : formatTaskDate(dueAt),
                      ),
                      TaskMetaTile(
                        width: itemWidth,
                        icon: Icons.sell_outlined,
                        label: 'Tags',
                        value:
                            task.tags.isEmpty ? 'None' : task.tags.join(', '),
                      ),
                      TaskMetaTile(
                        width: itemWidth,
                        icon: Icons.folder_open_rounded,
                        label: 'Board',
                        value: boardName,
                      ),
                      TaskMetaTile(
                        width: itemWidth,
                        icon: Icons.calendar_today_rounded,
                        label: 'Created',
                        value: formatTaskDateTime(task.createdAt),
                      ),
                      TaskMetaTile(
                        width: itemWidth,
                        icon: Icons.update_rounded,
                        label: 'Updated',
                        value: formatTaskDateTime(task.updatedAt),
                      ),
                      if (createdBy != null)
                        TaskMetaTile(
                          width: itemWidth,
                          icon: Icons.person_add_alt_1_rounded,
                          label: 'Created by',
                          value: createdBy,
                        ),
                      if (updatedBy != null)
                        TaskMetaTile(
                          width: itemWidth,
                          icon: Icons.manage_accounts_rounded,
                          label: 'Updated by',
                          value: updatedBy,
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        if (canEdit) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: widget.onEdit,
              icon: const Icon(Icons.edit_rounded),
              label: Text('Edit $itemLabel (e)'),
            ),
          ),
        ],
      ],
    );
  }
}
