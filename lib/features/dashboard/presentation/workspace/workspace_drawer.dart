import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/friendly_error_message.dart';
import '../../../../core/widgets/app_tag.dart';
import '../../../kanban/domain/kanban_task.dart';
import '../../../settings/presentation/settings_screen.dart';
import 'board_list_tile.dart';
import 'workspace_nav_widgets.dart';
import 'workspace_rail.dart';

class WorkspaceDrawerContent extends StatefulWidget {
  const WorkspaceDrawerContent({
    super.key,
    required this.boardsValue,
    required this.pendingInvites,
    required this.selectedBoardId,
    required this.profile,
    required this.userEmail,
    required this.onSelectBoard,
    required this.onRenameBoard,
    required this.onCollaborators,
    required this.onLeaveBoard,
    required this.onDeleteBoard,
    required this.onAddBoard,
    required this.onAddTask,
    required this.onPendingInvites,
    required this.onSettings,
    required this.onSignOut,
    required this.canEditSelectedBoard,
    this.compact = false,
    this.onWorkspaces,
    this.isWorkspacesSelected = false,
    this.onUserManagement,
    this.isUserManagementSelected = false,
  });

  final AsyncValue<List<KanbanBoard>> boardsValue;
  final List<KanbanPendingBoardInvite> pendingInvites;
  final String selectedBoardId;
  final UserProfile? profile;
  final String? userEmail;
  final ValueChanged<String> onSelectBoard;
  final ValueChanged<KanbanBoard> onRenameBoard;
  final ValueChanged<KanbanBoard> onCollaborators;
  final ValueChanged<KanbanBoard> onLeaveBoard;
  final ValueChanged<KanbanBoard> onDeleteBoard;
  final VoidCallback onAddBoard;
  final VoidCallback onAddTask;
  final VoidCallback onPendingInvites;
  final VoidCallback onSettings;
  final Future<void> Function() onSignOut;
  final bool canEditSelectedBoard;
  final bool compact;
  final VoidCallback? onWorkspaces;
  final bool isWorkspacesSelected;
  final VoidCallback? onUserManagement;
  final bool isUserManagementSelected;

  @override
  State<WorkspaceDrawerContent> createState() => _WorkspaceDrawerContentState();
}

