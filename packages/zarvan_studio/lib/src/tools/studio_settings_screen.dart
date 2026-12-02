import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

import '../bootstrap/update_config.dart';
import '../prefs/shortcuts.dart';
import '../prefs/studio_preferences.dart';

/// App-wide preferences for ZARVAN Studio.
class StudioSettingsScreen extends StatefulWidget {
  const StudioSettingsScreen({
    super.key,
    required this.prefsFile,
    required this.availableLocales,
    required this.initialLocale,
    required this.initialThemeMode,
    required this.onLocaleChanged,
    required this.onThemeChanged,
    required this.onOpenUpdates,
  });

  final File prefsFile;
  final List<String> availableLocales;
  final String initialLocale;
  final ThemeMode initialThemeMode;
  final ValueChanged<String> onLocaleChanged;
  final ValueChanged<ThemeMode> onThemeChanged;
  final VoidCallback onOpenUpdates;

  @override
  State<StudioSettingsScreen> createState() => _StudioSettingsScreenState();
}

class _StudioSettingsScreenState extends State<StudioSettingsScreen> {
  static const _sections = [
    ('General', Icons.tune_outlined),
    ('Appearance', Icons.palette_outlined),
    ('Shortcuts', Icons.keyboard_outlined),
    ('Updates', Icons.system_update_alt),
  ];

