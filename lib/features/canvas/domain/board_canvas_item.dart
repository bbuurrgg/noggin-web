class BoardCanvasItemType {
  const BoardCanvasItemType._();

  static const note = 'note';
  static const text = 'text';
  static const drawing = 'drawing';
  static const values = [note, text, drawing];

  static String normalize(String? value) {
    return values.contains(value) ? value! : note;
  }
}

class BoardCanvasItem {
  const BoardCanvasItem({
    required this.id,
    required this.boardId,
    required this.itemType,
    required this.content,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.zIndex,
    required this.style,
    required this.metadata,
    required this.createdAt,
    required this.updatedAt,
    this.createdBy,
    this.updatedBy,
  });

  final String id;
  final String boardId;
  final String itemType;
  final String content;
  final double x;
  final double y;
  final double width;
  final double height;
  final int zIndex;
  final Map<String, dynamic> style;
  final Map<String, dynamic> metadata;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? createdBy;
  final String? updatedBy;
}
