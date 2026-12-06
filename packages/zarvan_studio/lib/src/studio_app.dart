import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

import 'prefs/shortcuts.dart';
import 'prefs/studio_preferences.dart';
import 'prefs/strings.dart';
import 'project/project_screen.dart';
import 'project/studio_desktop_windows.dart';
import 'project/studio_project.dart';
import 'tools/studio_home_screen.dart';

/// Root app for ZARVAN Studio.
///
/// Register host plugins from `studio_extensions.dart` before passing this
/// widget to [runApp]. The plugins are then available to every editor and
/// the in-Studio runtime preview.
class ZarvanStudioApp extends StatefulWidget {
  const ZarvanStudioApp({super.key, this.initialPath, this.initialProjectRoot});

  /// An optional project or `.zarvanasset` path to open on startup.
  final String? initialPath;

  /// Set internally by the desktop window bootstrap for a project window.
  final String? initialProjectRoot;

  @override
  State<ZarvanStudioApp> createState() => _ZarvanStudioAppState();
}

class _ZarvanStudioAppState extends State<ZarvanStudioApp> {
  late final Future<void> _localeReady;

  @override
  void initState() {
    super.initState();
    final prefs = studioPrefsFile();
    ShortcutMap.current = loadShortcuts(prefs);
    StudioPreferences.themeMode.value = StudioPreferences.readThemeMode(prefs);
    _localeReady = StudioStrings.useAsync(
      loadLocale(prefs),
      localesDir: studioLocalesDir(),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _localeReady,
    builder: (context, localeSnapshot) {
      if (localeSnapshot.connectionState != ConnectionState.done) {
        return const ColoredBox(
          color: Color(0xff11131a),
          child: SizedBox.expand(),
        );
      }
      return ValueListenableBuilder<ThemeMode>(
        valueListenable: StudioPreferences.themeMode,
        builder: (context, themeMode, _) => ZarvanDesktopApp(
          title: 'ZARVAN Studio',
          theme: const ZarvanDesktopThemeData(
            brightness: Brightness.dark,
            palette: ZarvanDesktopPalette(
              canvas: Color(0xff11131a),
              panel: Color(0xff191c26),
              elevated: Color(0xff222635),
              border: Color(0xff303548),
              accent: Color(0xff9d8cff),
              accentHover: Color(0xffb2a6ff),
              info: Color(0xff81f0c4),
              success: Color(0xff81f0c4),
              warning: Color(0xffffca7a),
              danger: Color(0xffff7986),
            ),
          ),
          lightTheme: ZarvanDesktopThemeData.light,
          themeMode: themeMode,
          home: Builder(
            builder: (context) => _StudioTooltipTheme(
              child: widget.initialProjectRoot == null
                  ? StudioHomeScreen(initialPath: widget.initialPath)
                  : _projectWindow(widget.initialProjectRoot!),
            ),
          ),
        ),
      );
    },
  );

  Widget _projectWindow(String root) {
    try {
      return ProjectScreen(
        project: StudioProject.open(root),
        onFocusHome: StudioDesktopWindows.focusHome,
      );
    } on Object catch (error) {
      return Scaffold(
        body: Center(
          child: Text(
            StudioStrings.t('studio.openProjectFailed', {'error': '$error'}),
          ),
        ),
      );
    }
  }
}

/// Keeps Studio's tooltip styling local to the Studio app package.
class _StudioTooltipTheme extends StatelessWidget {
  const _StudioTooltipTheme({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Theme(
      data: theme.copyWith(
        tooltipTheme: theme.tooltipTheme.copyWith(
          textStyle: const TextStyle(
            color: Color(0xfffbfbff),
            fontSize: 14,
            height: 1.4,
            fontWeight: FontWeight.w700,
          ),
          decoration: BoxDecoration(
            color: const Color(0xff20232e),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isDark ? const Color(0xff9d8cff) : const Color(0xffb49aff),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .55),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
        ),
      ),
      child: child,
    );
  }
}
