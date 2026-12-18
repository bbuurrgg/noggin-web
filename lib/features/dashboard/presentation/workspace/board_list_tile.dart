import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/widgets/app_tag.dart';
import '../../../kanban/data/kanban_providers.dart';
import '../../../kanban/domain/kanban_task.dart';
import '../../../user_management/data/user_management_providers.dart';

class BoardListTile extends ConsumerWidget {
  const BoardListTile({
    super.key,
    required this.board,
    required this.selected,
    required this.onSelect,
    required this.onRename,
    required this.onCollaborators,
    required this.onLeave,
    required this.onDelete,
  });

  final KanbanBoard board;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onRename;
  final VoidCallback onCollaborators;
  final VoidCallback onLeave;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    if (board.id == demoBoardId) {
      return CompactDrawerRow(
        icon: Icons.apps_rounded,
        title: board.name,
        selected: selected,
        onTap: onSelect,
      );
    }

    final access = ref.watch(boardAccessProvider(board.id)).value;
    final members = ref.watch(boardMembersProvider(board.id)).value ?? [];
    final invites = ref.watch(boardInvitesProvider(board.id)).value ?? [];
    final collaboratorCount = members.where((m) => !m.isOwner).length;
    final shared = collaboratorCount > 0 || invites.isNotEmpty;
    final roleLabel = access == null ? 'Shared' : _roleLabel(access);

    return CompactDrawerRow(
      icon: board.isList ? AppIcons.list : AppIcons.project,
      title: board.name,
      selected: selected,
      onTap: onSelect,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 64),
              child: AppTag(roleLabel),
            ),
          if (shared)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Tooltip(
                message:
                    invites.isEmpty
                        ? '$collaboratorCount collaborator${collaboratorCount == 1 ? '' : 's'}'
                        : '$collaboratorCount collaborator${collaboratorCount == 1 ? '' : 's'}, ${invites.length} pending',
                child: Icon(
                  invites.isEmpty
                      ? Icons.people_alt_rounded
                      : Icons.mark_email_unread_rounded,
                  size: 16,
                  color: colorScheme.primary,
                ),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Board actions',
            icon: const Icon(Icons.more_vert_rounded, size: 19),
            onSelected: (value) {
              if (value == 'copy-id') {
                Clipboard.setData(ClipboardData(text: board.id));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Board ID copied: ${board.id}'),
                    backgroundColor: Colors.black87,
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
              if (value == 'rename') onRename();
              if (value == 'collaborators') onCollaborators();
              if (value == 'leave') onLeave();
              if (value == 'delete') onDelete();
            },
            itemBuilder:
                (context) => [
                  const PopupMenuItem(
                    value: 'copy-id',
                    child: Row(
                      children: [
                        Icon(Icons.copy_rounded, size: 20),
                        SizedBox(width: 12),
                        Text('Copy Board ID'),
                      ],
                    ),
                  ),
                  if (access?.canEdit ?? false)
                    const PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          Icon(Icons.edit_rounded, size: 20),
                          SizedBox(width: 12),
                          Text('Rename'),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'collaborators',
                    child: Row(
                      children: [
                        Icon(Icons.group_rounded, size: 20),
                        SizedBox(width: 12),
                        Text('Collaborators'),
                      ],
                    ),
                  ),
                  if (access != null && !access.isOwner)
                    const PopupMenuItem(
                      value: 'leave',
                      child: Row(
                        children: [
                          Icon(Icons.exit_to_app_rounded, size: 20),
                          SizedBox(width: 12),
                          Text('Leave board'),
                        ],
                      ),
                    ),
                  if ((access?.isOwner ?? false) ||
                      ref.watch(isSuperAdminProvider))
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded, size: 20),
                          SizedBox(width: 12),
                          Text('Delete'),
                        ],
                      ),
                    ),
                ],
          ),
        ],
      ),
    );
  }

  String _roleLabel(KanbanBoardMember member) {
    if (member.isOwner) return 'Owner';
    return switch (member.role) {
      'editor' => 'Editor',
      'viewer' => 'Viewer',
      _ => 'Collaborator',
    };
  }
}

class CompactDrawerRow extends StatelessWidget {
  const CompactDrawerRow({
    super.key,
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 42,
          decoration: BoxDecoration(
            color: selected ? colorScheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 3,
                height: 24,
                decoration: BoxDecoration(
                  color: selected ? colorScheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 9),
              Icon(
                icon,
                size: 20,
                color:
                    selected
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color:
                        selected
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}