class _WorkspaceDrawerContentState extends State<WorkspaceDrawerContent> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final avatarUrl = widget.profile?.avatarUrl;
    if (widget.compact) {
      return WorkspaceRailContent(
        boardsValue: widget.boardsValue,
        pendingInvites: widget.pendingInvites,
        selectedBoardId: widget.selectedBoardId,
        avatarUrl: avatarUrl,
        onSelectBoard: widget.onSelectBoard,
        onAddBoard: widget.onAddBoard,
        onPendingInvites: widget.onPendingInvites,
        onSettings: widget.onSettings,
        onWorkspaces: widget.onWorkspaces,
        isWorkspacesSelected: widget.isWorkspacesSelected,
        onUserManagement: widget.onUserManagement,
        isUserManagementSelected: widget.isUserManagementSelected,
      );
    }

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: 'Dashboard',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => widget.onSelectBoard(demoBoardId),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 8,
                        ),
                        decoration: BoxDecoration(
                          color:
                              widget.selectedBoardId == demoBoardId
                                  ? Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest
                                  : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset('images/logo_256.png', height: 28),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                'Noggin',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(
                                  context,
                                ).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFC53627),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.pendingInvites.isNotEmpty)
                  DrawerIconButton(
                    tooltip: 'Pending invites',
                    icon: Icons.mark_email_unread_rounded,
                    badge: widget.pendingInvites.length,
                    onPressed: widget.onPendingInvites,
                  ),
                DrawerIconButton(
                  tooltip: 'New board',
                  icon: Icons.add_rounded,
                  onPressed: widget.onAddBoard,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SizedBox(
              height: 40,
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value.trim()),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search boards',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon:
                      _query.isEmpty
                          ? null
                          : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                  contentPadding: EdgeInsets.zero,
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          SelectedBoardActionCard(
            boardsValue: widget.boardsValue,
            selectedBoardId: widget.selectedBoardId,
            canEditSelectedBoard: widget.canEditSelectedBoard,
            onAddTask: widget.onAddTask,
            onRenameBoard: widget.onRenameBoard,
          ),
          Expanded(
            child: widget.boardsValue.when(
              data: (boards) {
                if (boards.isEmpty) return const SizedBox();

                final projectBoards =
                    boards
                        .where(
                          (board) => board.id != demoBoardId && board.isProject,
                        )
                        .where(_matchesSearch)
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));
                final listBoards =
                    boards
                        .where(
                          (board) => board.id != demoBoardId && board.isList,
                        )
                        .where(_matchesSearch)
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));
                final hasSearchResults =
                    projectBoards.isNotEmpty || listBoards.isNotEmpty;

                if (!hasSearchResults) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'No boards found',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  children: [
                    if (projectBoards.isNotEmpty) ...[
                      DrawerSectionHeader(
                        title: 'Projects',
                        count: projectBoards.length,
                      ),
                      for (final board in projectBoards)
                        BoardListTile(
                          board: board,
                          selected: board.id == widget.selectedBoardId,
                          onSelect: () => widget.onSelectBoard(board.id),
                          onRename: () => widget.onRenameBoard(board),
                          onCollaborators: () => widget.onCollaborators(board),
                          onLeave: () => widget.onLeaveBoard(board),
                          onDelete: () => widget.onDeleteBoard(board),
                        ),
                    ],
                    if (listBoards.isNotEmpty) ...[
                      DrawerSectionHeader(
                        title: 'Lists',
                        count: listBoards.length,
                      ),
                      for (final board in listBoards)
                        BoardListTile(
                          board: board,
                          selected: board.id == widget.selectedBoardId,
                          onSelect: () => widget.onSelectBoard(board.id),
                          onRename: () => widget.onRenameBoard(board),
                          onCollaborators: () => widget.onCollaborators(board),
                          onLeave: () => widget.onLeaveBoard(board),
                          onDelete: () => widget.onDeleteBoard(board),
                        ),
                    ],
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error:
                  (error, _) => Center(
                    child: Text(
                      friendlyErrorMessage(
                        error,
                        fallback: 'Could not load boards.',
                      ),
                    ),
                  ),
            ),
          ),
          if (widget.onWorkspaces != null) ...[
            const Divider(height: 1),
            CompactDrawerRow(
              icon: Icons.view_quilt_rounded,
              title: 'All Projects & Lists',
              selected: widget.isWorkspacesSelected,
              onTap: widget.onWorkspaces!,
              trailing: const Padding(
                padding: EdgeInsets.only(right: 10),
                child: AppTag('Admin'),
              ),
            ),
          ],
          if (widget.onUserManagement != null) ...[
            const Divider(height: 1),
            CompactDrawerRow(
              icon: Icons.shield_rounded,
              title: 'User Management',
              selected: widget.isUserManagementSelected,
              onTap: widget.onUserManagement!,
              trailing: const Padding(
                padding: EdgeInsets.only(right: 10),
                child: AppTag('Admin'),
              ),
            ),
          ],
          const Divider(height: 1),
          DrawerAccountFooter(
            avatarUrl: avatarUrl,
            title:
                widget.profile?.displayName.trim().isNotEmpty == true
                    ? widget.profile!.displayName
                    : widget.userEmail ?? 'Signed in',
            subtitle:
                widget.profile?.username.trim().isNotEmpty == true
                    ? '@${widget.profile!.username}'
                    : widget.userEmail ?? 'Noggin account',
            onSettings: widget.onSettings,
            onSignOut: widget.onSignOut,
            onWorkspaces: widget.onWorkspaces,
            onUserManagement: widget.onUserManagement,
          ),
        ],
      ),
    );
  }

  bool _matchesSearch(KanbanBoard board) {
    if (_query.isEmpty) return true;
    return board.name.toLowerCase().contains(_query.toLowerCase());
  }
}
