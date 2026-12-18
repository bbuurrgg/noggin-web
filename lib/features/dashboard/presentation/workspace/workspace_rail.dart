import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/avatar_image_cache.dart';
import '../../../kanban/domain/kanban_task.dart';
import 'workspace_nav_widgets.dart';

class WorkspaceRailContent extends StatelessWidget {
  const WorkspaceRailContent({
    super.key,
    required this.boardsValue,
    required this.pendingInvites,
    required this.selectedBoardId,
    required this.avatarUrl,
    required this.onSelectBoard,
    required this.onAddBoard,
    required this.onPendingInvites,
    required this.onSettings,
    this.onWorkspaces,
    this.isWorkspacesSelected = false,
    this.onUserManagement,
    this.isUserManagementSelected = false,
  });

  final AsyncValue<List<KanbanBoard>> boardsValue;
  final List<KanbanPendingBoardInvite> pendingInvites;
  final String selectedBoardId;
  final String? avatarUrl;
  final ValueChanged<String> onSelectBoard;
  final VoidCallback onAddBoard;
  final VoidCallback onPendingInvites;
  final VoidCallback onSettings;
  final VoidCallback? onWorkspaces;
  final bool isWorkspacesSelected;
  final VoidCallback? onUserManagement;
  final bool isUserManagementSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          const SizedBox(height: 10),
          Tooltip(
            message: 'Dashboard',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onSelectBoard(demoBoardId),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color:
                      selectedBoardId == demoBoardId
                          ? Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Image.asset('images/logo_256.png', height: 28),
              ),
            ),
          ),
          const SizedBox(height: 10),
          RailIconButton(
            tooltip: 'New board',
            icon: Icons.add_rounded,
            onPressed: onAddBoard,
          ),
          if (pendingInvites.isNotEmpty)
            RailIconButton(
              tooltip: 'Pending invites',
              icon: Icons.mark_email_unread_rounded,
              badge: pendingInvites.length,
              onPressed: onPendingInvites,
            ),
          const Divider(height: 18),
          Expanded(
            child: boardsValue.when(
              data: (boards) {
                final projectBoards =
                    boards
                        .where(
                          (board) => board.id != demoBoardId && board.isProject,
                        )
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));
                final listBoards =
                    boards
                        .where(
                          (board) => board.id != demoBoardId && board.isList,
                        )
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));

                return ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  children: [
                    for (final board in projectBoards)
                      BoardRailButton(
                        board: board,
                        selected: board.id == selectedBoardId,
                        onPressed: () => onSelectBoard(board.id),
                      ),
                    if (listBoards.isNotEmpty)
                      const RailGroupDivider(tooltip: 'Lists'),
                    for (final board in listBoards)
                      BoardRailButton(
                        board: board,
                        selected: board.id == selectedBoardId,
                        onPressed: () => onSelectBoard(board.id),
                      ),
                  ],
                );
              },
              loading:
                  () => const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
              error:
                  (_, _) => const Center(
                    child: Icon(Icons.error_outline_rounded, size: 20),
                  ),
            ),
          ),
          const Divider(height: 1),
          if (onWorkspaces != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Tooltip(
                message: 'All Projects & Lists (Super Admin)',
                child: IconButton(
                  onPressed: onWorkspaces,
                  icon: Icon(
                    Icons.view_quilt_rounded,
                    color:
                        isWorkspacesSelected
                            ? Theme.of(context).colorScheme.onSurface
                            : null,
                    size: 20,
                  ),
                ),
              ),
            ),
          if (onUserManagement != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Tooltip(
                message: 'User Management (Super Admin)',
                child: IconButton(
                  onPressed: onUserManagement,
                  icon: Icon(
                    Icons.shield_rounded,
                    color:
                        isUserManagementSelected
                            ? Theme.of(context).colorScheme.onSurface
                            : null,
                    size: 20,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Tooltip(
              message: 'Settings',
              child: IconButton(
                onPressed: onSettings,
                icon: CircleAvatar(
                  radius: 16,
                  backgroundColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  backgroundImage: AvatarImageCache.provider(avatarUrl),
                  child:
                      avatarUrl == null || avatarUrl!.isEmpty
                          ? const Icon(Icons.person_outline_rounded, size: 18)
                          : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
