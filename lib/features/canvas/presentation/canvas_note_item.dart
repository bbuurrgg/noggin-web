part of 'project_canvas_view.dart';

class _CanvasNoteCard extends StatelessWidget {
  const _CanvasNoteCard({
    required this.item,
    required this.canEdit,
    required this.isEditing,
    required this.controller,
    required this.focusNode,
    required this.background,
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
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final Color background;
  final VoidCallback onCommitText;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child:
                    isEditing && controller != null && focusNode != null
                        ? TextField(
                          controller: controller,
                          focusNode: focusNode,
                          autofocus: true,
                          maxLines: null,
                          expands: true,
                          keyboardType: TextInputType.multiline,
                          textAlignVertical: TextAlignVertical.top,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: Colors.black87, height: 1.35),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: onTextChanged,
                          onTapOutside: (_) => onCommitText(),
                        )
                        : SingleChildScrollView(
                          child: Text(
                            item.content.isEmpty ? 'Empty' : item.content,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: Colors.black87, height: 1.35),
                          ),
                        ),
              ),
              if (canEdit)
                isEditing
                    ? Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        tooltip: 'Done',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        onPressed: onCommitText,
                      ),
                    )
                    : _CanvasItemActions(
                      onEdit: onEdit,
                      onDelete: onDelete,
                      onBringForward: onBringForward,
                      onSendBackward: onSendBackward,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
