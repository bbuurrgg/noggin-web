import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/debug_rebuild_counter.dart';
import '../../../core/utils/friendly_error_message.dart';
import '../data/kanban_providers.dart';
import '../domain/kanban_task.dart';
import 'board/add_stage_button.dart';
import 'board/all_tasks_by_board.dart';
import 'board/board_toolbar.dart';
import 'board/kanban_column.dart';
import 'board/stage_scroll_lock.dart';
import 'task_editor_sheet.dart';

export 'board/board_task_filters.dart'
    show matchesEpicFilter, matchesKanbanTaskSearch, noEpicFilter;
export 'task_details/task_details_sheet.dart' show TaskDetailsSheet;

bool isTextEditingFocused() {
  final focus = FocusManager.instance.primaryFocus;
  if (focus == null) return false;
  final context = focus.context;
  if (context == null) return false;
  if (context.widget is EditableText ||
      context.findAncestorWidgetOfExactType<EditableText>() != null) {
    return true;
  }
  bool hasEditable = false;
  void visitor(Element element) {
    if (element.widget is EditableText) {
      hasEditable = true;
      return;
    }
    if (!hasEditable) {
      element.visitChildren(visitor);
    }
  }

  if (context is Element) {
    context.visitChildren(visitor);
  }
  return hasEditable;
}

class KanbanBoardView extends ConsumerStatefulWidget {
  const KanbanBoardView({
    required this.boardId,
    required this.canEdit,
    this.viewSwitcher,
    super.key,
  });

  final String boardId;
  final bool canEdit;
  final Widget? viewSwitcher;

  @override
  ConsumerState<KanbanBoardView> createState() => _KanbanBoardViewState();
}

