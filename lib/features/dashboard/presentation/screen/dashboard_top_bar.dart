part of '../dashboard_screen.dart';

/// The workspace top bar with drawer toggle, notifications and actions.
mixin _DashboardTopBar on _DashboardStateBase, _DashboardBoardActions {
  Widget _buildTopBar(
    BuildContext context, {
    required String selectedBoardId,
    required bool canEditSelectedBoard,
    required bool isWideLayout,
    required bool showSideChat,
    required bool isDashboardBoard,
    required bool isSuperAdmin,
    required String workspaceTitle,
  }) {
    return Builder(
      builder:
          (context) => WorkspaceTopBar(
            title: workspaceTitle,
            drawerOpen: isWideLayout && _workspaceDrawerOpen,
            onToggleDrawer: () {
              if (isWideLayout) {
                if (_workspaceDrawerOpen) {
                  ref.read(workspaceSideMenuWidthProvider.notifier).state =
                      64.0;
                  setState(() {
                    _workspaceDrawerExpandedContent = false;
                    _workspaceDrawerOpen = false;
                  });
                } else {
                  ref.read(workspaceSideMenuWidthProvider.notifier).state =
                      280.0;
                  setState(() => _workspaceDrawerOpen = true);
                  Future<void>.delayed(const Duration(milliseconds: 150), () {
                    if (!mounted || !_workspaceDrawerOpen) return;
                    setState(() => _workspaceDrawerExpandedContent = true);
                  });
                }
                return;
              }

              Scaffold.of(context).openDrawer();
            },
            actions: [
              IconButton(
                tooltip:
                    isSuperAdmin
                        ? 'All Projects & Lists (Super Admin)'
                        : 'Projects & Lists',
                icon: Icon(
                  Icons.view_quilt_rounded,
                  color:
                      _view == DashboardView.workspaces
                          ? Theme.of(context).colorScheme.onSurface
                          : null,
                ),
                onPressed: () {
                  setState(() {
                    _view =
                        _view == DashboardView.workspaces
                            ? DashboardView.home
                            : DashboardView.workspaces;
                  });
                },
              ),
              IconButton(
                tooltip:
                    isSuperAdmin
                        ? 'User Management (Super Admin)'
                        : 'User Management',
                icon: Icon(
                  Icons.shield_rounded,
                  color:
                      _view == DashboardView.users
                          ? Theme.of(context).colorScheme.onSurface
                          : null,
                ),
                onPressed: () {
                  setState(() {
                    _view =
                        _view == DashboardView.users
                            ? DashboardView.home
                            : DashboardView.users;
                  });
                },
              ),
              if (!isDashboardBoard) PresenceAction(boardId: selectedBoardId),
              if (!isDashboardBoard)
                IconButton(
                  tooltip: showSideChat ? 'Close board chat' : 'Board chat',
                  icon: Icon(
                    Icons.forum_rounded,
                    color:
                        showSideChat
                            ? Theme.of(context).colorScheme.onSurface
                            : null,
                  ),
                  onPressed: () {
                    if (isWideLayout) {
                      setState(() => _chatPanelOpen = !_chatPanelOpen);
                      return;
                    }

                    _showChat(context, selectedBoardId);
                  },
                ),
              NotificationsAction(
                onOpenChat: (boardId) => _showChat(context, boardId),
                onOpenTask:
                    (boardId, task) => _showTask(context, boardId, task),
                onOpenInvites: () => _showPendingInvites(context),
              ),
              if (!isDashboardBoard)
                IconButton(
                  tooltip: 'Activity',
                  icon: const Icon(Icons.history_rounded),
                  onPressed: () => _showActivity(context, selectedBoardId),
                ),
              if (!isDashboardBoard && canEditSelectedBoard)
                IconButton(
                  tooltip: 'Add task',
                  icon: const Icon(Icons.add_task_rounded),
                  onPressed: () => _showAddTask(context, selectedBoardId),
                ),
            ],
          ),
    );
  }
}
