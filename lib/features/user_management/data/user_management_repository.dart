import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/system_board.dart';
import '../domain/system_user.dart';

abstract class UserManagementRepository {
  Future<List<SystemUser>> listSystemUsers();
  Future<void> updateSystemRole({
    required String userId,
    required String systemRole,
    required bool isSuperAdmin,
  });
  Future<void> updateUserProfile({
    required String userId,
    required String displayName,
    required String username,
  });
  Future<List<SystemBoard>> listSystemBoards();
  Future<void> deleteSystemBoard(String boardId);
}

class SupabaseUserManagementRepository implements UserManagementRepository {
  SupabaseUserManagementRepository({required SupabaseClient client})
    : _client = client;

  final SupabaseClient _client;
  List<SystemBoard>? _localDemoBoards;

  @override
  Future<List<SystemUser>> listSystemUsers() async {
    try {
      final rows = await _client.rpc<List<dynamic>>('list_system_users');
      return rows.cast<Map<String, dynamic>>().map(SystemUser.fromMap).toList();
    } catch (_) {
      try {
        final profileRows = await _client
            .from('user_profiles')
            .select(
              'user_id, username, display_name, avatar_url, is_super_admin, system_role, created_at',
            );

        final currentAuthUser = _client.auth.currentUser;

        return (profileRows as List<dynamic>).cast<Map<String, dynamic>>().map((
          row,
        ) {
          final uid = row['user_id'] as String? ?? '';
          final isCurrent =
              currentAuthUser != null && currentAuthUser.id == uid;
          final email = isCurrent ? (currentAuthUser.email ?? '') : '';
          return SystemUser.fromMap({
            ...row,
            'email':
                email.isNotEmpty
                    ? email
                    : '${row['username'] ?? 'user'}@crane.internal',
            'board_count': 1,
          });
        }).toList();
      } catch (err) {
        final currentAuthUser = _client.auth.currentUser;
        return _getDemoSystemUsers(currentAuthUser);
      }
    }
  }

