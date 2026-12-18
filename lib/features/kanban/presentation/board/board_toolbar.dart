import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/avatar_image_cache.dart';
import '../../../../core/utils/debug_rebuild_counter.dart';
import '../../data/kanban_providers.dart';
import '../../domain/kanban_task.dart';
import '../task_card/task_visuals.dart';
import 'board_task_filters.dart';

class BoardToolbar extends StatelessWidget {
  const BoardToolbar({
    super.key,
    required this.boardId,
    required this.members,
    required this.selectedAssignee,
    required this.onAssigneeChanged,
    required this.selectedEpic,
    required this.onEpicChanged,
    required this.epics,
    this.searchFocusNode,
    this.viewSwitcher,
  });

  final String boardId;
  final List<KanbanBoardMember> members;
  final String? selectedAssignee;
  final ValueChanged<String?> onAssigneeChanged;
  final String? selectedEpic;
  final ValueChanged<String?> onEpicChanged;
  final List<KanbanTask> epics;
  final FocusNode? searchFocusNode;
  final Widget? viewSwitcher;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 640;

        if (isMobile) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: ProjectSearchBar(
                        boardId: boardId,
                        focusNode: searchFocusNode,
                      ),
                    ),
                    if (viewSwitcher != null) ...[
                      const SizedBox(width: 8),
                      viewSwitcher!,
                    ],
                  ],
                ),
              ),
              _AssigneeFilterBar(
                members: members,
                selectedValue: selectedAssignee,
                onChanged: onAssigneeChanged,
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 4),
              ),
              if (epics.isNotEmpty)
                _EpicFilterBar(
                  epics: epics,
                  selectedValue: selectedEpic,
                  onChanged: onEpicChanged,
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 4),
                ),
            ],
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 250,
                    child: ProjectSearchBar(
                      boardId: boardId,
                      focusNode: searchFocusNode,
                    ),
                  ),
                  if (viewSwitcher != null) ...[
                    const SizedBox(width: 8),
                    viewSwitcher!,
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: _AssigneeFilterBar(
                      members: members,
                      selectedValue: selectedAssignee,
                      onChanged: onAssigneeChanged,
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
              if (epics.isNotEmpty) ...[
                const SizedBox(height: 6),
                _EpicFilterBar(
                  epics: epics,
                  selectedValue: selectedEpic,
                  onChanged: onEpicChanged,
                  padding: EdgeInsets.zero,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class ProjectSearchBar extends ConsumerStatefulWidget {
  const ProjectSearchBar({super.key, required this.boardId, this.focusNode});

  final String boardId;
  final FocusNode? focusNode;

  @override
  ConsumerState<ProjectSearchBar> createState() => _ProjectSearchBarState();
}

class _ProjectSearchBarState extends ConsumerState<ProjectSearchBar> {
  late final TextEditingController _controller;
  FocusNode? _internalFocusNode;

  FocusNode get _effectiveFocusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    final initial = ref.read(boardSearchQueryProvider(widget.boardId));
    _controller = TextEditingController(text: initial);
  }

  @override
  void didUpdateWidget(covariant ProjectSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.boardId != widget.boardId) {
      final current = ref.read(boardSearchQueryProvider(widget.boardId));
      if (_controller.text != current) {
        _controller.text = current;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(boardSearchQueryProvider(widget.boardId));
    final colorScheme = Theme.of(context).colorScheme;

    if (_controller.text != query) {
      _controller.value = _controller.value.copyWith(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }

    final allTasks = ref.watch(boardTasksProvider(widget.boardId)).valueOrNull;
    final matchCount =
        query.trim().isEmpty || allTasks == null
            ? null
            : allTasks.where((t) => matchesKanbanTaskSearch(t, query)).length;

    final isMobile = MediaQuery.sizeOf(context).width < 640;

    return SizedBox(
      height: 36,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            _effectiveFocusNode.unfocus();
          },
        },
        child: TextField(
          controller: _controller,
          focusNode: _effectiveFocusNode,
          textInputAction: TextInputAction.search,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 13),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.45,
            ),
            hintText:
                isMobile ? 'Search cards...' : 'Search cards... (/ to focus)',
            hintStyle: TextStyle(
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
              fontSize: 13,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 18,
              color:
                  query.isNotEmpty
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 34,
              minHeight: 34,
            ),
            suffixIcon:
                query.isNotEmpty
                    ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (matchCount != null)
                          Container(
                            margin: const EdgeInsets.only(right: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer.withValues(
                                alpha: 0.7,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$matchCount',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          tooltip: 'Clear search (Esc)',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          splashRadius: 16,
                          onPressed: () {
                            _controller.clear();
                            ref
                                .read(
                                  boardSearchQueryProvider(
                                    widget.boardId,
                                  ).notifier,
                                )
                                .state = '';
                          },
                        ),
                      ],
                    )
                    : (isMobile
                        ? null
                        : Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ),
                              child: Text(
                                '/',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        )),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colorScheme.outlineVariant),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color:
                    query.isNotEmpty
                        ? colorScheme.primary.withValues(alpha: 0.5)
                        : colorScheme.outlineVariant,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
            ),
          ),
          onChanged: (val) {
            ref.read(boardSearchQueryProvider(widget.boardId).notifier).state =
                val;
          },
        ),
      ),
    );
  }
}

