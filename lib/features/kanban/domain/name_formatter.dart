import '../../../core/config/feature_flags.dart';

/// Normalises names of boards, stages and items before they are saved:
/// trims, collapses whitespace and, when enabled, applies sentence case.
class NameFormatter {
  const NameFormatter({
    this.sentenceCase = FeatureFlags.sentenceCaseFormattingEnabled,
  });

  final bool sentenceCase;

  String format(String value) {
    final normalized = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty || !sentenceCase) return normalized;
    return normalized.toLowerCase().replaceFirstMapped(
      RegExp('[a-z]'),
      (match) => match.group(0)!.toUpperCase(),
    );
  }
}