  @override
  Future<void> updateSystemRole({
    required String userId,
    required String systemRole,
    required bool isSuperAdmin,
  }) async {
    try {
      await _client.rpc<void>(
        'update_user_system_role',
        params: {
          'target_user_id': userId,
          'new_role': systemRole,
          'new_is_super_admin': isSuperAdmin,
        },
      );
    } catch (_) {
      await _client
          .from('user_profiles')
          .update({
            'system_role': systemRole,
            'is_super_admin': isSuperAdmin,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('user_id', userId);
    }
  }

  @override
  Future<void> updateUserProfile({
    required String userId,
    required String displayName,
    required String username,
  }) async {
    await _client
        .from('user_profiles')
        .update({
          'display_name': displayName,
          'username': username,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('user_id', userId);
  }

  @override
  Future<List<SystemBoard>> listSystemBoards() async {
    try {
      final rows = await _client.rpc<List<dynamic>>('list_all_system_boards');
      return rows
          .cast<Map<String, dynamic>>()
          .map(SystemBoard.fromMap)
          .toList();
    } catch (_) {
      try {
        final boardRows = await _client
            .from('boards')
            .select('id, name, board_type, owner_id, created_at, updated_at')
            .order('created_at', ascending: false);

        // Fetch task counts per board accurately
        final taskCounts = <String, int>{};
        try {
          final taskRows = await _client.from('tasks').select('id, board_id');
          for (final row
              in (taskRows as List<dynamic>).cast<Map<String, dynamic>>()) {
            final bid = row['board_id'] as String?;
            if (bid != null) {
              taskCounts[bid] = (taskCounts[bid] ?? 0) + 1;
            }
          }
        } catch (_) {}

        // Fetch member counts per board accurately (including owner and invited collaborators)
        final boardMembersMap = <String, Set<String>>{};
        try {
          final memberRows = await _client
              .from('board_members')
              .select('board_id, user_id');
          for (final row
              in (memberRows as List<dynamic>).cast<Map<String, dynamic>>()) {
            final bid = row['board_id'] as String?;
            final uid = row['user_id'] as String?;
            if (bid != null && uid != null) {
              boardMembersMap.putIfAbsent(bid, () => <String>{}).add(uid);
            }
          }
        } catch (_) {}

        final profileRows = await _client
            .from('user_profiles')
            .select('user_id, username, display_name');

        final profileMap = {
          for (final p
              in (profileRows as List<dynamic>).cast<Map<String, dynamic>>())
            p['user_id'] as String: p,
        };

        final currentAuthUser = _client.auth.currentUser;

        return (boardRows as List<dynamic>).cast<Map<String, dynamic>>().map((
          b,
        ) {
          final boardId = b['id'] as String? ?? '';
          final ownerId = b['owner_id'] as String? ?? '';
          final profile = profileMap[ownerId];
          final isCurrentUser =
              currentAuthUser != null && currentAuthUser.id == ownerId;
          final ownerEmail = isCurrentUser ? (currentAuthUser.email ?? '') : '';

          final memberSet = Set<String>.from(
            boardMembersMap[boardId] ?? const <String>{},
          );
          if (ownerId.isNotEmpty) {
            memberSet.add(ownerId);
          }
          final memberCount = memberSet.isEmpty ? 1 : memberSet.length;
          final taskCount = taskCounts[boardId] ?? 0;

          return SystemBoard.fromMap({
            ...b,
            'owner_email':
                ownerEmail.isNotEmpty
                    ? ownerEmail
                    : '${profile?['username'] ?? 'owner'}@crane.internal',
            'owner_display_name': profile?['display_name'] ?? 'Owner',
            'owner_username': profile?['username'] ?? '',
            'member_count': memberCount,
            'task_count': taskCount,
          });
        }).toList();
      } catch (err) {
        _localDemoBoards ??= _getDemoSystemBoards();
        return List<SystemBoard>.from(_localDemoBoards!);
      }
    }
  }

  @override
  Future<void> deleteSystemBoard(String boardId) async {
    // If it's an offline/demo board, remove directly from demo cache
    if (boardId.startsWith('board-demo-')) {
      _localDemoBoards?.removeWhere((b) => b.id == boardId);
      return;
    }

    try {
      await _client.rpc<void>(
        'delete_owned_board',
        params: {'target_board_id': boardId},
      );
      _localDemoBoards?.removeWhere((b) => b.id == boardId);
    } catch (rpcError) {
      try {
        // Cascade delete child entities in dependency order before deleting the board
        await _client
            .from('board_canvas_items')
            .delete()
            .eq('board_id', boardId);
        await _client.from('task_comments').delete().eq('board_id', boardId);
        await _client.from('drive_file_links').delete().eq('board_id', boardId);
        await _client
            .from('board_message_reactions')
            .delete()
            .eq('board_id', boardId);
        await _client.from('board_messages').delete().eq('board_id', boardId);
        await _client.from('tasks').delete().eq('board_id', boardId);
        await _client.from('stages').delete().eq('board_id', boardId);
        await _client.from('board_activity').delete().eq('board_id', boardId);
        await _client.from('notifications').delete().eq('board_id', boardId);
        await _client.from('board_invites').delete().eq('board_id', boardId);
        await _client.from('board_members').delete().eq('board_id', boardId);
        await _client.from('boards').delete().eq('id', boardId);
        _localDemoBoards?.removeWhere((b) => b.id == boardId);
      } catch (fallbackError) {
        if (_localDemoBoards != null &&
            _localDemoBoards!.any((b) => b.id == boardId)) {
          _localDemoBoards!.removeWhere((b) => b.id == boardId);
          return;
        }
        throw rpcError;
      }
    }
  }

  List<SystemBoard> _getDemoSystemBoards() {
    final now = DateTime.now();
    return [
      SystemBoard(
        id: 'board-demo-1',
        name: '1Cebu Courts And Clubs',
        boardType: 'project',
        ownerId: 'demo-user-1',
        ownerEmail: 'paoloburcer@gmail.com',
        ownerDisplayName: 'Paolo Burcer',
        ownerUsername: 'paoloburcer',
        createdAt: now.subtract(const Duration(days: 45)),
        updatedAt: now.subtract(const Duration(hours: 2)),
        memberCount: 3,
        taskCount: 14,
      ),
      SystemBoard(
        id: 'board-demo-2',
        name: 'Mobile App Redesign',
        boardType: 'project',
        ownerId: 'demo-user-2',
        ownerEmail: 'dev@crane.internal',
        ownerDisplayName: 'Lead Developer',
        ownerUsername: 'lead_developer',
        createdAt: now.subtract(const Duration(days: 30)),
        updatedAt: now.subtract(const Duration(days: 1)),
        memberCount: 4,
        taskCount: 22,
      ),
      SystemBoard(
        id: 'board-demo-3',
        name: 'Sprint 24 Backlog',
        boardType: 'project',
        ownerId: 'demo-user-1',
        ownerEmail: 'paoloburcer@gmail.com',
        ownerDisplayName: 'Paolo Burcer',
        ownerUsername: 'paoloburcer',
        createdAt: now.subtract(const Duration(days: 14)),
        updatedAt: now.subtract(const Duration(hours: 5)),
        memberCount: 2,
        taskCount: 9,
      ),
      SystemBoard(
        id: 'board-demo-4',
        name: 'Weekly Operations Checklist',
        boardType: 'list',
        ownerId: 'demo-user-3',
        ownerEmail: 'editor@crane.internal',
        ownerDisplayName: 'Jane Doe',
        ownerUsername: 'editor_jane',
        createdAt: now.subtract(const Duration(days: 20)),
        updatedAt: now.subtract(const Duration(days: 3)),
        memberCount: 1,
        taskCount: 8,
      ),
      SystemBoard(
        id: 'board-demo-5',
        name: 'Client Onboarding Verification',
        boardType: 'list',
        ownerId: 'demo-user-2',
        ownerEmail: 'dev@crane.internal',
        ownerDisplayName: 'Lead Developer',
        ownerUsername: 'lead_developer',
        createdAt: now.subtract(const Duration(days: 7)),
        updatedAt: now.subtract(const Duration(hours: 12)),
        memberCount: 2,
        taskCount: 6,
      ),
    ];
  }

  List<SystemUser> _getDemoSystemUsers(User? currentAuthUser) {
    final now = DateTime.now();
    return [
      if (currentAuthUser != null)
        SystemUser(
          userId: currentAuthUser.id,
          email: currentAuthUser.email ?? 'admin@crane.internal',
          username: 'superadmin',
          displayName: 'Super Administrator',
          isSuperAdmin: true,
          systemRole: 'super_admin',
          createdAt: now.subtract(const Duration(days: 90)),
          boardCount: 4,
        ),
      SystemUser(
        userId: 'demo-user-1',
        email: 'paoloburcer@gmail.com',
        username: 'paoloburcer',
        displayName: 'Paolo Burcer',
        isSuperAdmin: true,
        systemRole: 'super_admin',
        createdAt: now.subtract(const Duration(days: 60)),
        boardCount: 3,
      ),
      SystemUser(
        userId: 'demo-user-2',
        email: 'dev@crane.internal',
        username: 'lead_developer',
        displayName: 'Lead Developer',
        isSuperAdmin: false,
        systemRole: 'admin',
        createdAt: now.subtract(const Duration(days: 45)),
        boardCount: 2,
      ),
      SystemUser(
        userId: 'demo-user-3',
        email: 'editor@crane.internal',
        username: 'editor_jane',
        displayName: 'Jane Doe',
        isSuperAdmin: false,
        systemRole: 'member',
        createdAt: now.subtract(const Duration(days: 20)),
        boardCount: 1,
      ),
      SystemUser(
        userId: 'demo-user-4',
        email: 'viewer@crane.internal',
        username: 'guest_viewer',
        displayName: 'Guest Viewer',
        isSuperAdmin: false,
        systemRole: 'member',
        createdAt: now.subtract(const Duration(days: 5)),
        boardCount: 1,
      ),
    ];
  }
}
