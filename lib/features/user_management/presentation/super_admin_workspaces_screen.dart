import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/utils/friendly_error_message.dart';
import '../../kanban/data/kanban_providers.dart';
import '../../kanban/domain/kanban_task.dart';
import '../data/user_management_providers.dart';
import '../domain/system_board.dart';

class SuperAdminWorkspacesScreen extends ConsumerStatefulWidget {
  const SuperAdminWorkspacesScreen({
    super.key,
    this.onClose,
    this.onSelectBoard,
  });

  final VoidCallback? onClose;
  final ValueChanged<String>? onSelectBoard;

  @override
  ConsumerState<SuperAdminWorkspacesScreen> createState() =>
      _SuperAdminWorkspacesScreenState();
}

class _SuperAdminWorkspacesScreenState
    extends ConsumerState<SuperAdminWorkspacesScreen> {
  final _searchController = TextEditingController();
  String _selectedFilter = 'all'; // all, project, list
  String? _deletingBoardId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmAndDeleteBoard(SystemBoard board) async {
    final typeLabel = board.typeLabel;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: Theme.of(context).colorScheme.error,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text('Delete $typeLabel?')),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: 'Are you sure you want to permanently delete ',
                    children: [
                      TextSpan(
                        text: '"${board.name}"',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const TextSpan(text: '?'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.errorContainer.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.error.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Irreversible Action',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'This will completely remove this $typeLabel, including all of its stages, tasks, comments, drive attachments, and member associations.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Owner: ${board.ownerDisplayTitle} (${board.ownerEmail})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text('Delete $typeLabel'),
              ),
            ],
          ),
    );

    if (confirmed != true) return;

    setState(() => _deletingBoardId = board.id);
    try {
      await ref
          .read(userManagementRepositoryProvider)
          .deleteSystemBoard(board.id);
      final currentSelected = ref.read(selectedBoardIdProvider);
      if (currentSelected == board.id) {
        ref.read(selectedBoardIdProvider.notifier).state = demoBoardId;
      }
      ref.invalidate(systemBoardsProvider);
      ref.invalidate(allBoardsProvider);
      invalidateKanban(ref, boardId: board.id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$typeLabel "${board.name}" deleted successfully.',
                  ),
                ),
              ],
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: 'Could not delete $typeLabel.'),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _deletingBoardId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSuperAdmin = ref.watch(isSuperAdminProvider);
    final boardsValue = ref.watch(systemBoardsProvider);

    // Super Admin security gate
    if (!isSuperAdmin) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Access Denied'),
          leading:
              widget.onClose != null
                  ? IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: widget.onClose,
                  )
                  : null,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 56,
                  color: Colors.amber,
                ),
                const SizedBox(height: 16),
                Text(
                  'Super Admin Privileges Required',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'This page provides system-wide project and list oversight, and is restricted to Super Administrators.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 20),
                if (widget.onClose != null)
                  FilledButton.icon(
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.dashboard_rounded),
                    label: const Text('Return to Dashboard'),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.view_quilt_rounded,
                color: Theme.of(context).colorScheme.onSurface,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'All Projects & Lists',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
                ),
                Text(
                  'Super Admin Workspace Oversight',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Tooltip(
              message: 'Toggle Super Admin preview state',
              child: FilterChip(
                selected: isSuperAdmin,
                avatar: const Icon(Icons.shield_outlined, size: 16),
                label: const Text('Super Admin: Active'),
                onSelected: (val) {
                  ref.read(superAdminTestOverrideProvider.notifier).state = val;
                },
              ),
            ),
          ),
          IconButton(
            tooltip: 'Refresh workspaces list',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(systemBoardsProvider),
          ),
          if (widget.onClose != null)
            IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close_rounded),
              onPressed: widget.onClose,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: boardsValue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 48,
                      color: colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      friendlyErrorMessage(
                        error,
                        fallback: 'Could not load system projects and lists.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => ref.invalidate(systemBoardsProvider),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try Again'),
                    ),
                  ],
                ),
              ),
            ),
        data: (boards) {
          final query = _searchController.text.trim().toLowerCase();
          final filteredBoards =
              boards.where((b) {
                // Type filter
                if (_selectedFilter == 'project' && !b.isProject) return false;
                if (_selectedFilter == 'list' && !b.isList) return false;

                // Search query filter
                if (query.isNotEmpty) {
                  final matchesName = b.name.toLowerCase().contains(query);
                  final matchesOwner = b.ownerDisplayTitle
                      .toLowerCase()
                      .contains(query);
                  final matchesEmail = b.ownerEmail.toLowerCase().contains(
                    query,
                  );
                  final matchesUsername = b.ownerUsername
                      .toLowerCase()
                      .contains(query);
                  return matchesName ||
                      matchesOwner ||
                      matchesEmail ||
                      matchesUsername;
                }
                return true;
              }).toList();

          final projectCount = boards.where((b) => b.isProject).length;
          final listCount = boards.where((b) => b.isList).length;
          final totalTasks = boards.fold<int>(0, (sum, b) => sum + b.taskCount);

          return CustomScrollView(
            slivers: [
              // Top Metrics Cards
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth > 700;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _WorkspaceMetricCard(
                            width:
                                isWide
                                    ? (constraints.maxWidth - 24) / 3
                                    : constraints.maxWidth,
                            icon: AppIcons.project,
                            iconColor:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            title: 'Total Projects',
                            value: '$projectCount',
                            subtitle: 'Interactive kanban & canvas workspaces',
                          ),
                          _WorkspaceMetricCard(
                            width:
                                isWide
                                    ? (constraints.maxWidth - 24) / 3
                                    : constraints.maxWidth,
                            icon: AppIcons.list,
                            iconColor:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            title: 'Total Lists',
                            value: '$listCount',
                            subtitle: 'Simplified task list boards',
                          ),
                          _WorkspaceMetricCard(
                            width:
                                isWide
                                    ? (constraints.maxWidth - 24) / 3
                                    : constraints.maxWidth,
                            icon: Icons.task_alt_rounded,
                            iconColor: Theme.of(context).colorScheme.onSurface,
                            title: 'Total System Tasks',
                            value: '$totalTasks',
                            subtitle: 'Work items across all boards',
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),

              // Search & Filter Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText:
                                'Search by project or list name, owner name, or email...',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 20,
                            ),
                            suffixIcon:
                                _searchController.text.isNotEmpty
                                    ? IconButton(
                                      icon: const Icon(
                                        Icons.clear_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                      },
                                    )
                                    : null,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'all',
                            label: Text('All Workspaces'),
                          ),
                          ButtonSegment(
                            value: 'project',
                            label: Text('Projects'),
                            icon: Icon(AppIcons.project, size: 16),
                          ),
                          ButtonSegment(
                            value: 'list',
                            label: Text('Lists'),
                            icon: Icon(AppIcons.list, size: 16),
                          ),
                        ],
                        selected: {_selectedFilter},
                        onSelectionChanged: (newSelection) {
                          setState(() => _selectedFilter = newSelection.first);
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Empty Search Results
              if (filteredBoards.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_off_rounded,
                            size: 54,
                            color: colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No workspaces found matching "$query"',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Try clearing the search query or switching filters.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final board = filteredBoards[index];
                      final isDeleting = _deletingBoardId == board.id;
                      return _SystemBoardCard(
                        board: board,
                        isDeleting: isDeleting,
                        onOpen:
                            widget.onSelectBoard != null
                                ? () => widget.onSelectBoard!(board.id)
                                : null,
                        onDelete: () => _confirmAndDeleteBoard(board),
                      );
                    }, childCount: filteredBoards.length),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _WorkspaceMetricCard extends StatelessWidget {
  const _WorkspaceMetricCard({
    required this.width,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    required this.subtitle,
  });

  final double width;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SystemBoardCard extends StatelessWidget {
  const _SystemBoardCard({
    required this.board,
    required this.isDeleting,
    this.onOpen,
    required this.onDelete,
  });

  final SystemBoard board;
  final bool isDeleting;
  final VoidCallback? onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isProject = board.isProject;
    final createdDateStr = DateFormat('MMM d, yyyy').format(board.createdAt);

    final typeColor =
        isProject ? const Color(0xFF2563EB) : const Color(0xFF0F766E);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          // Board Type Icon
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: typeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isProject ? AppIcons.project : AppIcons.list,
              size: 20,
              color: typeColor,
            ),
          ),
          const SizedBox(width: 14),

          // Board Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        board.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        board.typeLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: typeColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 13,
                      color: colorScheme.outline,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      board.ownerDisplayTitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '(${board.ownerEmail})',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.outline,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '•',
                      style: TextStyle(color: colorScheme.outlineVariant),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Created $createdDateStr',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.outline,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Tasks count badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.task_alt_rounded,
                  size: 13,
                  color: colorScheme.outline,
                ),
                const SizedBox(width: 4),
                Text(
                  '${board.taskCount} ${board.taskCount == 1 ? "task" : "tasks"}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Collaborators count badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.people_outline_rounded,
                  size: 13,
                  color: colorScheme.outline,
                ),
                const SizedBox(width: 4),
                Text(
                  '${board.memberCount} ${board.memberCount == 1 ? "member" : "members"}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Open workspace button
          if (onOpen != null)
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_forward_rounded, size: 15),
              label: const Text('Open'),
            ),
          const SizedBox(width: 8),

          // Delete workspace button
          IconButton(
            tooltip: 'Delete ${board.typeLabel} (Super Admin)',
            style: IconButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              hoverColor: Theme.of(
                context,
              ).colorScheme.errorContainer.withValues(alpha: 0.4),
            ),
            icon:
                isDeleting
                    ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.delete_forever_rounded, size: 20),
            onPressed: isDeleting ? null : onDelete,
          ),
        ],
      ),
    );
  }
}