class _KanbanBoardViewState extends ConsumerState<KanbanBoardView> {
  List<KanbanStage>? _optimisticStages;
  String? _assigneeFilter;
  String? _epicFilter;
  final _stageScrollController = ScrollController();
  final _searchFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleBoardKeyEvent);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleBoardKeyEvent);
    _stageScrollController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _handleBoardKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!mounted) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;

    // Esc: unfocus search field if focused
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_searchFocusNode.hasFocus) {
        _searchFocusNode.unfocus();
        return true;
      }
    }

    // Do not trigger board shortcuts when typing in a text field
    if (isTextEditingFocused()) return false;

    final hasModifier =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed;
    if (hasModifier) return false;

    // 'c': Create new card
    final isKeyC =
        event.logicalKey == LogicalKeyboardKey.keyC ||
        event.character == 'c' ||
        event.character == 'C';
    if (isKeyC && widget.canEdit) {
      final stages =
          ref.read(stagesProvider(widget.boardId)).valueOrNull ?? const [];
      final displayedStages = _optimisticStages ?? stages;
      final initialStage = displayedStages.firstOrNull?.name ?? 'Todo';
      showTaskModalSheet<void>(
        context: context,
        builder:
            (_) => TaskEditorSheet(
              boardId: widget.boardId,
              initialStatus: initialStage,
              canEdit: widget.canEdit,
            ),
      );
      return true;
    }

    // '/': Focus search input
    final isSlash =
        event.logicalKey == LogicalKeyboardKey.slash ||
        event.logicalKey == LogicalKeyboardKey.numpadDivide ||
        event.character == '/';
    if (isSlash) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _searchFocusNode.requestFocus();
      });
      return true;
    }

    return false;
  }

  @override
  void didUpdateWidget(covariant KanbanBoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.boardId != widget.boardId) {
      _optimisticStages = null;
      _assigneeFilter = null;
      _epicFilter = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    DebugRebuildCounter.mark('KanbanBoardView:${widget.boardId}');

    if (widget.boardId == demoBoardId) {
      return const AllTasksByBoard();
    }

    final stagesValue = ref.watch(stagesProvider(widget.boardId));
    final members = ref.watch(boardMembersProvider(widget.boardId)).valueOrNull;
    final allBoardTasks =
        ref.watch(boardTasksProvider(widget.boardId)).value ?? const [];
    final epics = allBoardTasks.where((t) => t.isEpic).toList();

    return stagesValue.when(
      data: (stages) {
        final displayedStages = _optimisticStages ?? stages;
        final isMobile =
            MediaQuery.sizeOf(context).width < 900 ||
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS;

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyC): () {
              if (!isTextEditingFocused() && widget.canEdit) {
                final initialStage =
                    displayedStages.firstOrNull?.name ?? 'Todo';
                showTaskModalSheet<void>(
                  context: context,
                  builder:
                      (_) => TaskEditorSheet(
                        boardId: widget.boardId,
                        initialStatus: initialStage,
                        canEdit: widget.canEdit,
                      ),
                );
              }
            },
            const SingleActivator(LogicalKeyboardKey.slash): () {
              if (!isTextEditingFocused()) {
                _searchFocusNode.requestFocus();
              }
            },
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (_searchFocusNode.hasFocus) {
                _searchFocusNode.unfocus();
              }
            },
          },
          child: Focus(
            autofocus: true,
            child: Column(
              children: [
                BoardToolbar(
                  boardId: widget.boardId,
                  searchFocusNode: _searchFocusNode,
                  members: members ?? const [],
                  selectedAssignee: _assigneeFilter,
                  onAssigneeChanged:
                      (value) => setState(() => _assigneeFilter = value),
                  selectedEpic: _epicFilter,
                  onEpicChanged: (value) => setState(() => _epicFilter = value),
                  epics: epics,
                  viewSwitcher: widget.viewSwitcher,
                ),
                Expanded(
                  child: Listener(
                    onPointerSignal:
                        (event) => handleHorizontalStagePointerSignal(
                          event,
                          _stageScrollController,
                        ),
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        dragDevices: {
                          PointerDeviceKind.touch,
                          PointerDeviceKind.mouse,
                          PointerDeviceKind.trackpad,
                        },
                      ),
                      child: Scrollbar(
                        controller: _stageScrollController,
                        thumbVisibility: true,
                        child: ReorderableListView.builder(
                          scrollController: _stageScrollController,
                          scrollDirection: Axis.horizontal,
                          buildDefaultDragHandles: false,
                          padding: EdgeInsets.fromLTRB(
                            18,
                            0,
                            18,
                            isMobile ? 10 : 80,
                          ),
                          itemCount: displayedStages.length,
                          proxyDecorator: (child, index, animation) => child,
                          onReorderItem: (oldIndex, newIndex) async {
                            if (!widget.canEdit) {
                              return;
                            }
                            if (oldIndex < 0 ||
                                oldIndex >= displayedStages.length ||
                                newIndex < 0 ||
                                newIndex > displayedStages.length) {
                              return;
                            }
                            final items = List<KanbanStage>.from(
                              displayedStages,
                            );
                            final item = items.removeAt(oldIndex);
                            items.insert(newIndex, item);
                            setState(() => _optimisticStages = items);
                            try {
                              await ref
                                  .read(stageRepositoryProvider)
                                  .reorderStages(
                                    boardId: widget.boardId,
                                    stageIds: items.map((s) => s.id).toList(),
                                  );
                              await Future<void>.delayed(
                                const Duration(milliseconds: 250),
                              );
                              if (!mounted) {
                                return;
                              }
                              setState(() => _optimisticStages = null);
                              invalidateBoard(ref, widget.boardId);
                            } catch (error) {
                              if (!context.mounted) {
                                return;
                              }
                              setState(() => _optimisticStages = null);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    friendlyErrorMessage(
                                      error,
                                      fallback: 'Could not move that stage.',
                                    ),
                                  ),
                                ),
                              );
                            }
                          },
                          itemBuilder: (context, index) {
                            final stage = displayedStages[index];
                            return Padding(
                              key: ValueKey(stage.id),
                              padding: const EdgeInsets.only(right: 14),
                              child: SizedBox(
                                width: 312,
                                child: KanbanColumn(
                                  boardId: widget.boardId,
                                  canEdit: widget.canEdit,
                                  reorderIndex: index,
                                  stage: stage,
                                  stageScrollController: _stageScrollController,
                                  assigneeFilter: _assigneeFilter,
                                  epicFilter: _epicFilter,
                                ),
                              ),
                            );
                          },
                          footer:
                              widget.boardId == demoBoardId || !widget.canEdit
                                  ? null
                                  : AddStageButton(
                                    key: ValueKey(
                                      'add-stage-${widget.boardId}',
                                    ),
                                    boardId: widget.boardId,
                                  ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error:
          (error, _) => Center(
            child: Text(
              friendlyErrorMessage(error, fallback: 'Could not load stages.'),
            ),
          ),
    );
  }
}
