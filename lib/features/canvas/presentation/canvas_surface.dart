part of 'project_canvas_view.dart';

class _CanvasSurface extends StatelessWidget {
  const _CanvasSurface({
    required this.items,
    required this.tool,
    required this.canEdit,
    required this.colorScheme,
    required this.transformationController,
    required this.activeStroke,
    required this.pendingStrokes,
    required this.erasingDrawingIds,
    required this.activeColor,
    required this.draggingItemId,
    required this.editingItemId,
    required this.localPositions,
    required this.localSizes,
    required this.sizeForTextContent,
    required this.controllerForItem,
    required this.focusNodeForItem,
    required this.onCreateItem,
    required this.onStartStroke,
    required this.onUpdateStroke,
    required this.onSaveStroke,
    required this.onEraseDrawingAt,
    required this.onMoveStart,
    required this.onMoveDelta,
    required this.onMoveEnd,
    required this.onCommitText,
    required this.onTextChanged,
    required this.onEdit,
    required this.onDelete,
    required this.onBringForward,
    required this.onSendBackward,
  });

  final List<BoardCanvasItem> items;
  final _CanvasTool tool;
  final bool canEdit;
  final ColorScheme colorScheme;
  final TransformationController transformationController;
  final List<Offset> activeStroke;
  final List<_PendingCanvasStroke> pendingStrokes;
  final Set<String> erasingDrawingIds;
  final Color activeColor;
  final String? draggingItemId;
  final String? editingItemId;
  final Map<String, Offset> localPositions;
  final Map<String, Size> localSizes;
  final Size Function(String text) sizeForTextContent;
  final TextEditingController Function(BoardCanvasItem item) controllerForItem;
  final FocusNode Function(BoardCanvasItem item) focusNodeForItem;
  final Future<void> Function(String itemType, {Offset? position}) onCreateItem;
  final ValueChanged<Offset> onStartStroke;
  final ValueChanged<Offset> onUpdateStroke;
  final VoidCallback onSaveStroke;
  final ValueChanged<Offset> onEraseDrawingAt;
  final ValueChanged<BoardCanvasItem> onMoveStart;
  final void Function(BoardCanvasItem item, Offset delta) onMoveDelta;
  final ValueChanged<BoardCanvasItem> onMoveEnd;
  final ValueChanged<BoardCanvasItem> onCommitText;
  final void Function(BoardCanvasItem item, String text) onTextChanged;
  final ValueChanged<BoardCanvasItem> onEdit;
  final ValueChanged<BoardCanvasItem> onDelete;
  final ValueChanged<BoardCanvasItem> onBringForward;
  final ValueChanged<BoardCanvasItem> onSendBackward;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: ClipRect(
        child: InteractiveViewer(
          transformationController: transformationController,
          constrained: false,
          panEnabled: tool != _CanvasTool.pen && tool != _CanvasTool.eraser,
          minScale: 0.35,
          maxScale: 2.4,
          boundaryMargin: const EdgeInsets.all(800),
          child: SizedBox(
            width: _canvasSize.width,
            height: _canvasSize.height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp:
                  canEdit && tool == _CanvasTool.note
                      ? (details) => onCreateItem(
                        BoardCanvasItemType.note,
                        position: details.localPosition,
                      )
                      : canEdit && tool == _CanvasTool.text
                      ? (details) => onCreateItem(
                        BoardCanvasItemType.text,
                        position: details.localPosition,
                      )
                      : null,
              onPanStart:
                  canEdit && tool == _CanvasTool.pen
                      ? (details) => onStartStroke(details.localPosition)
                      : canEdit && tool == _CanvasTool.eraser
                      ? (details) => onEraseDrawingAt(details.localPosition)
                      : null,
              onPanUpdate:
                  canEdit && tool == _CanvasTool.pen
                      ? (details) => onUpdateStroke(details.localPosition)
                      : canEdit && tool == _CanvasTool.eraser
                      ? (details) => onEraseDrawingAt(details.localPosition)
                      : null,
              onPanEnd:
                  canEdit && tool == _CanvasTool.pen
                      ? (_) => onSaveStroke()
                      : null,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CanvasPainter(
                        drawings: items.where(
                          (item) =>
                              item.itemType == BoardCanvasItemType.drawing &&
                              !erasingDrawingIds.contains(item.id),
                        ),
                        activeStroke: activeStroke,
                        pendingStrokes: pendingStrokes,
                        activeColor: activeColor,
                      ),
                    ),
                  ),
                  ...items
                      .where(
                        (item) => item.itemType != BoardCanvasItemType.drawing,
                      )
                      .map(_buildItem),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItem(BoardCanvasItem item) {
    return _PositionedCanvasItem(
      key: ValueKey(item.id),
      item: item,
      canEdit:
          canEdit &&
          tool == _CanvasTool.select &&
          (draggingItemId == null || draggingItemId == item.id),
      localPosition: localPositions[item.id],
      localSize:
          localSizes[item.id] ??
          (item.itemType == BoardCanvasItemType.text
              ? sizeForTextContent(item.content)
              : null),
      onMoveStart: () => onMoveStart(item),
      onMoveDelta: (delta) => onMoveDelta(item, delta),
      onMoveEnd: () => onMoveEnd(item),
      isEditing: editingItemId == item.id,
      textController: controllerForItem(item),
      textFocusNode: focusNodeForItem(item),
      onCommitText: () => onCommitText(item),
      onTextChanged: (text) => onTextChanged(item, text),
      onEdit: () => onEdit(item),
      onDelete: () => onDelete(item),
      onBringForward: () => onBringForward(item),
      onSendBackward: () => onSendBackward(item),
    );
  }
}
