import 'package:flutter/material.dart';

/// App-wide visual language: flat surfaces separated by hairline borders, a
/// neutral gray scale with a single blue accent, no ripples or shadows, and
/// compact type. Screens should take colors from [ColorScheme] and spacing
/// from these tokens instead of hard-coding them.
class AppTheme {
  static const accent = Color(0xFF2563EB);
  static const ink = Color(0xFF18181B);

  /// Status colours for badges and notices: something works or is active,
  /// or needs attention soon. Errors use [ColorScheme.error]. Both read on
  /// light and dark surfaces.
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706);

  /// Corner radius for cards, inputs, buttons and menus.
  static const double radius = 6.0;

  /// Corner radius for dialogs and sheets.
  static const double largeRadius = 10.0;

  static ThemeData light() => _build(_Palette.light);

  static ThemeData dark() => _build(_Palette.dark);

  static ThemeData _build(_Palette p) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: p.brightness,
    ).copyWith(
      primary: p.primary,
      onPrimary: p.onPrimary,
      surface: p.surface,
      onSurface: p.text,
      onSurfaceVariant: p.textMuted,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.subtle,
      surfaceContainer: p.subtle,
      surfaceContainerHigh: p.subtle,
      surfaceContainerHighest: p.subtle,
      outline: p.borderStrong,
      outlineVariant: p.border,
      // Tonal buttons and selected rows use neutral fills, not lavender.
      primaryContainer: p.subtle,
      onPrimaryContainer: p.text,
      secondaryContainer: p.subtle,
      onSecondaryContainer: p.text,
      surfaceTint: Colors.transparent,
      shadow: Colors.transparent,
      inverseSurface: p.inverse,
      onInverseSurface: p.onInverse,
      inversePrimary: const Color(0xFF93C5FD),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: colorScheme,
      fontFamily: 'Roboto',
    );
    final text = _textTheme(base.textTheme, p);

    final hairline = BorderSide(color: p.border);
    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final panelShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(largeRadius),
      side: hairline,
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
    final buttonText = text.labelLarge;

    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      scaffoldBackgroundColor: p.canvas,
      canvasColor: p.surface,
      dividerColor: p.border,
      splashFactory: NoSplash.splashFactory,
      highlightColor: p.pressed,
      hoverColor: p.hover,
      focusColor: p.hover,
      textTheme: text,
      iconTheme: IconThemeData(color: p.textMuted, size: 20),
      appBarTheme: AppBarTheme(
        backgroundColor: p.canvas,
        foregroundColor: p.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: text.titleMedium,
        shape: Border(bottom: hairline),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: hairline,
        ),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: panelShape,
        titleTextStyle: text.titleMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(largeRadius),
          ),
          side: hairline,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        elevation: 2,
        shadowColor: p.shadow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius + 2),
          side: hairline,
        ),
        textStyle: text.bodyMedium,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(p.surface),
          elevation: const WidgetStatePropertyAll(2),
          shadowColor: WidgetStatePropertyAll(p.shadow),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius + 2),
              side: hairline,
            ),
          ),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(p.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius + 2),
              side: hairline,
            ),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          elevation: 0,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: controlShape,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.surface,
          foregroundColor: p.text,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: controlShape.copyWith(side: BorderSide(color: p.borderStrong)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: p.borderStrong),
          padding: buttonPadding,
          textStyle: buttonText,
          shape: controlShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.text,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: controlShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: p.textMuted,
          shape: controlShape,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStatePropertyAll(BorderSide(color: p.border)),
          shape: WidgetStatePropertyAll(controlShape),
          textStyle: WidgetStatePropertyAll(text.labelMedium),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? p.subtle : p.surface,
          ),
          foregroundColor: WidgetStatePropertyAll(p.text),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primary,
        foregroundColor: p.onPrimary,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(largeRadius),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.surface,
        selectedColor: p.subtle,
        side: hairline,
        shape: controlShape,
        labelStyle: text.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: p.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        hintStyle: text.bodyMedium?.copyWith(color: p.textFaint),
        labelStyle: text.bodyMedium?.copyWith(color: p.textMuted),
        border: inputBorder(p.border),
        enabledBorder: inputBorder(p.border),
        focusedBorder: inputBorder(p.primaryAccent, 1.5),
        errorBorder: inputBorder(colorScheme.error),
        focusedErrorBorder: inputBorder(colorScheme.error, 1.5),
        disabledBorder: inputBorder(p.border),
      ),
      listTileTheme: ListTileThemeData(
        dense: true,
        iconColor: p.textMuted,
        shape: controlShape,
        titleTextStyle: text.bodyMedium?.copyWith(color: p.text),
        subtitleTextStyle: text.bodySmall,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.subtle,
        height: 64,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: p.canvas,
        elevation: 0,
        indicatorColor: p.subtle,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.text,
        unselectedLabelColor: p.textMuted,
        labelStyle: text.labelLarge,
        unselectedLabelStyle: text.labelLarge,
        indicatorColor: p.text,
        dividerColor: p.border,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: p.inverse,
        contentTextStyle: text.bodyMedium?.copyWith(color: p.onInverse),
        shape: controlShape,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: p.inverse,
          borderRadius: BorderRadius.circular(radius - 2),
        ),
        textStyle: text.labelSmall?.copyWith(color: p.onInverse),
        waitDuration: const Duration(milliseconds: 400),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primaryAccent,
        linearTrackColor: p.subtle,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: p.borderStrong, width: 1.5),
      ),
    );
  }

  /// Smaller, calmer type than Material's defaults; headings use weight 600.
  static TextTheme _textTheme(TextTheme base, _Palette p) {
    TextStyle? style(TextStyle? s, double size, FontWeight weight, Color c) =>
        s?.copyWith(
          fontSize: size,
          fontWeight: weight,
          color: c,
          letterSpacing: 0,
          height: 1.4,
        );

    return base.copyWith(
      headlineLarge: style(base.headlineLarge, 26, FontWeight.w600, p.text),
      headlineMedium: style(base.headlineMedium, 22, FontWeight.w600, p.text),
      headlineSmall: style(base.headlineSmall, 19, FontWeight.w600, p.text),
      titleLarge: style(base.titleLarge, 17, FontWeight.w600, p.text),
      titleMedium: style(base.titleMedium, 15, FontWeight.w600, p.text),
      titleSmall: style(base.titleSmall, 13.5, FontWeight.w600, p.text),
      bodyLarge: style(base.bodyLarge, 15, FontWeight.w400, p.text),
      bodyMedium: style(base.bodyMedium, 13.5, FontWeight.w400, p.text),
      bodySmall: style(base.bodySmall, 12.5, FontWeight.w400, p.textMuted),
      labelLarge: style(base.labelLarge, 13.5, FontWeight.w500, p.text),
      labelMedium: style(base.labelMedium, 12.5, FontWeight.w500, p.text),
      labelSmall: style(base.labelSmall, 11.5, FontWeight.w500, p.textMuted),
    );
  }
}

