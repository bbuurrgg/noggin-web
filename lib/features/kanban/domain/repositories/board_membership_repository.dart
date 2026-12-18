import '../kanban_task.dart';

/// Who can use a board: members, their roles, and invitations.
abstract interface class BoardMembershipRepository {
  Future<List<KanbanBoardMember>> listBoardMembers(String boardId);

  Future<List<KanbanBoardInvite>> listBoardInvites(String boardId);

  /// Invitations addressed to the signed-in user.
  Future<List<KanbanPendingBoardInvite>> listPendingInvites();

  Future<void> inviteBoardMember({
    required String boardId,
    required String email,
    required String role,
  });

  Future<void> removeBoardMember({
    required String boardId,
    required String userId,
  });

  Future<void> leaveBoard(String boardId);

  Future<void> cancelBoardInvite({
    required String boardId,
    required String inviteId,
  });

  /// Accepts an invitation and returns the board id.
  Future<String> acceptBoardInvite(String inviteId);

  Future<void> declineBoardInvite(String inviteId);

  Future<void> updateBoardMemberRole({
    required String boardId,
    required String userId,
    required String role,
  });
}
