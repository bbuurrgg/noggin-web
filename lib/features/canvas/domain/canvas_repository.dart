import 'board_canvas_item.dart';

abstract interface class CanvasRepository {
  Stream<List<BoardCanvasItem>> watchBoardCanvasItems(String boardId);

  Future<String> createBoardCanvasItem({
    required String boardId,
    required String itemType,
    String content = '',
    double x = 0,
    double y = 0,
    double width = 240,
    double height = 160,
    int zIndex = 0,
    Map<String, dynamic> style = const {},
    Map<String, dynamic> metadata = const {},
  });

  Future<void> updateBoardCanvasItem({
    required String itemId,
    String? content,
    double? x,
    double? y,
    double? width,
    double? height,
    int? zIndex,
    Map<String, dynamic>? style,
    Map<String, dynamic>? metadata,
  });

  Future<void> deleteBoardCanvasItem(String itemId);
}
