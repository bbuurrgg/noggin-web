import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/friendly_error_message.dart';
import '../data/canvas_providers.dart';
import '../domain/board_canvas_item.dart';

part 'canvas_item_layer.dart';
part 'canvas_note_item.dart';
part 'canvas_painter.dart';
part 'canvas_surface.dart';
part 'canvas_text_item.dart';
part 'canvas_toolbar.dart';

enum _CanvasTool { select, note, text, pen, eraser }

const _canvasSize = Size(2400, 1600);
const _textBoxMinSize = Size(88, 36);
const _textBoxMaxWidth = 520.0;
const _textBoxPadding = EdgeInsets.fromLTRB(8, 6, 42, 8);
const _noteColors = [
  Color(0xFFFFF2A8),
  Color(0xFFFFD6D6),
  Color(0xFFD7F8D1),
  Color(0xFFD9E7FF),
  Color(0xFFF0DDFF),
  Color(0xFF111827),
  Color(0xFFDC2626),
];

class ProjectCanvasView extends ConsumerStatefulWidget {
  const ProjectCanvasView({
    required this.boardId,
    required this.canEdit,
    this.viewSwitcher,
    super.key,
  });

  final String boardId;
  final bool canEdit;
  final Widget? viewSwitcher;

  @override
  ConsumerState<ProjectCanvasView> createState() => _ProjectCanvasViewState();
}

class _ProjectCanvasViewState extends ConsumerState<ProjectCanvasView> {
  final _transformationController = TransformationController();
  final Map<String, Offset> _localPositions = {};
  final Map<String, Size> _localSizes = {};
  _CanvasTool _tool = _CanvasTool.select;
  Color _selectedColor = _noteColors.first;
  List<Offset> _activeStroke = const [];
  final List<_PendingCanvasStroke> _pendingStrokes = [];
  final Set<String> _erasingDrawingIds = {};
  final Map<String, TextEditingController> _itemControllers = {};
  final Map<String, FocusNode> _itemFocusNodes = {};
  String? _draggingItemId;
  String? _editingItemId;

