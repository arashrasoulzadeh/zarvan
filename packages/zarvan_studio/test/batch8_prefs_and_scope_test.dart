import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/src/prefs/strings.dart';
import 'package:zarvan_studio/src/prefs/studio_preferences.dart';
import 'package:zarvan_studio/src/studio_component_scope.dart';
import 'package:zarvan_studio/studio_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('StudioPreferences read, write, set, backup recovery and readThemeMode', () {
    final dir = Directory.systemTemp.createTempSync('studio_prefs_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/prefs.json');

    expect(StudioPreferences.read(file), isEmpty);
    expect(StudioPreferences.readThemeMode(file), ThemeMode.dark);

    StudioPreferences.write(file, {'themeMode': 'light', 'fontSize': 14});
    expect(StudioPreferences.readThemeMode(file), ThemeMode.light);
    expect(StudioPreferences.read(file)['fontSize'], 14);

    StudioPreferences.set(file, 'locale', 'fa');
    expect(StudioPreferences.read(file)['locale'], 'fa');

    // Recover from .bak when main file is missing
    final bak = File('${file.path}.bak');
    file.renameSync(bak.path);
    expect(StudioPreferences.read(file)['locale'], 'fa');
    expect(file.existsSync(), isTrue);

    // Invalid JSON falls back to {}
    file.writeAsStringSync('{not json');
    expect(StudioPreferences.read(file), isEmpty);
  });

  test('StudioStrings lookup, interpolation and fallback', () async {
    final dir = Directory.systemTemp.createTempSync('studio_str_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/zz.json').writeAsStringSync(
      jsonEncode({'project.saved': 'SAVED_ZZ'}),
    );
    await StudioStrings.useAsync('zz', localesDir: dir);
    expect(StudioStrings.t('project.saved'), 'SAVED_ZZ');
    expect(
      StudioStrings.t('project.problemCounts', {'errors': 2, 'warnings': 3}),
      '2 error(s), 3 warning(s)',
    );
    expect(StudioStrings.t('nonexistent.key'), 'nonexistent.key');
    await StudioStrings.useAsync('en', localesDir: dir);
    expect(StudioStrings.t('project.saved'), 'Saved');
  });

  testWidgets('StudioComponentScope installs default scope and preserves existing', (
    tester,
  ) async {
    late ZarvanUiComponents resolved;
    await tester.pumpWidget(
      MaterialApp(
        home: StudioComponentScope(
          child: Builder(
            builder: (context) {
              resolved = studioUiComponents(context);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(resolved, isA<ZarvanDesktopComponents>());

    await tester.pumpWidget(
      MaterialApp(
        home: ZarvanUiScope(
          components: const ZarvanDesktopComponents(),
          child: StudioComponentScope(
            child: Builder(
              builder: (context) {
                resolved = studioUiComponents(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    expect(resolved, isA<ZarvanDesktopComponents>());
  });
}
