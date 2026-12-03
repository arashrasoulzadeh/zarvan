import 'package:flutter/widgets.dart';
import 'package:zarvan_ads_studio/zarvan_ads_studio.dart';
import 'package:zarvan_studio/zarvan_studio.dart';

import 'src/project/studio_desktop_windows.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await StudioDesktopWindows.initialize();
  registerZarvanAdsStudio();
  runApp(
    ZarvanStudioApp(
      initialPath: args.isEmpty ? null : args.first,
      initialProjectRoot: StudioDesktopWindows.initialProjectRoot,
    ),
  );
}
