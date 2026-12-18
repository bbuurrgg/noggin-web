import '../kanban_task.dart';

/// The audit trail of a board and the signed-in user's notifications.
abstract interface class ActivityRepository {
  /// The latest 50 events of a board, newest first, without chat messages.
  Stream<List<KanbanActivityEvent>> watchBoardActivity(String boardId);

  Future<List<KanbanActivityEvent>> listBoardActivity({
    required String boardId,
    DateTime? before,
    int limit = 50,
  });

  /// Unread notifications of the signed-in user, newest first.
  Stream<List<KanbanNotification>> watchNotifications();

  /// Marks unread notifications as read, narrowed by any filter given.
  Future<void> markNotificationsRead({
    String? boardId,
    String? taskId,
    String? notificationType,
  });
}