  late final TextEditingController _directory;
  late final Map<StudioAction, TextEditingController> _shortcutFields;
  late ThemeMode _themeMode;
  late String _locale;
  String _section = 'General';
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final prefs = StudioPreferences.read(widget.prefsFile);
    _directory = TextEditingController(
      text: prefs['defaultProjectDirectory'] is String
          ? prefs['defaultProjectDirectory'] as String
          : '',
    );
    _themeMode = widget.initialThemeMode;
    _locale = widget.initialLocale;
    _shortcutFields = {
      for (final action in StudioAction.values)
        action: TextEditingController(
          text: ShortcutMap.current.bindingFor(action),
        ),
    };
  }

  @override
  void dispose() {
    _directory.dispose();
    for (final controller in _shortcutFields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseProjectFolder() async {
    final folder = await getDirectoryPath();
    if (folder != null && mounted) {
      setState(() {
        _directory.text = folder;
        _saved = false;
      });
    }
  }

  void _save() {
    final preferences = StudioPreferences.read(widget.prefsFile)
      ..['defaultProjectDirectory'] = _directory.text.trim()
      ..['locale'] = _locale
      ..['themeMode'] = _themeMode.name
      ..['shortcuts'] = {
        for (final entry in _shortcutFields.entries)
          entry.key.name: entry.value.text.trim(),
      };
    StudioPreferences.write(widget.prefsFile, preferences);
    ShortcutMap.current = ShortcutMap.fromJson(preferences);
    StudioPreferences.themeMode.value = _themeMode;
    widget.onThemeChanged(_themeMode);
    widget.onLocaleChanged(_locale);
    setState(() => _saved = true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to Studio',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Settings'),
        actions: [
          if (_saved)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                child: Text(
                  'All changes saved',
                  style: TextStyle(color: palette.success),
                ),
              ),
            ),
        ],
      ),
      body: Row(
        children: [
          SizedBox(
            width: 224,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.panel,
                border: Border(right: BorderSide(color: palette.border)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 18),
                  for (final section in _sections)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      child: context.zarvanUi.navigationItem(
                        ZarvanNavigationItem(
                          label: section.$1,
                          icon: section.$2,
                          selected: _section == section.$1,
                          onPressed: () => setState(() {
                            _section = section.$1;
                            _saved = false;
                          }),
                        ),
                      ),
                    ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      widget.prefsFile.path,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 920),
                        child: _sectionContent(context),
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: palette.border),
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 12, 32, 14),
                  child: Row(
                    children: [
                      if (!_saved)
                        Text(
                          'Unsaved changes',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      const Spacer(),
                      context.zarvanUi.button(
                        variant: ZarvanActionVariant.primary,
                        icon: Icons.check,
                        onPressed: _save,
                        child: const Text('Save settings'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionContent(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _section,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          switch (_section) {
            'General' => 'Set the language and default project location.',
            'Appearance' => 'Choose how Studio looks on this device.',
            'Shortcuts' =>
              'Customize the keyboard commands used in the editor.',
            _ => 'Manage secure update configuration and downloads.',
          },
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        if (_section == 'General') ...[
          _settingsCard(
            context,
            title: 'Language',
            description: 'Choose the interface language.',
            child: DropdownButtonFormField<String>(
              value: _locale,
              decoration: const InputDecoration(
                labelText: 'Interface language',
              ),
              items: [
                for (final locale in widget.availableLocales)
                  DropdownMenuItem(
                    value: locale,
                    child: Text(
                      locale == 'fa' ? 'فارسی' : locale.toUpperCase(),
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                _locale = value ?? _locale;
                _saved = false;
              }),
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: 'Default project folder',
            description:
                'New projects start here unless you choose another folder.',
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _directory,
                    onChanged: (_) => setState(() => _saved = false),
                    decoration: const InputDecoration(
                      hintText: 'Choose a folder for new projects',
                      prefixIcon: Icon(Icons.folder_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                context.zarvanUi.button(
                  variant: ZarvanActionVariant.secondary,
                  icon: Icons.folder_open_outlined,
                  onPressed: _chooseProjectFolder,
                  child: const Text('Browse'),
                ),
              ],
            ),
          ),
        ] else if (_section == 'Appearance') ...[
          _settingsCard(
            context,
            title: 'Theme',
            description: 'Use the dark or light palette, or follow macOS.',
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(
                  value: ThemeMode.system,
                  label: Text('System'),
                  icon: Icon(Icons.computer),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  label: Text('Dark'),
                  icon: Icon(Icons.dark_mode_outlined),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  label: Text('Light'),
                  icon: Icon(Icons.light_mode_outlined),
                ),
              ],
              selected: {_themeMode},
              onSelectionChanged: (selection) => setState(() {
                _themeMode = selection.first;
                _saved = false;
              }),
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: 'Accent palette',
            description: 'ZARVAN violet with mint highlights.',
            child: Row(
              children: [
                for (final color in [
                  palette.accent,
                  palette.success,
                  palette.info,
                ])
                  Container(
                    width: 34,
                    height: 34,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 4),
                const Text('Studio default'),
              ],
            ),
          ),
        ] else if (_section == 'Shortcuts') ...[
          _settingsCard(
            context,
            title: 'Keyboard shortcuts',
            description:
                'Use mod for Command on macOS and Control on other platforms.',
            child: Column(
              children: [
                for (final action in StudioAction.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Expanded(child: Text(action.label)),
                        SizedBox(
                          width: 180,
                          child: TextField(
                            controller: _shortcutFields[action],
                            onChanged: (_) => setState(() => _saved = false),
                            decoration: const InputDecoration(
                              hintText: 'mod+s',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ] else ...[
          _settingsCard(
            context,
            title: 'Secure updates',
            description:
                'Studio only checks an update source when its manifest URL and verification key are configured.',
            child: Row(
              children: [
                Icon(
                  UpdateConfig.load(widget.prefsFile) == null
                      ? Icons.info_outline
                      : Icons.verified_outlined,
                  color: UpdateConfig.load(widget.prefsFile) == null
                      ? palette.warning
                      : palette.success,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    UpdateConfig.load(widget.prefsFile) == null
                        ? 'No update source configured'
                        : 'A signed update source is configured',
                  ),
                ),
                context.zarvanUi.button(
                  variant: ZarvanActionVariant.secondary,
                  icon: Icons.system_update_alt,
                  onPressed: widget.onOpenUpdates,
                  child: const Text('Open update center'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: 'Preferences location',
            description: widget.prefsFile.path,
            child: const Text(
              'Settings are stored per user, outside game projects.',
            ),
          ),
        ],
      ],
    );
  }

  Widget _settingsCard(
    BuildContext context, {
    required String title,
    required String description,
    required Widget child,
  }) => context.zarvanUi.surface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        child,
      ],
    ),
  );
}
