part of 'project_canvas_view.dart';

class _PositionedCanvasItem extends StatelessWidget {
  const _PositionedCanvasItem({
    required this.item,
    required this.canEdit,
    required this.localPosition,
    required this.localSize,
    required this.onMoveStart,
    required this.onMoveDelta,
    required this.onMoveEnd,
    required this.isEditing,
    required this.textController,
    required this.textFocusNode,
    required this.onCommitText,
    required this.onTextChanged,
    required this.onEdit,
    required this.onDelete,
    required this.onBringForward,
    required this.onSendBackward,
    super.key,
  });

  final BoardCanvasItem item;
  final bool canEdit;
  final Offset? localPosition;
  final Size? localSize;
  final VoidCallback onMoveStart;
  final ValueChanged<Offset> onMoveDelta;
  final VoidCallback onMoveEnd;
  final bool isEditing;
  final TextEditingController? textController;
  final FocusNode? textFocusNode;
  final VoidCallback onCommitText;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;

  @override
  Widget build(BuildContext context) {
    final position = localPosition ?? Offset(item.x, item.y);
    final size = localSize ?? Size(item.width, item.height);
    return Positioned(
      left: position.dx,
      top: position.dy,
      width: size.width,
      height: size.height,
      child: GestureDetector(
        onPanStart: canEdit && !isEditing ? (_) => onMoveStart() : null,
        onPanUpdate:
            canEdit && !isEditing
                ? (details) => onMoveDelta(details.delta)
                : null,
        onPanEnd: canEdit && !isEditing ? (_) => onMoveEnd() : null,
        onPanCancel: canEdit && !isEditing ? onMoveEnd : null,
        onDoubleTap: canEdit ? onEdit : null,
        child: _CanvasItemCard(
          item: item,
          canEdit: canEdit,
          isEditing: isEditing,
          textController: textController,
          textFocusNode: textFocusNode,
          onCommitText: onCommitText,
          onTextChanged: onTextChanged,
          onEdit: onEdit,
          onDelete: onDelete,
          onBringForward: onBringForward,
          onSendBackward: onSendBackward,
        ),
      ),
    );
  }
}

class _CanvasItemCard extends StatelessWidget {
  const _CanvasItemCard({
    required this.item,
    required this.canEdit,
    required this.isEditing,
    required this.textController,
    required this.textFocusNode,
    required this.onCommitText,
    required this.onTextChanged,
    required this.onEdit,
    required this.onDelete,
    required this.onBringForward,
    required this.onSendBackward,
  });

  final BoardCanvasItem item;
  final bool canEdit;
  final bool isEditing;
  final TextEditingController? textController;
  final FocusNode? textFocusNode;
  final VoidCallback onCommitText;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;

  @override
  Widget build(BuildContext context) {
    final colorValue = item.style['colorValue'];
    final isText = item.itemType == BoardCanvasItemType.text;
    if (isText) {
      return _CanvasTextBox(
        item: item,
        canEdit: canEdit,
        isEditing: isEditing,
        controller: textController,
        focusNode: textFocusNode,
        textColor: colorValue is int ? Color(colorValue) : Colors.black87,
        onCommitText: onCommitText,
        onTextChanged: onTextChanged,
        onEdit: onEdit,
        onDelete: onDelete,
        onBringForward: onBringForward,
        onSendBackward: onSendBackward,
      );
    }

    final background =
        colorValue is int ? Color(colorValue) : _noteColors.first;

    return _CanvasNoteCard(
      item: item,
      canEdit: canEdit,
      isEditing: isEditing,
      controller: textController,
      focusNode: textFocusNode,
      background: background,
      onCommitText: onCommitText,
      onTextChanged: onTextChanged,
      onEdit: onEdit,
      onDelete: onDelete,
      onBringForward: onBringForward,
      onSendBackward: onSendBackward,
    );
  }
}

class _CanvasItemActions extends StatelessWidget {
  const _CanvasItemActions({
    required this.onEdit,
    required this.onDelete,
    required this.onBringForward,
    required this.onSendBackward,
  });

  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        IconButton(
          tooltip: 'Edit',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.edit_rounded, size: 18),
          onPressed: onEdit,
        ),
        IconButton(
          tooltip: 'Send backward',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.vertical_align_bottom_rounded, size: 18),
          onPressed: onSendBackward,
        ),
        IconButton(
          tooltip: 'Bring forward',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.vertical_align_top_rounded, size: 18),
          onPressed: onBringForward,
        ),
        IconButton(
          tooltip: 'Delete',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          onPressed: onDelete,
        ),
      ],
    );
  }
}

class _CanvasCompactActions extends StatelessWidget {
  const _CanvasCompactActions({
    required this.onEdit,
    required this.onDelete,
    required this.onBringForward,
    required this.onSendBackward,
  });

  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.85),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CompactActionButton(
            tooltip: 'Edit',
            icon: Icons.edit_rounded,
            onPressed: onEdit,
          ),
          _CompactActionButton(
            tooltip: 'Send backward',
            icon: Icons.vertical_align_bottom_rounded,
            onPressed: onSendBackward,
          ),
          _CompactActionButton(
            tooltip: 'Bring forward',
            icon: Icons.vertical_align_top_rounded,
            onPressed: onBringForward,
          ),
          _CompactActionButton(
            tooltip: 'Delete',
            icon: Icons.delete_outline_rounded,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onPressed,
        radius: 14,
        child: SizedBox.square(dimension: 26, child: Icon(icon, size: 16)),
      ),
    );
  }
}
