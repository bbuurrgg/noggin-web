import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_icons.dart';
import '../../../../core/utils/avatar_image_cache.dart';
import '../../../kanban/domain/kanban_task.dart';

class BoardRailButton extends StatelessWidget {
  const BoardRailButton({
    super.key,
    required this.board,
    required this.selected,
    required this.onPressed,
  });

  final KanbanBoard board;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Tooltip(
        message: board.name,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 42,
            decoration: BoxDecoration(
              color:
                  selected ? colorScheme.primaryContainer : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              board.id == demoBoardId
                  ? Icons.apps_rounded
                  : board.isList
                  ? AppIcons.list
                  : AppIcons.project,
              color:
                  selected
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class RailGroupDivider extends StatelessWidget {
  const RailGroupDivider({super.key, required this.tooltip});

  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Divider(
          height: 1,
          thickness: 1,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
    );
  }
}

class DrawerSectionHeader extends StatelessWidget {
  const DrawerSectionHeader({
    super.key,
    required this.title,
    required this.count,
  });

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '$count',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class DrawerIconButton extends StatelessWidget {
  const DrawerIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.badge,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(icon),
            onPressed: onPressed,
          ),
          if (badge != null)
            Positioned(
              right: 4,
              top: 4,
              child: _NotificationDot(count: badge!),
            ),
        ],
      ),
    );
  }
}

class SelectedBoardActionCard extends StatelessWidget {
  const SelectedBoardActionCard({
    super.key,
    required this.boardsValue,
    required this.selectedBoardId,
    required this.canEditSelectedBoard,
    required this.onAddTask,
    required this.onRenameBoard,
  });

  final AsyncValue<List<KanbanBoard>> boardsValue;
  final String selectedBoardId;
  final bool canEditSelectedBoard;
  final VoidCallback onAddTask;
  final ValueChanged<KanbanBoard> onRenameBoard;

  @override
  Widget build(BuildContext context) {
    final selectedBoard = boardsValue.maybeWhen(
      data:
          (boards) => boards.cast<KanbanBoard?>().firstWhere(
            (board) => board?.id == selectedBoardId,
            orElse: () => null,
          ),
      orElse: () => null,
    );
    if (selectedBoard == null ||
        selectedBoard.id == demoBoardId ||
        !canEditSelectedBoard) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    final isList = selectedBoard.isList;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          child: Row(
            children: [
              Icon(
                isList ? AppIcons.list : AppIcons.project,
                size: 20,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  selectedBoard.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Add task',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_task_rounded, size: 20),
                onPressed: onAddTask,
              ),
              IconButton(
                tooltip: 'Rename',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_rounded, size: 20),
                onPressed: () => onRenameBoard(selectedBoard),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RailIconButton extends StatelessWidget {
  const RailIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.badge,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(icon: Icon(icon), onPressed: onPressed),
          if (badge != null)
            Positioned(
              right: 7,
              top: 7,
              child: _NotificationDot(count: badge!),
            ),
        ],
      ),
    );
  }
}

class _NotificationDot extends StatelessWidget {
  const _NotificationDot({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.error,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        count > 9 ? '9+' : '$count',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Theme.of(context).colorScheme.onError,
          fontWeight: FontWeight.w600,
          fontSize: 9,
        ),
      ),
    );
  }
}

class DrawerAccountFooter extends StatelessWidget {
  const DrawerAccountFooter({
    super.key,
    required this.avatarUrl,
    required this.title,
    required this.subtitle,
    required this.onSettings,
    required this.onSignOut,
    this.onWorkspaces,
    this.onUserManagement,
  });

  final String? avatarUrl;
  final String title;
  final String subtitle;
  final VoidCallback onSettings;
  final Future<void> Function() onSignOut;
  final VoidCallback? onWorkspaces;
  final VoidCallback? onUserManagement;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onSettings,
            child: CircleAvatar(
              radius: 17,
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHighest,
              backgroundImage: AvatarImageCache.provider(avatarUrl),
              child:
                  avatarUrl == null || avatarUrl!.isEmpty
                      ? const Icon(Icons.person_outline_rounded, size: 19)
                      : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onSettings,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.settings_rounded, size: 20),
            onPressed: onSettings,
          ),
          PopupMenuButton<String>(
            tooltip: 'Account actions',
            icon: const Icon(Icons.more_vert_rounded, size: 20),
            onSelected: (value) {
              if (value == 'all-workspaces') onWorkspaces?.call();
              if (value == 'user-management') onUserManagement?.call();
              if (value == 'sign-out') onSignOut();
            },
            itemBuilder:
                (context) => [
                  if (onWorkspaces != null)
                    const PopupMenuItem(
                      value: 'all-workspaces',
                      child: Row(
                        children: [
                          Icon(Icons.view_quilt_rounded, size: 20),
                          SizedBox(width: 12),
                          Text('All Projects & Lists'),
                        ],
                      ),
                    ),
                  if (onUserManagement != null)
                    const PopupMenuItem(
                      value: 'user-management',
                      child: Row(
                        children: [
                          Icon(Icons.shield_rounded, size: 20),
                          SizedBox(width: 12),
                          Text('User Management'),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'sign-out',
                    child: Row(
                      children: [
                        Icon(Icons.logout_rounded, size: 20),
                        SizedBox(width: 12),
                        Text('Sign out'),
                      ],
                    ),
                  ),
                ],
          ),
        ],
      ),
    );
  }
}
