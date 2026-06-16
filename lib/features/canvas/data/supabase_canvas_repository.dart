import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/board_canvas_item.dart';
import '../domain/canvas_repository.dart';

const _demoBoardId = 'default-board';

class SupabaseCanvasRepository implements CanvasRepository {
  SupabaseCanvasRepository(this._client);

  final SupabaseClient _client;

  void _ensureSignedIn() {
    if (_client.auth.currentUser == null) {
      throw StateError('Sign in before editing the canvas.');
    }
  }

  @override
  Stream<List<BoardCanvasItem>> watchBoardCanvasItems(String boardId) {
    if (boardId == _demoBoardId) {
      return Stream.value(const []);
    }

    return _withFreshRealtimeAuth(
      () => _client
          .from('board_canvas_items')
          .stream(primaryKey: ['id'])
          .eq('board_id', boardId)
          .order('z_index')
          .order('updated_at', ascending: false)
          .map((rows) => rows.map(_mapCanvasItem).toList()..sort(_sortCanvas)),
    );
  }

  @override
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
  }) async {
    final itemId = const Uuid().v4();
    _ensureSignedIn();
    await _client.from('board_canvas_items').insert({
      'id': itemId,
      'board_id': boardId,
      'item_type': BoardCanvasItemType.normalize(itemType),
      'content': content,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'z_index': zIndex,
      'style': style,
      'metadata': metadata,
    });
    return itemId;
  }

  @override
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
  }) {
    _ensureSignedIn();
    return _client
        .from('board_canvas_items')
        .update({
          if (content != null) 'content': content,
          if (x != null) 'x': x,
          if (y != null) 'y': y,
          if (width != null) 'width': width,
          if (height != null) 'height': height,
          if (zIndex != null) 'z_index': zIndex,
          if (style != null) 'style': style,
          if (metadata != null) 'metadata': metadata,
        })
        .eq('id', itemId);
  }

  @override
  Future<void> deleteBoardCanvasItem(String itemId) {
    _ensureSignedIn();
    return _client.from('board_canvas_items').delete().eq('id', itemId);
  }

  Stream<T> _withFreshRealtimeAuth<T>(
    Stream<T> Function() createStream,
  ) async* {
    await _ensureFreshRealtimeAuth();
    yield* createStream();
  }

  Future<void> _ensureFreshRealtimeAuth() async {
    var session = _client.auth.currentSession;
    if (session?.isExpired ?? false) {
      final response = await _client.auth.refreshSession();
      session = response.session ?? _client.auth.currentSession;
    }

    await _client.realtime.setAuth(session?.accessToken);
  }

  BoardCanvasItem _mapCanvasItem(Map<String, dynamic> row) {
    return BoardCanvasItem(
      id: row['id'] as String,
      boardId: row['board_id'] as String,
      itemType: BoardCanvasItemType.normalize(row['item_type'] as String?),
      content: row['content'] as String? ?? '',
      x: _doubleValue(row['x']),
      y: _doubleValue(row['y']),
      width: _doubleValue(row['width'], fallback: 240),
      height: _doubleValue(row['height'], fallback: 160),
      zIndex: row['z_index'] as int? ?? 0,
      style: _jsonMap(row['style']),
      metadata: _jsonMap(row['metadata']),
      createdBy: row['created_by'] as String?,
      updatedBy: row['updated_by'] as String?,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  int _sortCanvas(BoardCanvasItem a, BoardCanvasItem b) {
    final z = a.zIndex.compareTo(b.zIndex);
    if (z != 0) {
      return z;
    }
    return a.createdAt.compareTo(b.createdAt);
  }

  double _doubleValue(Object? value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }
    return fallback;
  }

  Map<String, dynamic> _jsonMap(Object? value) {
    if (value is Map) {
      return value.map((key, item) => MapEntry(key.toString(), item));
    }
    return const {};
  }
}
