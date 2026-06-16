import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/board_canvas_item.dart';
import '../domain/canvas_repository.dart';

class CanvasController extends StateNotifier<AsyncValue<void>> {
  CanvasController({
    required CanvasRepository repository,
    required String boardId,
    required void Function() invalidateItems,
  }) : _repository = repository,
       _boardId = boardId,
       _invalidateItems = invalidateItems,
       super(const AsyncData(null));

  final CanvasRepository _repository;
  final String _boardId;
  final void Function() _invalidateItems;

  Future<String> createNote({
    required double x,
    required double y,
    required double width,
    required double height,
    required int colorValue,
  }) {
    return _run(
      () => _repository.createBoardCanvasItem(
        boardId: _boardId,
        itemType: BoardCanvasItemType.note,
        content: '',
        x: x,
        y: y,
        width: width,
        height: height,
        style: {'colorValue': colorValue},
      ),
    );
  }

  Future<String> createText({
    required double x,
    required double y,
    required double width,
    required double height,
    required int colorValue,
  }) {
    return _run(
      () => _repository.createBoardCanvasItem(
        boardId: _boardId,
        itemType: BoardCanvasItemType.text,
        content: '',
        x: x,
        y: y,
        width: width,
        height: height,
        style: {'colorValue': colorValue},
      ),
    );
  }

  Future<String> createDrawing({
    required double width,
    required double height,
    required int zIndex,
    required int colorValue,
    required double strokeWidth,
    required List<Map<String, dynamic>> points,
  }) {
    return _run(
      () => _repository.createBoardCanvasItem(
        boardId: _boardId,
        itemType: BoardCanvasItemType.drawing,
        width: width,
        height: height,
        zIndex: zIndex,
        style: {'colorValue': colorValue, 'strokeWidth': strokeWidth},
        metadata: {'points': points},
      ),
    );
  }

  Future<void> commitEdit({
    required BoardCanvasItem item,
    required String content,
    double? width,
    double? height,
  }) {
    return _runVoid(
      () => _repository.updateBoardCanvasItem(
        itemId: item.id,
        content: content,
        width: width,
        height: height,
      ),
    );
  }

  Future<void> moveItem({
    required String itemId,
    required double x,
    required double y,
  }) {
    return _runVoid(
      () => _repository.updateBoardCanvasItem(itemId: itemId, x: x, y: y),
    );
  }

  Future<void> updateZIndex({required String itemId, required int zIndex}) {
    return _runVoid(
      () => _repository.updateBoardCanvasItem(itemId: itemId, zIndex: zIndex),
    );
  }

  Future<void> deleteItem(String itemId) {
    return _runVoid(() => _repository.deleteBoardCanvasItem(itemId));
  }

  Future<void> deleteItems(Iterable<String> itemIds) {
    return _runVoid(() async {
      for (final itemId in itemIds) {
        await _repository.deleteBoardCanvasItem(itemId);
      }
    });
  }

  Future<void> clearDrawings(List<BoardCanvasItem> items) {
    final drawingIds = items
        .where((item) => item.itemType == BoardCanvasItemType.drawing)
        .map((item) => item.id);
    return deleteItems(drawingIds);
  }

  Future<T> _run<T>(Future<T> Function() command) async {
    if (mounted) {
      state = const AsyncLoading();
    }
    try {
      final result = await command();
      if (mounted) {
        state = const AsyncData(null);
        _invalidateItems();
      }
      return result;
    } catch (error, stackTrace) {
      if (mounted) {
        state = AsyncError(error, stackTrace);
      }
      rethrow;
    }
  }

  Future<void> _runVoid(Future<void> Function() command) {
    return _run(command);
  }
}