  @override
  void dispose() {
    _transformationController.dispose();
    for (final controller in _itemControllers.values) {
      controller.dispose();
    }
    for (final focusNode in _itemFocusNodes.values) {
      focusNode.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final itemsValue = ref.watch(boardCanvasItemsProvider(widget.boardId));
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        _CanvasToolbar(
          tool: _tool,
          selectedColor: _selectedColor,
          canEdit: widget.canEdit,
          viewSwitcher: widget.viewSwitcher,
          onToolChanged: (tool) => setState(() => _tool = tool),
          onColorChanged: (color) => setState(() => _selectedColor = color),
          onAddNote: () => _createTextItem(BoardCanvasItemType.note),
          onAddText: () => _createTextItem(BoardCanvasItemType.text),
          onClearDrawings: () => _clearDrawings(itemsValue.valueOrNull ?? []),
        ),
        Expanded(
          child: itemsValue.when(
            data: (items) {
              final canvasItems = _uniqueItems(items);
              _reconcileLocalPositions(canvasItems);
              return _CanvasSurface(
                items: canvasItems,
                tool: _tool,
                canEdit: widget.canEdit,
                colorScheme: colorScheme,
                transformationController: _transformationController,
                activeStroke: _activeStroke,
                pendingStrokes: _pendingStrokes,
                erasingDrawingIds: _erasingDrawingIds,
                activeColor: _selectedColor,
                draggingItemId: _draggingItemId,
                editingItemId: _editingItemId,
                localPositions: _localPositions,
                localSizes: _localSizes,
                sizeForTextContent: _sizeForTextContent,
                controllerForItem: _controllerForTextItem,
                focusNodeForItem: _focusNodeForTextItem,
                onCreateItem: _createTextItem,
                onStartStroke:
                    (position) => setState(() => _activeStroke = [position]),
                onUpdateStroke:
                    (position) => setState(
                      () => _activeStroke = [..._activeStroke, position],
                    ),
                onSaveStroke: () => _saveActiveStroke(items),
                onEraseDrawingAt:
                    (position) => _eraseDrawingAt(position, canvasItems),
                onMoveStart: _beginItemDrag,
                onMoveDelta: _moveItemBy,
                onMoveEnd: _endItemDrag,
                onCommitText: _commitInlineTextEdit,
                onTextChanged: _resizeInlineTextItem,
                onEdit: _editItem,
                onDelete: _deleteItem,
                onBringForward: (item) => _bringItemForward(item, canvasItems),
                onSendBackward: (item) => _sendItemBackward(item, canvasItems),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error:
                (error, _) => Center(
                  child: Text(
                    friendlyErrorMessage(
                      error,
                      fallback: 'Could not load canvas.',
                    ),
                  ),
                ),
          ),
        ),
      ],
    );
  }

  Future<void> _createTextItem(String itemType, {Offset? position}) async {
    if (!widget.canEdit) {
      return;
    }

    if (itemType == BoardCanvasItemType.note) {
      await _createInlineNoteItem(position: position);
      return;
    }

    if (itemType == BoardCanvasItemType.text) {
      await _createInlineTextItem(position: position);
      return;
    }
  }

  Future<void> _createInlineNoteItem({Offset? position}) async {
    final itemPosition = position ?? const Offset(260, 180);
    try {
      final itemId = await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .createNote(
            x: itemPosition.dx.clamp(0, _canvasSize.width - 260).toDouble(),
            y: itemPosition.dy.clamp(0, _canvasSize.height - 180).toDouble(),
            width: 260,
            height: 180,
            colorValue: _selectedColor.toARGB32(),
          );
      final controller = _controllerForTextItemId(itemId);
      controller.clear();
      _editingItemId = itemId;
      if (!mounted) {
        return;
      }
      setState(() => _tool = _CanvasTool.select);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _editingItemId != itemId) {
          return;
        }
        _focusNodeForTextItemId(itemId).requestFocus();
      });
    } catch (error) {
      _showError(error, 'Could not add that note.');
    }
  }

  Future<void> _createInlineTextItem({Offset? position}) async {
    final itemPosition = position ?? const Offset(260, 180);
    try {
      final itemId = await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .createText(
            x: itemPosition.dx.clamp(0, _canvasSize.width - 320).toDouble(),
            y: itemPosition.dy.clamp(0, _canvasSize.height - 96).toDouble(),
            width: 320,
            height: 96,
            colorValue:
                (_selectedColor == _noteColors.first
                        ? Colors.black87
                        : _selectedColor)
                    .toARGB32(),
          );
      final controller = _controllerForTextItemId(itemId);
      controller.clear();
      _editingItemId = itemId;
      _localSizes[itemId] = _sizeForTextContent('');
      if (!mounted) {
        return;
      }
      setState(() => _tool = _CanvasTool.select);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _editingItemId != itemId) {
          return;
        }
        _focusNodeForTextItemId(itemId).requestFocus();
      });
    } catch (error) {
      _showError(error, 'Could not add that text box.');
    }
  }

  List<BoardCanvasItem> _uniqueItems(List<BoardCanvasItem> items) {
    final byId = <String, BoardCanvasItem>{};
    for (final item in items) {
      final existing = byId[item.id];
      if (existing == null || item.updatedAt.isAfter(existing.updatedAt)) {
        byId[item.id] = item;
      }
    }
    return byId.values.toList()..sort(_sortCanvasItems);
  }

  int _sortCanvasItems(BoardCanvasItem a, BoardCanvasItem b) {
    final zIndex = a.zIndex.compareTo(b.zIndex);
    if (zIndex != 0) {
      return zIndex;
    }
    return a.createdAt.compareTo(b.createdAt);
  }

  Future<void> _saveActiveStroke(List<BoardCanvasItem> items) async {
    final points = _simplifyStrokePoints(_activeStroke);
    if (points.length < 2) {
      setState(() => _activeStroke = const []);
      return;
    }

    final pendingStroke = _PendingCanvasStroke(
      points: points,
      color: _selectedColor,
      strokeWidth: 4,
    );
    setState(() {
      _activeStroke = const [];
      _pendingStrokes.add(pendingStroke);
    });

    try {
      await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .createDrawing(
            width: _canvasSize.width,
            height: _canvasSize.height,
            zIndex:
                items.isEmpty
                    ? 0
                    : items
                            .map((item) => item.zIndex)
                            .reduce((a, b) => a > b ? a : b) +
                        1,
            colorValue: _selectedColor.toARGB32(),
            strokeWidth: 4,
            points:
                points
                    .map<Map<String, dynamic>>(
                      (point) => {'x': point.dx, 'y': point.dy},
                    )
                    .toList(),
          );
      Future<void>.delayed(const Duration(milliseconds: 450), () {
        if (!mounted) {
          return;
        }
        setState(() => _pendingStrokes.remove(pendingStroke));
      });
    } catch (error) {
      setState(() => _pendingStrokes.remove(pendingStroke));
      _showError(error, 'Could not save that drawing.');
    }
  }

  Future<void> _editItem(BoardCanvasItem item) async {
    if (item.itemType == BoardCanvasItemType.note ||
        item.itemType == BoardCanvasItemType.text) {
      _startInlineTextEdit(item);
    }
  }

  TextEditingController _controllerForTextItem(BoardCanvasItem item) {
    final controller = _controllerForTextItemId(item.id);
    if (_editingItemId != item.id && controller.text != item.content) {
      controller.text = item.content;
    }
    return controller;
  }

  TextEditingController _controllerForTextItemId(String itemId) {
    return _itemControllers.putIfAbsent(itemId, TextEditingController.new);
  }

  FocusNode _focusNodeForTextItem(BoardCanvasItem item) {
    return _focusNodeForTextItemId(item.id);
  }

  FocusNode _focusNodeForTextItemId(String itemId) {
    return _itemFocusNodes.putIfAbsent(itemId, FocusNode.new);
  }

  void _startInlineTextEdit(BoardCanvasItem item) {
    if (!widget.canEdit ||
        (item.itemType != BoardCanvasItemType.note &&
            item.itemType != BoardCanvasItemType.text)) {
      return;
    }

    final controller = _controllerForTextItem(item);
    controller.selection = TextSelection.collapsed(
      offset: controller.text.length,
    );
    setState(() => _editingItemId = item.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _editingItemId != item.id) {
        return;
      }
      _focusNodeForTextItem(item).requestFocus();
    });
  }

  Future<void> _commitInlineTextEdit(BoardCanvasItem item) async {
    if (_editingItemId != item.id ||
        (item.itemType != BoardCanvasItemType.note &&
            item.itemType != BoardCanvasItemType.text)) {
      return;
    }

    final controller = _controllerForTextItem(item);
    final text = controller.text.trimRight();
    final size =
        item.itemType == BoardCanvasItemType.text
            ? _localSizes[item.id] ?? _sizeForTextContent(text)
            : Size(item.width, item.height);
    setState(() => _editingItemId = null);

    if (text == item.content &&
        (item.itemType != BoardCanvasItemType.text ||
            _sizesAreClose(size, Size(item.width, item.height)))) {
      return;
    }

    try {
      await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .commitEdit(
            item: item,
            content: text,
            width:
                item.itemType == BoardCanvasItemType.text ? size.width : null,
            height:
                item.itemType == BoardCanvasItemType.text ? size.height : null,
          );
    } catch (error) {
      _showError(error, 'Could not update that canvas item.');
    }
  }

  void _resizeInlineTextItem(BoardCanvasItem item, String text) {
    if (_editingItemId != item.id ||
        item.itemType != BoardCanvasItemType.text) {
      return;
    }

    final size = _sizeForTextContent(text);
    final currentSize = _localSizes[item.id] ?? Size(item.width, item.height);
    if (_sizesAreClose(size, currentSize)) {
      return;
    }

    setState(() => _localSizes[item.id] = size);
  }

  Size _sizeForTextContent(String text) {
    final textStyle = Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500, height: 1.2);
    final painter = TextPainter(
      text: TextSpan(text: text.isEmpty ? 'Text' : text, style: textStyle),
      maxLines: null,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: _textBoxMaxWidth - _textBoxPadding.horizontal);

    return Size(
      (painter.width + _textBoxPadding.horizontal).clamp(
        _textBoxMinSize.width,
        _textBoxMaxWidth,
      ),
      (painter.height + _textBoxPadding.vertical).clamp(
        _textBoxMinSize.height,
        _canvasSize.height,
      ),
    );
  }

  void _beginItemDrag(BoardCanvasItem item) {
    if (!widget.canEdit ||
        _tool != _CanvasTool.select ||
        (_draggingItemId != null && _draggingItemId != item.id)) {
      return;
    }

    setState(() {
      _draggingItemId = item.id;
      _localPositions[item.id] =
          _localPositions[item.id] ?? Offset(item.x, item.y);
    });
  }

  void _moveItemBy(BoardCanvasItem item, Offset delta) {
    if (_draggingItemId != item.id) {
      return;
    }

    final currentPosition = _localPositions[item.id] ?? Offset(item.x, item.y);
    setState(() {
      _localPositions[item.id] = _clampItemPosition(
        item,
        currentPosition + delta,
      );
    });
  }

  Future<void> _endItemDrag(BoardCanvasItem item) async {
    if (_draggingItemId != item.id) {
      return;
    }

    final finalPosition = _clampItemPosition(
      item,
      _localPositions[item.id] ?? Offset(item.x, item.y),
    );
    setState(() {
      _draggingItemId = null;
      _localPositions[item.id] = finalPosition;
    });

    final saved = await _updateItemPosition(item, finalPosition);

    if (!mounted || saved || _draggingItemId == item.id) {
      return;
    }
    setState(() => _localPositions.remove(item.id));
  }

  void _reconcileLocalPositions(List<BoardCanvasItem> items) {
    final itemIds = items.map((item) => item.id).toSet();
    _localPositions.removeWhere((itemId, _) => !itemIds.contains(itemId));
    _localSizes.removeWhere((itemId, _) => !itemIds.contains(itemId));
    _itemControllers.removeWhere((itemId, controller) {
      if (itemIds.contains(itemId)) {
        return false;
      }
      controller.dispose();
      return true;
    });
    _itemFocusNodes.removeWhere((itemId, focusNode) {
      if (itemIds.contains(itemId)) {
        return false;
      }
      focusNode.dispose();
      return true;
    });

    for (final item in items) {
      if (_draggingItemId == item.id) {
        continue;
      }

      final localPosition = _localPositions[item.id];
      if (localPosition == null) {
        continue;
      }

      final remotePosition = Offset(item.x, item.y);
      if (_positionsAreClose(localPosition, remotePosition)) {
        _localPositions.remove(item.id);
      }

      final localSize = _localSizes[item.id];
      if (localSize != null &&
          _sizesAreClose(localSize, Size(item.width, item.height))) {
        _localSizes.remove(item.id);
      }
    }
  }

  bool _positionsAreClose(Offset first, Offset second) {
    return (first.dx - second.dx).abs() < 0.5 &&
        (first.dy - second.dy).abs() < 0.5;
  }

  bool _sizesAreClose(Size first, Size second) {
    return (first.width - second.width).abs() < 0.5 &&
        (first.height - second.height).abs() < 0.5;
  }

  Offset _clampItemPosition(BoardCanvasItem item, Offset position) {
    return Offset(
      position.dx.clamp(0, _canvasSize.width - item.width).toDouble(),
      position.dy.clamp(0, _canvasSize.height - item.height).toDouble(),
    );
  }

  Future<void> _deleteItem(BoardCanvasItem item) async {
    try {
      await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .deleteItem(item.id);
    } catch (error) {
      _showError(error, 'Could not delete that canvas item.');
    }
  }

  Future<void> _eraseDrawingAt(
    Offset position,
    List<BoardCanvasItem> items,
  ) async {
    final drawing =
        items
            .where(
              (item) =>
                  item.itemType == BoardCanvasItemType.drawing &&
                  !_erasingDrawingIds.contains(item.id),
            )
            .where((item) => _strokeContainsPoint(item, position))
            .lastOrNull;
    if (drawing == null) {
      return;
    }

    setState(() => _erasingDrawingIds.add(drawing.id));
    try {
      await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .deleteItem(drawing.id);
    } catch (error) {
      setState(() => _erasingDrawingIds.remove(drawing.id));
      _showError(error, 'Could not erase that drawing.');
    }
  }

  Future<void> _clearDrawings(List<BoardCanvasItem> items) async {
    final drawingIds =
        items
            .where((item) => item.itemType == BoardCanvasItemType.drawing)
            .map((item) => item.id)
            .toList();
    if (drawingIds.isEmpty) {
      return;
    }

    setState(() => _erasingDrawingIds.addAll(drawingIds));
    try {
      await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .clearDrawings(items);
    } catch (error) {
      setState(() => _erasingDrawingIds.removeAll(drawingIds));
      _showError(error, 'Could not clear the drawings.');
    }
  }

  bool _strokeContainsPoint(BoardCanvasItem item, Offset position) {
    final points = _pointsFromMetadata(item.metadata['points']);
    if (points.length < 2) {
      return false;
    }

    const threshold = 20.0;
    final thresholdSquared = threshold * threshold;
    for (var i = 1; i < points.length; i++) {
      if (_distanceToSegmentSquared(position, points[i - 1], points[i]) <=
          thresholdSquared) {
        return true;
      }
    }
    return false;
  }

  double _distanceToSegmentSquared(Offset point, Offset start, Offset end) {
    final dx = end.dx - start.dx;
    final dy = end.dy - start.dy;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) {
      final pointDx = point.dx - start.dx;
      final pointDy = point.dy - start.dy;
      return pointDx * pointDx + pointDy * pointDy;
    }

    final t =
        (((point.dx - start.dx) * dx) + ((point.dy - start.dy) * dy)) /
        lengthSquared;
    final clampedT = t.clamp(0.0, 1.0);
    final closest = Offset(start.dx + clampedT * dx, start.dy + clampedT * dy);
    final closestDx = point.dx - closest.dx;
    final closestDy = point.dy - closest.dy;
    return closestDx * closestDx + closestDy * closestDy;
  }

  Future<void> _bringItemForward(
    BoardCanvasItem item,
    List<BoardCanvasItem> items,
  ) async {
    final nextZIndex =
        items
            .where(
              (canvasItem) =>
                  canvasItem.itemType != BoardCanvasItemType.drawing,
            )
            .map((canvasItem) => canvasItem.zIndex)
            .fold<int>(
              item.zIndex,
              (max, zIndex) => zIndex > max ? zIndex : max,
            ) +
        1;
    await _updateItemZIndex(item, nextZIndex);
  }

  Future<void> _sendItemBackward(
    BoardCanvasItem item,
    List<BoardCanvasItem> items,
  ) async {
    final nextZIndex =
        items
            .where(
              (canvasItem) =>
                  canvasItem.itemType != BoardCanvasItemType.drawing,
            )
            .map((canvasItem) => canvasItem.zIndex)
            .fold<int>(
              item.zIndex,
              (min, zIndex) => zIndex < min ? zIndex : min,
            ) -
        1;
    await _updateItemZIndex(item, nextZIndex);
  }

  Future<void> _updateItemZIndex(BoardCanvasItem item, int zIndex) async {
    try {
      await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .updateZIndex(itemId: item.id, zIndex: zIndex);
    } catch (error) {
      _showError(error, 'Could not reorder that canvas item.');
    }
  }

  Future<bool> _updateItemPosition(BoardCanvasItem item, Offset offset) async {
    try {
      await ref
          .read(canvasControllerProvider(widget.boardId).notifier)
          .moveItem(
            itemId: item.id,
            x: offset.dx.clamp(0, _canvasSize.width - item.width).toDouble(),
            y: offset.dy.clamp(0, _canvasSize.height - item.height).toDouble(),
          );
      return true;
    } catch (error) {
      _showError(error, 'Could not move that canvas item.');
      return false;
    }
  }

  void _showError(Object error, String fallback) {
    if (!mounted) {
      return;
    }

    final details = detailedErrorMessage(error, fallback: fallback);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(friendlyErrorMessage(error, fallback: fallback)),
        action:
            details == fallback
                ? null
                : SnackBarAction(
                  label: 'Details',
                  onPressed: () => _showErrorDetails(details),
                ),
      ),
    );
  }

  void _showErrorDetails(String details) {
    showDialog<void>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Canvas error'),
            content: SelectableText(details),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
    );
  }
}