class _AssigneeFilterBar extends StatelessWidget {
  const _AssigneeFilterBar({
    required this.members,
    required this.selectedValue,
    required this.onChanged,
    this.padding,
  });

  final List<KanbanBoardMember> members;
  final String? selectedValue;
  final ValueChanged<String?> onChanged;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    DebugRebuildCounter.mark('AssigneeFilterBar');

    final colorScheme = Theme.of(context).colorScheme;
    final sortedMembers = [...members]
      ..sort((a, b) => a.displayLabel.compareTo(b.displayLabel));

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        return SizedBox(
          height: compact ? 36 : 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: padding ?? const EdgeInsets.fromLTRB(18, 2, 18, 2),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: Icon(
                    Icons.filter_list_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: const Text('All'),
                  selected: selectedValue == null,
                  onSelected: (_) => onChanged(null),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: 'Unassigned',
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: const Icon(Icons.person_off_rounded, size: 16),
                    label:
                        compact
                            ? const SizedBox.shrink()
                            : const Text('Unassigned'),
                    selected: selectedValue == unassignedAssigneeFilter,
                    onSelected: (_) => onChanged(unassignedAssigneeFilter),
                  ),
                ),
              ),
              ...sortedMembers.map(
                (member) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Tooltip(
                    message: member.displayLabel,
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: CircleAvatar(
                        radius: 9,
                        backgroundImage: AvatarImageCache.provider(
                          member.avatarUrl,
                        ),
                        child:
                            member.avatarUrl == null ||
                                    member.avatarUrl!.isEmpty
                                ? Text(
                                  _initial(member.displayLabel),
                                  style: const TextStyle(fontSize: 10),
                                )
                                : null,
                      ),
                      label:
                          compact
                              ? const SizedBox.shrink()
                              : Text(member.displayLabel),
                      selected: selectedValue == member.userId,
                      onSelected: (_) => onChanged(member.userId),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _initial(String label) {
    final trimmed = label.trim();
    return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
  }
}

class _EpicFilterBar extends StatelessWidget {
  const _EpicFilterBar({
    required this.epics,
    required this.selectedValue,
    required this.onChanged,
    this.padding,
  });

  final List<KanbanTask> epics;
  final String? selectedValue;
  final ValueChanged<String?> onChanged;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    if (epics.isEmpty) {
      return const SizedBox.shrink();
    }
    final colorScheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        return SizedBox(
          height: compact ? 36 : 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: padding ?? const EdgeInsets.fromLTRB(18, 2, 18, 2),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.shield_rounded,
                        size: 16,
                        color: epicAccentColor,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Epic:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: const Text('All Epics'),
                  selected: selectedValue == null,
                  onSelected: (_) => onChanged(null),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: 'Tasks and stories not under any Epic',
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: const Text('No Epic'),
                    selected: selectedValue == noEpicFilter,
                    onSelected: (_) => onChanged(noEpicFilter),
                  ),
                ),
              ),
              ...epics.map((epic) {
                final label =
                    epic.itemNumber != null
                        ? 'Epic #${epic.itemNumber} · ${epic.title}'
                        : epic.title;
                final isSelected = selectedValue == epic.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Tooltip(
                    message: label,
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: Icon(
                        Icons.shield_rounded,
                        size: 14,
                        color: isSelected ? Colors.white : epicAccentColor,
                      ),
                      label: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: isSelected,
                      selectedColor: epicAccentColor,
                      labelStyle:
                          isSelected
                              ? const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              )
                              : null,
                      onSelected: (_) => onChanged(epic.id),
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
