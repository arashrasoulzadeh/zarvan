import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

import 'src/prefs/shortcuts.dart';
import 'src/prefs/studio_preferences.dart';
import 'src/prefs/strings.dart';
import 'src/tools/studio_home_screen.dart';

void main(List<String> args) {
  ShortcutMap.current = loadShortcuts(studioPrefsFile());
  StudioPreferences.themeMode.value = StudioPreferences.readThemeMode(
    studioPrefsFile(),
  );
  StudioStrings.use(
    loadLocale(studioPrefsFile()),
    localesDir: studioLocalesDir(),
  );
  runApp(EngineStudioApp(initialPath: args.isEmpty ? null : args.first));
}

/// Root of the ZARVAN Studio desktop workspace.
class EngineStudioApp extends StatelessWidget {
  const EngineStudioApp({super.key, this.initialPath});

  final String? initialPath;

  @override
  Widget build(BuildContext context) {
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
        home: StudioHomeScreen(initialPath: initialPath),
      ),
    );
  }
}
