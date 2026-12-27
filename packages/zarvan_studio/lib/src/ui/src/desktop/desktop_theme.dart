import 'package:material_ui/material_ui.dart';

/// Color roles used by the default ZARVAN desktop renderer.
@immutable
class ZarvanDesktopPalette extends ThemeExtension<ZarvanDesktopPalette> {
  /// Creates a palette with explicit semantic desktop colors.
  const ZarvanDesktopPalette({
    required this.canvas,
    required this.panel,
    required this.elevated,
    required this.border,
    required this.accent,
    required this.accentHover,
    required this.info,
    required this.success,
    required this.warning,
    required this.danger,
  });

  /// The main window background.
  final Color canvas;

  /// A normal panel background.
  final Color panel;

  /// A raised surface background.
  final Color elevated;

  /// A separator or control border.
  final Color border;

  /// The primary ZARVAN accent.
  final Color accent;

  /// The accent used while a pointer hovers over a primary action.
  final Color accentHover;

  /// The informational status color.
  final Color info;

  /// The successful status color.
  final Color success;

  /// The warning status color.
  final Color warning;

  /// The destructive or failed status color.
  final Color danger;

  /// Resolves the palette attached to the closest Material theme.
  static ZarvanDesktopPalette of(BuildContext context) =>
      Theme.of(context).extension<ZarvanDesktopPalette>()!;

  @override
  ZarvanDesktopPalette copyWith({
    Color? canvas,
    Color? panel,
    Color? elevated,
    Color? border,
    Color? accent,
    Color? accentHover,
    Color? info,
    Color? success,
    Color? warning,
    Color? danger,
  }) => ZarvanDesktopPalette(
    canvas: canvas ?? this.canvas,
    panel: panel ?? this.panel,
    elevated: elevated ?? this.elevated,
    border: border ?? this.border,
    accent: accent ?? this.accent,
    accentHover: accentHover ?? this.accentHover,
    info: info ?? this.info,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    danger: danger ?? this.danger,
  );

  @override
  ZarvanDesktopPalette lerp(covariant ZarvanDesktopPalette? other, double t) {
    if (other == null) return this;
    return ZarvanDesktopPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      elevated: Color.lerp(elevated, other.elevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      info: Color.lerp(info, other.info, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

/// Complete theme configuration for a ZARVAN desktop app.
@immutable
class ZarvanDesktopThemeData {
  /// Creates a desktop theme from a brightness and its semantic palette.
  const ZarvanDesktopThemeData({
    required this.brightness,
    required this.palette,
  });

  /// The ZARVAN dark desktop theme used when no theme is specified.
  static const dark = ZarvanDesktopThemeData(
    brightness: Brightness.dark,
    palette: ZarvanDesktopPalette(
      canvas: Color(0xff181b22),
      panel: Color(0xff20252e),
      elevated: Color(0xff242a35),
      border: Color(0xff394150),
      accent: Color(0xff9b87ff),
      accentHover: Color(0xffb3a5ff),
      info: Color(0xff8cb8f5),
      success: Color(0xff34c16b),
      warning: Color(0xfff5a623),
      danger: Color(0xffe5484d),
    ),
  );

  /// A light companion palette for applications that follow system appearance.
  static const light = ZarvanDesktopThemeData(
    brightness: Brightness.light,
    palette: ZarvanDesktopPalette(
      canvas: Color(0xfff4f6fa),
      panel: Color(0xffffffff),
      elevated: Color(0xffe9eef6),
      border: Color(0xffcbd5e3),
      accent: Color(0xff9a6a0c),
      accentHover: Color(0xff7f5508),
      info: Color(0xff2768b2),
      success: Color(0xff28764e),
      warning: Color(0xff976400),
      danger: Color(0xffb3333d),
    ),
  );

  /// The Material brightness used to derive readable foreground colors.
  final Brightness brightness;

  /// Semantic ZARVAN colors used by desktop components.
  final ZarvanDesktopPalette palette;

  /// Builds the Flutter theme consumed by the desktop component renderer.
  ThemeData toThemeData() {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.accent,
      brightness: brightness,
      surface: palette.panel,
      primary: palette.accent,
      onPrimary: isDark ? const Color(0xff171321) : Colors.white,
      onSurface: isDark ? const Color(0xffe8eaf0) : null,
      onSurfaceVariant: isDark ? const Color(0xffaeb5c3) : null,
      surfaceContainerLow: palette.panel,
      surfaceContainer: palette.elevated,
      surfaceContainerHigh: palette.elevated,
      secondary: palette.info,
      error: palette.danger,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Inter',
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.canvas,
      dividerColor: palette.border,
      extensions: [palette],
      iconTheme: IconThemeData(size: 19, color: scheme.onSurfaceVariant),
      dividerTheme: DividerThemeData(color: palette.border, thickness: 1),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: palette.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.panel,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: palette.panel,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: palette.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? palette.canvas : palette.elevated,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: palette.accent, width: 1.5),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        selectedColor: scheme.onSurface,
        selectedTileColor: palette.accent.withValues(alpha: .14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      tooltipTheme: TooltipThemeData(
        textStyle: TextStyle(
          color: isDark ? const Color(0xff17131f) : const Color(0xfffbf9ff),
          fontSize: 14,
          height: 1.35,
          fontWeight: FontWeight.w700,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        constraints: const BoxConstraints(maxWidth: 320),
        waitDuration: const Duration(milliseconds: 350),
        showDuration: const Duration(seconds: 5),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xfff4f0ff) : const Color(0xff17131f),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isDark ? const Color(0xff7357d8) : const Color(0xffd0baff),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? .4 : .18),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.accent,
        selectionColor: palette.accent.withValues(alpha: .3),
        selectionHandleColor: palette.accent,
      ),
    );
  }
}