/// Neutral gray scale per brightness; one accent ([primaryAccent]) for focus,
/// links and progress.
class _Palette {
  const _Palette({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.subtle,
    required this.hover,
    required this.pressed,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.primary,
    required this.onPrimary,
    required this.primaryAccent,
    required this.inverse,
    required this.onInverse,
    required this.shadow,
  });

  final Brightness brightness;
  final Color canvas;
  final Color surface;
  final Color subtle;
  final Color hover;
  final Color pressed;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color primary;
  final Color onPrimary;
  final Color primaryAccent;
  final Color inverse;
  final Color onInverse;
  final Color shadow;

  static const light = _Palette(
    brightness: Brightness.light,
    canvas: Color(0xFFFAFAFA),
    surface: Color(0xFFFFFFFF),
    subtle: Color(0xFFF4F4F5),
    hover: Color(0x0A18181B),
    pressed: Color(0x1418181B),
    border: Color(0xFFE4E4E7),
    borderStrong: Color(0xFFD4D4D8),
    text: Color(0xFF18181B),
    textMuted: Color(0xFF71717A),
    textFaint: Color(0xFFA1A1AA),
    primary: Color(0xFF18181B),
    onPrimary: Color(0xFFFFFFFF),
    primaryAccent: AppTheme.accent,
    inverse: Color(0xFF18181B),
    onInverse: Color(0xFFFAFAFA),
    shadow: Color(0x1A000000),
  );

  static const dark = _Palette(
    brightness: Brightness.dark,
    canvas: Color(0xFF0F0F11),
    surface: Color(0xFF18181B),
    subtle: Color(0xFF232327),
    hover: Color(0x0FFFFFFF),
    pressed: Color(0x1AFFFFFF),
    border: Color(0xFF2A2A2F),
    borderStrong: Color(0xFF3A3A40),
    text: Color(0xFFF4F4F5),
    textMuted: Color(0xFFA1A1AA),
    textFaint: Color(0xFF71717A),
    primary: Color(0xFFF4F4F5),
    onPrimary: Color(0xFF18181B),
    primaryAccent: Color(0xFF60A5FA),
    // Toasts and tooltips stay dark in both modes so white content reads.
    inverse: Color(0xFF3F3F46),
    onInverse: Color(0xFFFAFAFA),
    shadow: Color(0x66000000),
  );
}
