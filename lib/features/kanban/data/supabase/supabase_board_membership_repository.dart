import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/kanban_task.dart';
import '../../domain/repositories/board_membership_repository.dart';
import 'kanban_row_mapper.dart';
import 'supabase_session.dart';

/// Membership changes go through database functions that check the caller's
/// role, so the rules are the same for every client.
class SupabaseBoardMembershipRepository implements BoardMembershipRepository {
  SupabaseBoardMembershipRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<KanbanBoardMember>> listBoardMembers(String boardId) async {
    await _client.ensureFreshRealtimeAuth();
    final rows = await _client.rpc<List<dynamic>>(
      'list_board_members',
      params: {'target_board_id': boardId},
    );
    return rows
        .cast<Map<String, dynamic>>()
        .map(KanbanRowMapper.boardMember)
        .toList();
  }

  @override
  Future<List<KanbanBoardInvite>> listBoardInvites(String boardId) async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_board_invites',
      params: {'target_board_id': boardId},
    );
    return rows
        .cast<Map<String, dynamic>>()
        .map(KanbanRowMapper.boardInvite)
        .toList();
  }

  @override
  Future<List<KanbanPendingBoardInvite>> listPendingInvites() async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_my_pending_board_invites',
    );
    return rows
        .cast<Map<String, dynamic>>()
        .map(KanbanRowMapper.pendingBoardInvite)
        .toList();
  }

  @override
  Future<void> inviteBoardMember({
    required String boardId,
    required String email,
    required String role,
  }) {
    return _client.rpc<void>(
      'invite_board_member_by_email',
      params: {
        'target_board_id': boardId,
        'target_email': email,
        'target_role': role,
      },
    );
  }

  @override
  Future<void> removeBoardMember({
    required String boardId,
    required String userId,
  }) {
    return _client.rpc<void>(
      'remove_board_member',
      params: {'target_board_id': boardId, 'target_user_id': userId},
    );
  }

  @override
  Future<void> leaveBoard(String boardId) {
    return _client.rpc<void>(
      'leave_board',
      params: {'target_board_id': boardId},
    );
  }

  @override
  Future<void> cancelBoardInvite({
    required String boardId,
    required String inviteId,
  }) {
    return _client.rpc<void>(
      'cancel_board_invite',
      params: {'target_board_id': boardId, 'target_invite_id': inviteId},
    );
  }

  @override
  Future<String> acceptBoardInvite(String inviteId) async {
    final rows = await _client.rpc<List<dynamic>>(
      'accept_board_invite',
      params: {'target_invite_id': inviteId},
    );
    final first = rows.cast<Map<String, dynamic>>().first;
    return (first['board_id'] ?? first['accepted_board_id']) as String;
  }

  @override
  Future<void> declineBoardInvite(String inviteId) {
    return _client.rpc<void>(
      'decline_board_invite',
      params: {'target_invite_id': inviteId},
    );
  }

  @override
  Future<void> updateBoardMemberRole({
    required String boardId,
    required String userId,
    required String role,
  }) {
    return _client.rpc<void>(
      'update_board_member_role',
      params: {
        'target_board_id': boardId,
        'target_user_id': userId,
        'target_role': role,
      },
    );
  }
}
