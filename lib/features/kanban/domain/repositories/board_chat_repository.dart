import '../kanban_task.dart';

/// The chat attached to each board.
abstract interface class BoardChatRepository {
  /// The latest 50 messages, oldest first.
  Stream<List<KanbanBoardMessage>> watchBoardMessages(String boardId);

  /// Older messages for paging back, oldest first.
  Future<List<KanbanBoardMessage>> listBoardMessages({
    required String boardId,
    DateTime? before,
    int limit = 50,
  });

  /// Sends a message. Passing [messageId] makes retries safe.
  Future<void> addBoardMessage({
    required String boardId,
    required String body,
    String? messageId,
    String? replyToMessageId,
  });

  Future<void> deleteBoardMessage(String messageId);

  Stream<List<KanbanMessageReaction>> watchBoardMessageReactions(
    String boardId,
  );

  /// Adds the reaction if the user has not made it yet, otherwise removes it.
  Future<void> toggleBoardMessageReaction({
    required String boardId,
    required String messageId,
    required String emoji,
  });
}
