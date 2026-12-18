import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/avatar_image_cache.dart';
import '../../../core/utils/friendly_error_message.dart';
import '../../../core/widgets/app_tag.dart';
import '../../auth/data/auth_providers.dart';
import '../../settings/presentation/settings_screen.dart';
import '../data/user_management_providers.dart';
import '../domain/system_user.dart';

class UserManagementScreen extends ConsumerStatefulWidget {
  const UserManagementScreen({super.key, this.onClose, this.onOpenWorkspaces});

  final VoidCallback? onClose;
  final VoidCallback? onOpenWorkspaces;

  @override
  ConsumerState<UserManagementScreen> createState() =>
      _UserManagementScreenState();
}

class _UserManagementScreenState extends ConsumerState<UserManagementScreen> {
  final _searchController = TextEditingController();
  String _selectedRoleFilter = 'all'; // all, super_admin, admin, member

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _changeUserRole(SystemUser user, String newRole) async {
    final isSuper = newRole == 'super_admin';
    final actionLabel =
        isSuper
            ? 'Promote to Super Admin'
            : newRole == 'admin'
            ? 'Set as Admin'
            : 'Demote to Member';

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Row(
              children: [
                Icon(
                  isSuper
                      ? Icons.shield_rounded
                      : Icons.admin_panel_settings_rounded,
                  color:
                      isSuper
                          ? Theme.of(context).colorScheme.onSurface
                          : const Color(0xFF2563EB),
                ),
                const SizedBox(width: 10),
                Text('$actionLabel?'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Are you sure you want to change ${user.displayTitle}\'s system role to ${newRole.replaceAll('_', ' ').toUpperCase()}?',
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color:
                        isSuper
                            ? Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest
                            : Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color:
                          isSuper
                              ? Theme.of(context).colorScheme.outlineVariant
                              : Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Text(
                    isSuper
                        ? '⚠️ Super Admins have unrestricted oversight across all workspace projects, boards, and system settings.'
                        : 'Members can only access projects and boards to which they have been explicitly invited.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color:
                          isSuper
                              ? Theme.of(context).colorScheme.onSurface
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                  backgroundColor:
                      isSuper
                          ? Theme.of(context).colorScheme.onSurface
                          : Theme.of(context).colorScheme.primary,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(actionLabel),
              ),
            ],
          ),
    );

    if (confirmed != true) return;

    try {
      await ref
          .read(userManagementRepositoryProvider)
          .updateSystemRole(
            userId: user.userId,
            systemRole: newRole,
            isSuperAdmin: isSuper,
          );
      ref.invalidate(systemUsersProvider);
      ref.invalidate(currentUserProfileProvider);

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
                Text(
                  '${user.displayTitle} updated to ${user.effectiveRoleLabel}.',
                ),
              ],
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallback: 'Could not update system role.',
              ),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  Future<void> _editUserProfile(SystemUser user) async {
    final nameController = TextEditingController(text: user.displayName);
    final usernameController = TextEditingController(text: user.username);

    final saved = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Edit User Profile'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Display Name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: usernameController,
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      prefixIcon: Icon(Icons.alternate_email_rounded),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save Changes'),
              ),
            ],
          ),
    );

    if (saved != true) return;

    try {
      await ref
          .read(userManagementRepositoryProvider)
          .updateUserProfile(
            userId: user.userId,
            displayName: nameController.text.trim(),
            username: usernameController.text.trim(),
          );
      ref.invalidate(systemUsersProvider);
      ref.invalidate(currentUserProfileProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('User profile updated.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(e, fallback: 'Could not update profile.'),
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final usersValue = ref.watch(systemUsersProvider);
    final currentUser = ref.watch(currentUserProvider);
    final isSuperAdmin = ref.watch(isSuperAdminProvider);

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
                Icons.shield_rounded,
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
                  'User Management',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
                ),
                Text(
                  'Super Admin Control Panel',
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
          // Toggle Super Admin Mode Pill for testing & evaluation
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Tooltip(
              message: 'Toggle Super Admin preview state',
              child: FilterChip(
                selected: isSuperAdmin,
                avatar: Icon(Icons.shield_outlined, size: 16),
                label: Text(
                  isSuperAdmin ? 'Super Admin: Active' : 'Member Mode',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                onSelected: (val) {
                  ref.read(superAdminTestOverrideProvider.notifier).state = val;
                },
              ),
            ),
          ),
          if (widget.onOpenWorkspaces != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(
                    0xFF7C3AED,
                  ).withValues(alpha: 0.12),
                  foregroundColor: Theme.of(context).colorScheme.onSurface,
                ),
                icon: const Icon(Icons.view_quilt_rounded, size: 16),
                label: const Text('All Projects & Lists'),
                onPressed: widget.onOpenWorkspaces,
              ),
            ),
          IconButton(
            tooltip: 'Refresh user directory',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(systemUsersProvider),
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
      body: usersValue.when(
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
                        fallback: 'Could not load system users directory.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => ref.invalidate(systemUsersProvider),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try Again'),
                    ),
                  ],
                ),
              ),
            ),
        data: (users) {
          final query = _searchController.text.trim().toLowerCase();
          final filteredUsers =
              users.where((u) {
                // Role filter
                if (_selectedRoleFilter == 'super_admin' && !u.isSuperAdmin) {
                  return false;
                }
                if (_selectedRoleFilter == 'admin' &&
                    (u.isSuperAdmin || u.systemRole != 'admin')) {
                  return false;
                }
                if (_selectedRoleFilter == 'member' &&
                    (u.isSuperAdmin || u.systemRole != 'member')) {
                  return false;
                }

                // Search query filter
                if (query.isNotEmpty) {
                  final matchesName = u.displayName.toLowerCase().contains(
                    query,
                  );
                  final matchesEmail = u.email.toLowerCase().contains(query);
                  final matchesUsername = u.username.toLowerCase().contains(
                    query,
                  );
                  final matchesRole = u.effectiveRoleLabel
                      .toLowerCase()
                      .contains(query);
                  return matchesName ||
                      matchesEmail ||
                      matchesUsername ||
                      matchesRole;
                }
                return true;
              }).toList();

          final totalUsersCount = users.length;
          final superAdminsCount = users.where((u) => u.isSuperAdmin).length;
          final totalBoards = users.fold<int>(
            0,
            (sum, u) => sum + u.boardCount,
          );

          return CustomScrollView(
            slivers: [
              // Top metrics cards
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
                          _MetricStatCard(
                            width:
                                isWide
                                    ? (constraints.maxWidth - 24) / 3
                                    : constraints.maxWidth,
                            icon: Icons.people_alt_rounded,
                            iconColor:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            title: 'Total Users',
                            value: '$totalUsersCount',
                            subtitle: 'Registered system accounts',
                          ),
                          _MetricStatCard(
                            width:
                                isWide
                                    ? (constraints.maxWidth - 24) / 3
                                    : constraints.maxWidth,
                            icon: Icons.shield_rounded,
                            iconColor: Theme.of(context).colorScheme.onSurface,
                            title: 'Super Admins',
                            value: '$superAdminsCount',
                            subtitle: 'Full system oversight privilege',
                          ),
                          _MetricStatCard(
                            width:
                                isWide
                                    ? (constraints.maxWidth - 24) / 3
                                    : constraints.maxWidth,
                            icon: Icons.workspaces_rounded,
                            iconColor:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            title: 'Workspace Participations',
                            value: '$totalBoards',
                            subtitle: 'Active user-board links',
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),

              // Search & Filter controls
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
                                'Search users by name, email, @username, or role...',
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
                          ButtonSegment(value: 'all', label: Text('All')),
                          ButtonSegment(
                            value: 'super_admin',
                            label: Text('Super Admins'),
                            icon: Icon(Icons.shield_rounded, size: 16),
                          ),
                          ButtonSegment(
                            value: 'member',
                            label: Text('Members'),
                          ),
                        ],
                        selected: {_selectedRoleFilter},
                        onSelectionChanged: (newSelection) {
                          setState(
                            () => _selectedRoleFilter = newSelection.first,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // User Directory Results
              if (filteredUsers.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_search_rounded,
                            size: 54,
                            color: colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No users found matching "$query"',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Try adjusting your search query or filter tags.',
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
                      final user = filteredUsers[index];
                      final isCurrentUser = currentUser?.id == user.userId;
                      return _UserDirectoryRowCard(
                        user: user,
                        isCurrentUser: isCurrentUser,
                        canManage: isSuperAdmin,
                        onChangeRole:
                            (newRole) => _changeUserRole(user, newRole),
                        onEditProfile: () => _editUserProfile(user),
                      );
                    }, childCount: filteredUsers.length),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MetricStatCard extends StatelessWidget {
  const _MetricStatCard({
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

class _UserDirectoryRowCard extends StatelessWidget {
  const _UserDirectoryRowCard({
    required this.user,
    required this.isCurrentUser,
    required this.canManage,
    required this.onChangeRole,
    required this.onEditProfile,
  });

  final SystemUser user;
  final bool isCurrentUser;
  final bool canManage;
  final ValueChanged<String> onChangeRole;
  final VoidCallback onEditProfile;

  void _copyToClipboard(BuildContext context, String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard!'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSuper = user.isSuperAdmin;
    final createdDateStr = DateFormat('MMM d, yyyy').format(user.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color:
              isSuper
                  ? Theme.of(context).colorScheme.outlineVariant
                  : colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: isSuper ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          // Avatar
          CircleAvatar(
            radius: 20,
            backgroundColor:
                isSuper
                    ? Theme.of(context).colorScheme.surfaceContainerHighest
                    : colorScheme.surfaceContainerHighest,
            backgroundImage: AvatarImageCache.provider(user.avatarUrl),
            child:
                user.avatarUrl == null || user.avatarUrl!.isEmpty
                    ? Text(
                      user.initials,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color:
                            isSuper
                                ? Theme.of(context).colorScheme.onSurface
                                : colorScheme.primary,
                      ),
                    )
                    : null,
          ),
          const SizedBox(width: 14),

          // User details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.displayTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isCurrentUser) ...[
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
                          'You',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      user.handle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '•',
                      style: TextStyle(color: colorScheme.outlineVariant),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap:
                            () =>
                                _copyToClipboard(context, user.email, 'Email'),
                        child: Text(
                          user.email,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Workspaces participation badge
          if (user.boardCount > 0)
            Container(
              margin: const EdgeInsets.only(right: 12),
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
                    Icons.dashboard_outlined,
                    size: 13,
                    color: colorScheme.outline,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${user.boardCount} ${user.boardCount == 1 ? "board" : "boards"}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),

          // Joined Date
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              createdDateStr,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.outline,
                fontSize: 12,
              ),
            ),
          ),

          // Role Badge
          _RolePill(role: user.effectiveRoleLabel, isSuper: isSuper),
          const SizedBox(width: 8),

          // Actions Menu
          PopupMenuButton<String>(
            tooltip: 'User options',
            icon: const Icon(Icons.more_vert_rounded, size: 20),
            onSelected: (action) {
              if (action == 'make_super_admin') {
                onChangeRole('super_admin');
              } else if (action == 'make_admin') {
                onChangeRole('admin');
              } else if (action == 'make_member') {
                onChangeRole('member');
              } else if (action == 'edit_profile') {
                onEditProfile();
              } else if (action == 'copy_id') {
                _copyToClipboard(context, user.userId, 'User ID');
              } else if (action == 'copy_email') {
                _copyToClipboard(context, user.email, 'Email address');
              }
            },
            itemBuilder:
                (context) => [
                  if (canManage) ...[
                    if (!isSuper)
                      PopupMenuItem(
                        value: 'make_super_admin',
                        child: Row(
                          children: [
                            Icon(
                              Icons.shield_rounded,
                              size: 18,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            SizedBox(width: 10),
                            Text('Promote to Super Admin'),
                          ],
                        ),
                      )
                    else
                      const PopupMenuItem(
                        value: 'make_member',
                        child: Row(
                          children: [
                            Icon(Icons.person_outline_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Demote to Member'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'edit_profile',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 10),
                          Text('Edit Profile Info'),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                  ],
                  const PopupMenuItem(
                    value: 'copy_email',
                    child: Row(
                      children: [
                        Icon(Icons.copy_rounded, size: 18),
                        SizedBox(width: 10),
                        Text('Copy Email'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'copy_id',
                    child: Row(
                      children: [
                        Icon(Icons.tag_rounded, size: 18),
                        SizedBox(width: 10),
                        Text('Copy User ID'),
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

class _RolePill extends StatelessWidget {
  const _RolePill({required this.role, required this.isSuper});

  final String role;
  final bool isSuper;

  @override
  Widget build(BuildContext context) {
    return AppTag(
      role,
      icon:
          isSuper
              ? Icons.shield_outlined
              : role == 'Admin'
              ? Icons.verified_user_outlined
              : Icons.person_outline_rounded,
      color:
          isSuper || role == 'Admin'
              ? Theme.of(context).colorScheme.onSurface
              : null,
    );
  }
}
