import 'package:material_ui/material_ui.dart';

import '../base/ui_scope.dart';
import 'desktop_components.dart';
import 'desktop_theme.dart';

/// Installs ZARVAN's desktop components and theme around an app's home page.
class ZarvanDesktopApp extends StatelessWidget {
  /// Creates an app using the ZARVAN desktop theme by default.
  const ZarvanDesktopApp({
    super.key,
    required this.home,
    this.title = 'ZARVAN',
    this.theme = ZarvanDesktopThemeData.dark,
    this.lightTheme = ZarvanDesktopThemeData.light,
    this.themeMode = ThemeMode.system,
  });

  /// The root page displayed by the app.
  final Widget home;

  /// The title used by the native app window.
  final String title;

  /// The dark theme, also used as the default theme.
  final ZarvanDesktopThemeData theme;

  /// The light theme used when [themeMode] selects light appearance.
  final ZarvanDesktopThemeData lightTheme;

  /// Selects the active brightness, including following the operating system.
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: title,
    debugShowCheckedModeBanner: false,
    theme: lightTheme.toThemeData(),
    darkTheme: theme.toThemeData(),
    themeMode: themeMode,
    builder: (context, child) => ZarvanUiScope(
      components: const ZarvanDesktopComponents(),
      child: child ?? const SizedBox.shrink(),
    ),
    home: home,
  );
}
