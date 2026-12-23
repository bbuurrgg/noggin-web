import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/feature_flags.dart';
import '../../../core/utils/error_reporter.dart';
import '../../../core/utils/friendly_error_message.dart';
import '../../ai_control/presentation/ai_command_sheet.dart';
import '../../auth/data/auth_providers.dart';
import '../../auth/data/auth_repository.dart';
import '../../canvas/presentation/project_canvas_view.dart';
import '../../kanban/data/kanban_providers.dart';
import '../../kanban/domain/kanban_task.dart';
import '../../kanban/presentation/kanban_board.dart';
import '../../kanban/presentation/task_editor_sheet.dart';
import '../../profile/data/profile_repository.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../user_management/data/user_management_providers.dart';
import '../../user_management/presentation/super_admin_workspaces_screen.dart';
import '../../user_management/presentation/user_management_screen.dart';
import 'chat/board_chat_sheet.dart';
import 'collaboration/activity_dialog.dart';
import 'collaboration/collaborators_dialog.dart';
import 'collaboration/pending_invites_dialog.dart';
import 'collaboration/presence.dart';
import 'dialogs/new_board_dialog.dart';
import 'home/dashboard_cards.dart';
import 'home/dashboard_metrics.dart';
import 'home/dashboard_states.dart';
import 'home/dashboard_switchers.dart';
import 'home/focused_dashboard_home.dart';
import 'notifications/notifications_sheet.dart';
import 'screen/dashboard_view.dart';
import 'workspace/workspace_drawer.dart';
import 'workspace/workspace_top_bar.dart';

