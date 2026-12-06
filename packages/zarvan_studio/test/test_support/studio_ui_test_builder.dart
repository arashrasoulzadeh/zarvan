import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

/// Installs the same shared component renderer that the Studio app provides.
Widget studioUiTestBuilder(BuildContext context, Widget? child) => Theme(
  data: ZarvanDesktopThemeData.dark.toThemeData(),
  child: ZarvanUiScope(
    components: const ZarvanDesktopComponents(),
    child: Material(child: child ?? const SizedBox.shrink()),
  ),
);
