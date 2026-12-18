part of 'project_canvas_view.dart';

class _CanvasToolbar extends StatelessWidget {
  const _CanvasToolbar({
    required this.tool,
    required this.selectedColor,
    required this.canEdit,
    required this.onToolChanged,
    required this.onColorChanged,
    required this.onAddNote,
    required this.onAddText,
    required this.onClearDrawings,
    this.viewSwitcher,
  });

  final _CanvasTool tool;
  final Color selectedColor;
  final bool canEdit;
  final ValueChanged<_CanvasTool> onToolChanged;
  final ValueChanged<Color> onColorChanged;
  final VoidCallback onAddNote;
  final VoidCallback onAddText;
  final VoidCallback onClearDrawings;
  final Widget? viewSwitcher;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 58,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        children: [
          if (viewSwitcher != null) ...[
            viewSwitcher!,
            const SizedBox(width: 10),
          ],
          SegmentedButton<_CanvasTool>(
            segments: const [
              ButtonSegment(
                value: _CanvasTool.select,
                icon: Icon(Icons.near_me_rounded),
                tooltip: 'Select',
              ),
              ButtonSegment(
                value: _CanvasTool.note,
                icon: Icon(Icons.sticky_note_2_rounded),
                tooltip: 'Place note',
              ),
              ButtonSegment(
                value: _CanvasTool.text,
                icon: Icon(Icons.title_rounded),
                tooltip: 'Place text',
              ),
              ButtonSegment(
                value: _CanvasTool.pen,
                icon: Icon(Icons.draw_rounded),
                tooltip: 'Draw',
              ),
              ButtonSegment(
                value: _CanvasTool.eraser,
                icon: Icon(Icons.cleaning_services_rounded),
                tooltip: 'Erase drawing',
              ),
            ],
            selected: {tool},
            onSelectionChanged:
                canEdit ? (value) => onToolChanged(value.first) : null,
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: canEdit ? onAddNote : null,
            icon: const Icon(Icons.note_add_rounded),
            label: const Text('Note'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: canEdit ? onAddText : null,
            icon: const Icon(Icons.text_fields_rounded),
            label: const Text('Text'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: canEdit ? onClearDrawings : null,
            icon: const Icon(Icons.layers_clear_rounded),
            label: const Text('Clear drawings'),
          ),
          const SizedBox(width: 12),
          ..._noteColors.map(
            (color) => Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Tooltip(
                message: 'Canvas color',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: canEdit ? () => onColorChanged(color) : null,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color:
                            color == selectedColor
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                        width: color == selectedColor ? 3 : 1,
                      ),
                    ),
                    child: const SizedBox.square(dimension: 30),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