part 'screen/dashboard_board_actions.dart';
part 'screen/dashboard_state_base.dart';
part 'screen/dashboard_top_bar.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends _DashboardStateBase
    with _DashboardBoardActions, _DashboardTopBar {
  @override
  Widget build(BuildContext context) {
    final selectedBoardId = ref.watch(selectedBoardIdProvider);
    final boardsValue = ref.watch(allBoardsProvider);
    final pendingInvites = ref.watch(pendingBoardInvitesProvider).value ?? [];
    final canEditSelectedBoard =
        ref.watch(canEditBoardProvider(selectedBoardId)).value ?? false;
    final isWideLayout = MediaQuery.sizeOf(context).width >= 900;
    final isMobile =
        !isWideLayout ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final showSideChat =
        isWideLayout && _chatPanelOpen && selectedBoardId != demoBoardId;
    final sideChatWidth =
        isWideLayout && MediaQuery.sizeOf(context).width >= 1200
            ? 420.0
            : 360.0;
    final isDashboardBoard = selectedBoardId == demoBoardId;
    final canAddTask = selectedBoardId != demoBoardId && canEditSelectedBoard;
    const canUseAi = FeatureFlags.offlineAiEnabled;

    final currentBoard = boardsValue.maybeWhen(
      data: (boards) {
        if (boards.isEmpty) return null;
        return boards.firstWhere(
          (p) => p.id == selectedBoardId,
          orElse:
              () => boards.firstWhere(
                (p) => p.id == demoBoardId,
                orElse: () => boards.first,
              ),
        );
      },
      orElse: () => null,
    );
    final isSuperAdmin = ref.watch(isSuperAdminProvider);
    final workspaceTitle =
        _view == DashboardView.workspaces
            ? 'All Projects & Lists'
            : _view == DashboardView.users
            ? 'User Management'
            : isDashboardBoard
            ? 'Dashboard'
            : currentBoard?.name ?? 'Board';
    final topBar = _buildTopBar(
      context,
      selectedBoardId: selectedBoardId,
      canEditSelectedBoard: canEditSelectedBoard,
      isWideLayout: isWideLayout,
      showSideChat: showSideChat,
      isDashboardBoard: isDashboardBoard,
      isSuperAdmin: isSuperAdmin,
      workspaceTitle: workspaceTitle,
    );

    return Scaffold(
      extendBody: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer:
          isWideLayout
              ? null
              : Drawer(
                child: Consumer(
                  builder: (context, ref, _) {
                    final user = ref.watch(currentUserProvider);
                    final profile =
                        ref.watch(currentUserProfileProvider).valueOrNull;
                    return WorkspaceDrawerContent(
                      boardsValue: boardsValue,
                      pendingInvites: pendingInvites,
                      selectedBoardId: selectedBoardId,
                      profile: profile,
                      userEmail: user?.email,
                      onWorkspaces: () {
                        Navigator.pop(context);
                        setState(() => _view = DashboardView.workspaces);
                      },
                      isWorkspacesSelected: _view == DashboardView.workspaces,
                      onUserManagement: () {
                        Navigator.pop(context);
                        setState(() => _view = DashboardView.users);
                      },
                      isUserManagementSelected: _view == DashboardView.users,
                      onSelectBoard: (boardId) {
                        _selectBoard(boardId);
                        Navigator.pop(context);
                      },
                      onRenameBoard:
                          (board) => _showRenameBoard(context, ref, board),
                      onCollaborators:
                          (board) => _showCollaborators(context, board),
                      onLeaveBoard:
                          (board) => _showLeaveBoard(context, ref, board),
                      onDeleteBoard:
                          (board) => _showDeleteBoard(context, ref, board),
                      onAddBoard: () => _showAddBoard(context, ref),
                      onAddTask: () {
                        Navigator.pop(context);
                        _showAddTask(context, selectedBoardId);
                      },
                      onPendingInvites: () {
                        Navigator.pop(context);
                        _showPendingInvites(context);
                      },
                      onSettings: () {
                        Navigator.pop(context);
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
                      },
                      onSignOut: () async {
                        Navigator.pop(context);
                        await ref.read(authRepositoryProvider).signOut();
                      },
                      canEditSelectedBoard: canEditSelectedBoard,
                    );
                  },
                ),
              ),
      body: boardsValue.when(
        loading: () => const DashboardLoading(),
        error:
            (error, _) => DashboardError(
              message: friendlyErrorMessage(
                error,
                fallback: 'Could not load your workspace.',
              ),
            ),
        data: (boards) {
          if (boards.length == 1 && boards.first.id == demoBoardId) {
            return EmptyBoardState(
              onCreateBoard: () => _showAddBoard(context, ref),
            );
          }

          final isProjectBoard =
              !isDashboardBoard && (currentBoard?.isProject ?? true);
          final viewSwitcher =
              isProjectBoard
                  ? ProjectViewSwitcher(
                    view: _projectView,
                    onChanged: (view) => setState(() => _projectView = view),
                  )
                  : null;
          final board =
              isProjectBoard && _projectView == ProjectWorkspaceView.canvas
                  ? ProjectCanvasView(
                    boardId: selectedBoardId,
                    canEdit: canEditSelectedBoard,
                    viewSwitcher: viewSwitcher,
                  )
                  : KanbanBoardView(
                    boardId: selectedBoardId,
                    canEdit: canEditSelectedBoard,
                    viewSwitcher: viewSwitcher,
                  );
          final effectiveView = isDashboardBoard ? _view : DashboardView.board;
          final Widget content;
          if (_view == DashboardView.workspaces) {
            content = SuperAdminWorkspacesScreen(
              onClose: () => setState(() => _view = DashboardView.home),
              onSelectBoard: (boardId) => _selectBoard(boardId),
            );
          } else if (_view == DashboardView.users) {
            content = UserManagementScreen(
              onClose: () => setState(() => _view = DashboardView.home),
              onOpenWorkspaces:
                  () => setState(() => _view = DashboardView.workspaces),
            );
          } else if (effectiveView == DashboardView.home) {
            final tasksValue = ref.watch(boardTasksProvider(selectedBoardId));
            final stages =
                ref.watch(stagesProvider(selectedBoardId)).valueOrNull ??
                const <KanbanStage>[];
            final user = ref.watch(currentUserProvider);
            final profile = ref.watch(currentUserProfileProvider).valueOrNull;
            final home = tasksValue.when(
              loading: () => const DashboardLoading(),
              error:
                  (error, _) => DashboardError(
                    message: friendlyErrorMessage(
                      error,
                      fallback: 'Could not load your dashboard.',
                    ),
                  ),
              data:
                  (tasks) => FocusedDashboardHome(
                    boards: boards,
                    selectedBoard: currentBoard,
                    selectedBoardId: selectedBoardId,
                    tasks: tasks,
                    stages: stages,
                    currentUserId: user?.id,
                    displayName:
                        profile?.displayName.isNotEmpty == true
                            ? profile!.displayName
                            : user?.email?.split('@').first,
                    canEditBoard: canEditSelectedBoard,
                    view: _view,
                    onViewChanged: (view) => setState(() => _view = view),
                    onAddTask: () => _showAddTask(context, selectedBoardId),
                    onOpenTask:
                        (task) => _showTask(context, task.boardId, task),
                    onOpenChat:
                        selectedBoardId == demoBoardId
                            ? null
                            : () => _showChat(context, selectedBoardId),
                    onOpenActivity:
                        selectedBoardId == demoBoardId
                            ? null
                            : () => _showActivity(context, selectedBoardId),
                  ),
            );
            content = home;
          } else {
            content =
                isDashboardBoard
                    ? Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: DashboardViewSwitcher(
                              view: effectiveView,
                              onChanged: (view) => setState(() => _view = view),
                            ),
                          ),
                        ),
                        Expanded(child: board),
                      ],
                    )
                    : board;
          }

          final mainContent =
              showSideChat
                  ? Row(
                    children: [
                      Expanded(child: content),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).scaffoldBackgroundColor,
                        ),
                        child: SizedBox(
                          width: sideChatWidth,
                          child: BoardChatSheet(
                            boardId: selectedBoardId,
                            fillAvailable: true,
                            onClose:
                                () => setState(() => _chatPanelOpen = false),
                          ),
                        ),
                      ),
                    ],
                  )
                  : content;

          if (!isWideLayout) {
            return SafeArea(
              child: Column(
                children: [
                  topBar,
                  Expanded(
                    child: DashboardWorkspaceSurface(child: mainContent),
                  ),
                ],
              ),
            );
          }

          return Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(end: _workspaceDrawerOpen ? 1 : 0),
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) {
                  final drawerWidth = 64 + ((280 - 64) * value);
                  return SizedBox(
                    width: drawerWidth,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: drawerWidth,
                        maxWidth: drawerWidth,
                        child: child,
                      ),
                    ),
                  );
                },
                child: SizedBox(
                  width: _workspaceDrawerExpandedContent ? 280 : 64,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border(
                        right: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: Consumer(
                      builder: (context, ref, _) {
                        final user = ref.watch(currentUserProvider);
                        final profile =
                            ref.watch(currentUserProfileProvider).valueOrNull;
                        return WorkspaceDrawerContent(
                          boardsValue: boardsValue,
                          pendingInvites: pendingInvites,
                          selectedBoardId: selectedBoardId,
                          profile: profile,
                          userEmail: user?.email,
                          onWorkspaces: () {
                            setState(() => _view = DashboardView.workspaces);
                          },
                          isWorkspacesSelected:
                              _view == DashboardView.workspaces,
                          onUserManagement: () {
                            setState(() => _view = DashboardView.users);
                          },
                          isUserManagementSelected:
                              _view == DashboardView.users,
                          onSelectBoard: (boardId) => _selectBoard(boardId),
                          onRenameBoard:
                              (board) => _showRenameBoard(context, ref, board),
                          onCollaborators:
                              (board) => _showCollaborators(context, board),
                          onLeaveBoard:
                              (board) => _showLeaveBoard(context, ref, board),
                          onDeleteBoard:
                              (board) => _showDeleteBoard(context, ref, board),
                          onAddBoard: () => _showAddBoard(context, ref),
                          onAddTask:
                              () => _showAddTask(context, selectedBoardId),
                          onPendingInvites: () => _showPendingInvites(context),
                          onSettings:
                              () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const SettingsScreen(),
                                ),
                              ),
                          onSignOut:
                              () async =>
                                  ref.read(authRepositoryProvider).signOut(),
                          compact: !_workspaceDrawerExpandedContent,
                          canEditSelectedBoard: canEditSelectedBoard,
                        );
                      },
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SafeArea(
                  child: Column(
                    children: [
                      topBar,
                      Expanded(
                        child: DashboardWorkspaceSurface(child: mainContent),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton:
          !isMobile && (canAddTask || canUseAi)
              ? Padding(
                padding: EdgeInsets.only(
                  right: showSideChat ? sideChatWidth : 0,
                ),
                child: PopupMenuButton<int>(
                  offset: const Offset(0, -128),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  onSelected: (value) {
                    if (value == 1) _showAddTask(context, selectedBoardId);
                    if (value == 2) _showGemini(context, selectedBoardId);
                  },
                  itemBuilder:
                      (context) => [
                        if (canAddTask)
                          PopupMenuItem(
                            value: 1,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.add_task_rounded,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 12),
                                const Text('Add Task'),
                              ],
                            ),
                          ),
                        if (canUseAi)
                          PopupMenuItem(
                            value: 2,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  color:
                                      Theme.of(context).colorScheme.secondary,
                                ),
                                const SizedBox(width: 12),
                                const Text('AI Assistant'),
                              ],
                            ),
                          ),
                      ],
                  child: FloatingActionButton(
                    onPressed: null,
                    child: Icon(
                      canUseAi
                          ? Icons.auto_awesome_rounded
                          : Icons.add_task_rounded,
                    ),
                  ),
                ),
              )
              : null,
    );
  }
}
