part of 'project_canvas_view.dart';

class _CanvasTextBox extends StatelessWidget {
  const _CanvasTextBox({
    required this.item,
    required this.canEdit,
    required this.isEditing,
    required this.controller,
    required this.focusNode,
    required this.textColor,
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
  final Color textColor;
  final VoidCallback onCommitText;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onBringForward;
  final VoidCallback onSendBackward;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border.all(color: Colors.transparent),
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: _textBoxPadding.copyWith(right: 6),
          child: Stack(
            children: [
              Positioned.fill(
                child:
                    isEditing && controller != null && focusNode != null
                        ? TextField(
                          controller: controller,
                          focusNode: focusNode,
                          autofocus: true,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          textAlignVertical: TextAlignVertical.top,
                          style: Theme.of(
                            context,
                          ).textTheme.titleMedium?.copyWith(
                            color: textColor,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: onTextChanged,
                          onTapOutside: (_) => onCommitText(),
                        )
                        : Padding(
                          padding: EdgeInsets.only(right: canEdit ? 36 : 0),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Text(
                              item.content.isEmpty ? 'Text' : item.content,
                              style: Theme.of(
                                context,
                              ).textTheme.titleMedium?.copyWith(
                                color: textColor,
                                fontWeight: FontWeight.w500,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ),
              ),
              if (canEdit)
                Positioned(
                  top: 0,
                  right: 0,
                  child:
                      isEditing
                          ? DecoratedBox(
                            decoration: BoxDecoration(
                              color: colorScheme.surface.withValues(
                                alpha: 0.85,
                              ),
                              border: Border.all(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                            child: _CompactActionButton(
                              tooltip: 'Done',
                              icon: Icons.check_rounded,
                              onPressed: onCommitText,
                            ),
                          )
                          : _CanvasCompactActions(
                            onEdit: onEdit,
                            onDelete: onDelete,
                            onBringForward: onBringForward,
                            onSendBackward: onSendBackward,
                          ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
