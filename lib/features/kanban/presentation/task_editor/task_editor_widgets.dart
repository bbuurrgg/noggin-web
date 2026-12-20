import 'package:flutter/material.dart';

import '../attachments/attachment_image.dart';
import '../attachments/image_drop_zone.dart';
import '../task_details/task_details_widgets.dart' show TaskOutlineLabel;

class TaskAttachmentsEditor extends StatelessWidget {
  const TaskAttachmentsEditor({
    super.key,
    required this.urls,
    required this.canEdit,
    required this.uploading,
    required this.onUpload,
    required this.onRemove,
  });

  final List<String> urls;
  final bool canEdit;
  final bool uploading;
  final VoidCallback onUpload;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Images',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (canEdit)
                  TextButton.icon(
                    onPressed: uploading ? null : onUpload,
                    icon:
                        uploading
                            ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(Icons.upload_file_rounded),
                    label: const Text('Upload'),
                  ),
              ],
            ),
            if (urls.isEmpty)
              Text(
                emptyImagesHint(canEdit: canEdit),
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children:
                    urls
                        .map(
                          (url) => _AttachmentPreview(
                            url: url,
                            canRemove: canEdit,
                            onRemove: () => onRemove(url),
                          ),
                        )
                        .toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class TaskEditorSection extends StatelessWidget {
  const TaskEditorSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _AttachmentPreview extends StatelessWidget {
  const _AttachmentPreview({
    required this.url,
    required this.canRemove,
    required this.onRemove,
  });

  final String url;
  final bool canRemove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Tooltip(
          message: 'Open image',
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _showAttachmentImage(context, url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: AttachmentImage(
                url: url,
                width: 96,
                height: 96,
                fit: BoxFit.cover,
                errorBuilder:
                    (context, error, stackTrace) => Container(
                      width: 96,
                      height: 96,
                      color: Theme.of(context).colorScheme.surface,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
              ),
            ),
          ),
        ),
        if (canRemove)
          Positioned(
            top: 4,
            right: 4,
            child: IconButton.filledTonal(
              tooltip: 'Remove image',
              iconSize: 16,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              padding: EdgeInsets.zero,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded),
            ),
          ),
      ],
    );
  }
}

void showAttachmentImage(BuildContext context, String url) =>
    _showAttachmentImage(context, url);

void _showAttachmentImage(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    builder:
        (context) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 5,
                  child: Center(
                    child: AttachmentImage(
                      url: url,
                      fit: BoxFit.contain,
                      errorBuilder:
                          (context, error, stackTrace) => const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white,
                            size: 48,
                          ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: IconButton.filledTonal(
                      tooltip: 'Close image',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
  );
}

class TaskInfoChip extends StatelessWidget {
  const TaskInfoChip({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TaskOutlineLabel(icon: icon, label: label);
  }
}

bool isCommandHelpRequest(String instruction) {
  final normalized = instruction.trim().toLowerCase();
  return normalized == '/commands' ||
      normalized == '/help' ||
      normalized == 'commands' ||
      normalized == 'help';
}

class MarkdownToolbarButton extends StatelessWidget {
  const MarkdownToolbarButton({
    super.key,
    required this.tooltip,
    this.label,
    this.icon,
    this.textStyle,
    required this.onPressed,
  });

  final String tooltip;
  final String? label;
  final IconData? icon;
  final TextStyle? textStyle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: Theme.of(
                context,
              ).colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child:
              icon != null
                  ? Icon(icon, size: 16)
                  : Text(
                    label!,
                    style: (textStyle ?? const TextStyle()).copyWith(
                      fontSize: 12,
                    ),
                  ),
        ),
      ),
    );
  }
}
