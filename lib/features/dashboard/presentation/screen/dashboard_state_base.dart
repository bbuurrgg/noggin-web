part of '../dashboard_screen.dart';

/// Fields, lifecycle, deep links and resume handling of the dashboard.
abstract class _DashboardStateBase extends ConsumerState<DashboardScreen>
    with WidgetsBindingObserver {
  bool _chatPanelOpen = false;
  bool _workspaceDrawerOpen = false;
  bool _workspaceDrawerExpandedContent = false;
  bool _resumeRefreshInFlight = false;
  DateTime? _lastResumeRefreshAt;
  DashboardView _view = DashboardView.home;
  ProjectWorkspaceView _projectView = ProjectWorkspaceView.tasks;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _handleInitialDeepLink(),
    );
  }

  void _handleInitialDeepLink() {
    final uri = Uri.base;
    final boardIdParam = uri.queryParameters['boardId'];
    final taskIdParam = uri.queryParameters['taskId'];

    if (boardIdParam != null && boardIdParam.isNotEmpty) {
      ref.read(selectedBoardIdProvider.notifier).state = boardIdParam;
      setState(() => _view = DashboardView.board);
    }

    if (taskIdParam != null && taskIdParam.isNotEmpty) {
      final boardId = boardIdParam ?? ref.read(selectedBoardIdProvider);
      if (boardId != null && boardId.isNotEmpty) {
        _openDeepLinkedTask(boardId, taskIdParam);
      }
    }
  }

  Future<void> _openDeepLinkedTask(String boardId, String taskId) async {
    try {
      final tasks = await ref.read(kanbanRepositoryProvider).listTasks(boardId);
      final task = tasks.where((t) => t.id == taskId).firstOrNull;
      if (!mounted || task == null) return;
      final canEdit = ref.read(canEditBoardProvider(boardId)).value ?? false;
      unawaited(
        showTaskModalSheet<void>(
          context: context,
          builder:
              (sheetContext) => TaskDetailsSheet(
                task: task,
                canEdit: canEdit,
                onEdit: () {
                  Navigator.of(sheetContext).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    showTaskModalSheet<void>(
                      context: context,
                      builder:
                          (_) => TaskEditorSheet(
                            boardId: boardId,
                            initialStatus: task.status,
                            task: task,
                            canEdit: canEdit,
                          ),
                    );
                  });
                },
              ),
        ),
      );
    } catch (_) {
      // Ignore if task cannot be fetched or was deleted
    }
  }

  void _selectBoard(String boardId) {
    ref.read(selectedBoardIdProvider.notifier).state = boardId;
    setState(() {
      _view = boardId == demoBoardId ? DashboardView.home : DashboardView.board;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshWorkspaceAfterResume();
    }
  }

  Future<void> _refreshWorkspaceAfterResume() async {
    final now = DateTime.now();
    final lastRefreshAt = _lastResumeRefreshAt;
    if (_resumeRefreshInFlight ||
        (lastRefreshAt != null &&
            now.difference(lastRefreshAt) < const Duration(seconds: 12))) {
      return;
    }

    _resumeRefreshInFlight = true;
    _lastResumeRefreshAt = now;
    try {
      await ref.read(authSessionRepositoryProvider).refreshSession();

      if (!mounted) {
        return;
      }

      final selectedBoardId = ref.read(selectedBoardIdProvider);
      invalidateKanban(ref, boardId: selectedBoardId);
    } catch (error, stackTrace) {
      reportError(error, stackTrace, 'resume refresh');
      // Provider invalidation below lets visible panels retry and surface errors.
      if (!mounted) {
        return;
      }

      final selectedBoardId = ref.read(selectedBoardIdProvider);
      invalidateKanban(ref, boardId: selectedBoardId);
    } finally {
      _resumeRefreshInFlight = false;
    }
  }
}
