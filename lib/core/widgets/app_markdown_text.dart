import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

class AppMarkdownText extends StatelessWidget {
  const AppMarkdownText({
    required this.data,
    this.style,
    this.selectable = true,
    this.shrinkWrap = true,
    super.key,
  });

  final String data;
  final TextStyle? style;
  final bool selectable;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    if (data.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final baseTextStyle =
        style ?? theme.textTheme.bodyMedium ?? const TextStyle();

    final markdownStyleSheet = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: baseTextStyle.copyWith(height: 1.5),
      pPadding: const EdgeInsets.symmetric(vertical: 2),
      h1: theme.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: baseTextStyle.color,
      ),
      h2: theme.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.bold,
        color: baseTextStyle.color,
      ),
      h3: theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: baseTextStyle.color,
      ),
      h4: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: baseTextStyle.color,
      ),
      h5: theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: baseTextStyle.color,
      ),
      h6: theme.textTheme.bodyLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: baseTextStyle.color,
      ),
      strong: baseTextStyle.copyWith(fontWeight: FontWeight.bold),
      em: baseTextStyle.copyWith(fontStyle: FontStyle.italic),
      del: baseTextStyle.copyWith(decoration: TextDecoration.lineThrough),
      code: TextStyle(
        fontFamily: 'monospace',
        fontSize: (baseTextStyle.fontSize ?? 14) * 0.9,
        backgroundColor: colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.6,
        ),
        color: colorScheme.primary,
        fontWeight: FontWeight.w600,
      ),
      codeblockPadding: const EdgeInsets.all(12),
      codeblockDecoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      blockquoteDecoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(4),
        border: Border(
          left: BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.8),
            width: 3.5,
          ),
        ),
      ),
      blockquotePadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      listBullet: baseTextStyle.copyWith(
        color: colorScheme.primary,
        fontWeight: FontWeight.bold,
      ),
      listBulletPadding: const EdgeInsets.only(right: 6),
      a: baseTextStyle.copyWith(
        color: colorScheme.primary,
        decoration: TextDecoration.underline,
        decorationColor: colorScheme.primary,
      ),
      tableBorder: TableBorder.all(
        color: colorScheme.outlineVariant,
        borderRadius: BorderRadius.circular(6),
      ),
      tableHead: baseTextStyle.copyWith(fontWeight: FontWeight.bold),
      tablePadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    );

    // Inside a SelectionArea, let the ancestor handle selection so a single
    // drag can span multiple paragraphs/list items. Per-block SelectableText
    // would otherwise trap the selection inside one paragraph.
    final insideSelectionArea = SelectionContainer.maybeOf(context) != null;

    return MarkdownBody(
      data: data,
      selectable: selectable && !insideSelectionArea,
      shrinkWrap: shrinkWrap,
      styleSheet: markdownStyleSheet,
      sizedImageBuilder: (config) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              config.uri.toString(),
              width: config.width,
              height: config.height,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Container(
                  height: config.height ?? 120,
                  width: config.width ?? double.infinity,
                  color: colorScheme.surfaceContainerHighest,
                  child: const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
              },
              errorBuilder:
                  (context, error, stackTrace) => Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          size: 18,
                          color: colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          config.alt ?? 'Image unavailable',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
            ),
          ),
        );
      },
      onTapLink: (text, href, title) async {
        if (href != null && href.isNotEmpty) {
          final uri = Uri.tryParse(href);
          if (uri != null) {
            await launchUrl(uri, webOnlyWindowName: '_blank');
          }
        }
      },
    );
  }
}
