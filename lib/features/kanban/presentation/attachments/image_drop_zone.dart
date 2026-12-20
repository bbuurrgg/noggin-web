import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'image_files.dart';

/// Whether files can be dragged in from outside the app here: the browser
/// and desktop. Phones attach through the picker only.
bool get imageDropSupported =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.linux;

/// The empty-state line for an Images section the person can add to.
String emptyImagesHint({required bool canEdit}) {
  if (!canEdit) return 'No images attached.';
  return imageDropSupported
      ? 'No images yet. Drop images here or choose a file.'
      : 'No images attached.';
}

/// Lets images be dragged onto [child] from the desktop or the browser.
/// Dropped files are checked with the same rules as picked ones; [onFiles]
/// gets both the accepted images and the refused files.
class ImageDropZone extends StatefulWidget {
  const ImageDropZone({
    super.key,
    required this.enabled,
    required this.onFiles,
    required this.child,
  });

  final bool enabled;
  final ValueChanged<ImageFileBatch> onFiles;
  final Widget child;

  @override
  State<ImageDropZone> createState() => _ImageDropZoneState();
}

class _ImageDropZoneState extends State<ImageDropZone> {
  bool _dragging = false;

  Future<void> _handleDrop(DropDoneDetails details) async {
    setState(() => _dragging = false);
    if (details.files.isEmpty) return;
    final batch = await readImageFiles(details.files);
    if (mounted && !batch.isEmpty) widget.onFiles(batch);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DropTarget(
      enable: widget.enabled,
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: _handleDrop,
      child: Stack(
        children: [
          widget.child,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey('image-drop-highlight'),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.08),
                    border: Border.all(color: colors.primary, width: 2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      'Drop images to attach',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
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
