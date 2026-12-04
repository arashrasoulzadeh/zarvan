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

  late Map<String, dynamic> _savedPreferences;
  late final TextEditingController _directory;
  late final TextEditingController _zarvanCliPath;
  late final TextEditingController _flutterSdkPath;
  late final Map<StudioAction, TextEditingController> _shortcutFields;
  late ThemeMode _themeMode;
  late String _locale;
  String _section = 'General';
  bool _saved = false;
  bool _confirmingExit = false;

  @override
  void initState() {
    super.initState();
    final prefs = StudioPreferences.read(widget.prefsFile);
    _savedPreferences = Map<String, dynamic>.unmodifiable(prefs);
    final savedShortcuts = ShortcutMap.fromJson(prefs);
    _directory = TextEditingController(
      text: prefs['defaultProjectDirectory'] is String
          ? prefs['defaultProjectDirectory'] as String
          : '',
    );
    _zarvanCliPath = TextEditingController(
      text: prefs['zarvanCliPath'] is String
          ? prefs['zarvanCliPath'] as String
          : '',
    );
    _flutterSdkPath = TextEditingController(
      text: prefs['flutterSdkPath'] is String
          ? prefs['flutterSdkPath'] as String
          : '',
    );
    _themeMode = widget.initialThemeMode;
    _locale = widget.initialLocale;
    _shortcutFields = {
      for (final action in StudioAction.values)
        action: TextEditingController(text: savedShortcuts.bindingFor(action)),
    };
  }

  @override
  void dispose() {
    _directory.dispose();
    _zarvanCliPath.dispose();
    _flutterSdkPath.dispose();
    for (final controller in _shortcutFields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  ShortcutMap get _draftShortcuts => ShortcutMap({
    for (final entry in _shortcutFields.entries)
      entry.key: entry.value.text.trim(),
  });

  Map<StudioAction, String> get _shortcutErrors {
    final errors = <StudioAction, String>{};
    for (final action in StudioAction.values) {
      if (parseBinding(_shortcutFields[action]!.text.trim()).isEmpty) {
        errors[action] = 'Use a supported shortcut, such as mod+s.';
      }
    }
    for (final (first, second) in _draftShortcuts.conflicts()) {
      errors[first] = 'Conflicts with ${second.label.toLowerCase()}.';
      errors[second] = 'Conflicts with ${first.label.toLowerCase()}.';
    }
    return errors;
  }

  bool get _hasInvalidChangedShortcuts {
    final originalShortcuts = ShortcutMap.fromJson(_savedPreferences);
    final errors = _shortcutErrors;
    return errors.keys.any(
      (action) =>
          _shortcutFields[action]!.text.trim() !=
          originalShortcuts.bindingFor(action),
    );
  }

  bool get _hasChanges {
    final originalShortcuts = ShortcutMap.fromJson(_savedPreferences);
    return _directory.text.trim() !=
            (_savedPreferences['defaultProjectDirectory'] as String? ?? '') ||
        _locale != (_savedPreferences['locale'] as String? ?? 'en') ||
        _zarvanCliPath.text.trim() !=
            (_savedPreferences['zarvanCliPath'] as String? ?? '') ||
        _flutterSdkPath.text.trim() !=
            (_savedPreferences['flutterSdkPath'] as String? ?? '') ||
        _themeMode.name !=
            (_savedPreferences['themeMode'] as String? ??
                ThemeMode.system.name) ||
        StudioAction.values.any(
          (action) =>
              _shortcutFields[action]!.text.trim() !=
              originalShortcuts.bindingFor(action),
        );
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

  Future<void> _chooseZarvanCli() async {
    final file = await openFile(confirmButtonText: 'Select ZARVAN CLI');
    if (file != null && mounted) {
      setState(() {
        _zarvanCliPath.text = file.path;
        _saved = false;
      });
    }
  }

  Future<void> _chooseFlutterSdk() async {
    final directory = await getDirectoryPath(
      initialDirectory: _flutterSdkPath.text.trim().isEmpty
          ? null
          : _flutterSdkPath.text.trim(),
      confirmButtonText: 'Select Flutter SDK',
    );
    if (directory != null && mounted) {
      setState(() {
        _flutterSdkPath.text = directory;
        _saved = false;
      });
    }
  }

  void _save() {
    if (!_hasChanges || _hasInvalidChangedShortcuts) return;
    final preferences = StudioPreferences.read(widget.prefsFile)
      ..['defaultProjectDirectory'] = _directory.text.trim()
      ..['zarvanCliPath'] = _zarvanCliPath.text.trim()
      ..['flutterSdkPath'] = _flutterSdkPath.text.trim()
      ..['locale'] = _locale
      ..['themeMode'] = _themeMode.name
      ..['shortcuts'] = {
        for (final entry in _shortcutFields.entries)
          entry.key.name: entry.value.text.trim(),
      };
    try {
      StudioPreferences.write(widget.prefsFile, preferences);
    } on Object catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save settings: $error')),
      );
      return;
    }
    _savedPreferences = Map<String, dynamic>.unmodifiable(preferences);
    ShortcutMap.current = ShortcutMap.fromJson(preferences);
    StudioPreferences.themeMode.value = _themeMode;
    widget.onThemeChanged(_themeMode);
    widget.onLocaleChanged(_locale);
    setState(() => _saved = true);
  }

  Future<void> _confirmDiscardChanges() async {
    if (_confirmingExit || !mounted) return;
    _confirmingExit = true;
    try {
      final action = await showDialog<_SettingsExitAction>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave without saving?'),
          content: const Text('Your Studio settings have unsaved changes.'),
          actions: [
            context.zarvanUi.button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () =>
                  Navigator.of(context).pop(_SettingsExitAction.stay),
              child: const Text('Keep editing'),
            ),
            KeyedSubtree(
              key: const Key('settings-discard-changes'),
              child: context.zarvanUi.button(
                variant: ZarvanActionVariant.destructive,
                onPressed: () =>
                    Navigator.of(context).pop(_SettingsExitAction.discard),
                child: const Text('Discard and leave'),
              ),
            ),
            KeyedSubtree(
              key: const Key('settings-save-and-exit'),
              child: context.zarvanUi.button(
                variant: ZarvanActionVariant.primary,
                onPressed: () =>
                    Navigator.of(context).pop(_SettingsExitAction.save),
                child: const Text('Save and leave'),
              ),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (action == _SettingsExitAction.discard) {
        Navigator.of(context).pop();
      } else if (action == _SettingsExitAction.save) {
        _save();
        if (mounted && !_hasChanges) Navigator.of(context).pop();
      }
    } finally {
      _confirmingExit = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    return PopScope(
      canPop: !_hasChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscardChanges();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: context.zarvanUi.iconButton(
            tooltip: 'Back to Studio',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icons.arrow_back,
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
              width: MediaQuery.sizeOf(context).width < 1100 ? 184 : 224,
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
                      padding: EdgeInsets.fromLTRB(
                        MediaQuery.sizeOf(context).width < 1100 ? 20 : 32,
                        24,
                        MediaQuery.sizeOf(context).width < 1100 ? 20 : 32,
                        24,
                      ),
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
                    padding: EdgeInsets.fromLTRB(
                      MediaQuery.sizeOf(context).width < 1100 ? 20 : 32,
                      12,
                      MediaQuery.sizeOf(context).width < 1100 ? 20 : 32,
                      14,
                    ),
                    child: Row(
                      children: [
                        if (_hasChanges)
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
                          onPressed: _hasChanges && !_hasInvalidChangedShortcuts
                              ? _save
                              : null,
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
      ),
    );
  }

  Widget _sectionContent(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        context.zarvanUi.sectionHeader(title: _section),
        const SizedBox(height: 6),
        Text(
          switch (_section) {
            'General' =>
              'Set the language, project location, and command-line tools.',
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
            child: context.zarvanUi.select<String>(
              value: _locale,
              label: 'Interface language',
              options: [
                for (final locale in widget.availableLocales)
                  ZarvanOption(
                    value: locale,
                    label: locale == 'fa' ? 'فارسی' : locale.toUpperCase(),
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
            child: _pathSettingField(
              controller: _directory,
              hintText: 'Choose a folder for new projects',
              prefixIcon: Icons.folder_outlined,
              onChanged: (_) => setState(() => _saved = false),
              onBrowse: _chooseProjectFolder,
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: 'ZARVAN CLI executable',
            description:
                'Optional full path for Create Project when Studio cannot inherit your terminal PATH.',
            child: _pathSettingField(
              controller: _zarvanCliPath,
              hintText: 'Path to zarvan, or leave blank to search PATH',
              prefixIcon: Icons.terminal,
              onChanged: (_) => setState(() => _saved = false),
              onBrowse: _chooseZarvanCli,
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: 'Flutter SDK',
            description:
                'Leave blank to auto-detect, or pin the SDK folder used for project creation, Get Packages, and terminal commands.',
            child: _pathSettingField(
              controller: _flutterSdkPath,
              hintText: 'Path to the Flutter SDK folder',
              prefixIcon: Icons.flutter_dash,
              onChanged: (_) => setState(() => _saved = false),
              onBrowse: _chooseFlutterSdk,
            ),
          ),
        ] else if (_section == 'Appearance') ...[
          _settingsCard(
            context,
            title: 'Theme',
            description: 'Use the dark or light palette, or follow macOS.',
            child: context.zarvanUi.segmented<ThemeMode>(
              options: const [
                ZarvanOption(
                  value: ThemeMode.system,
                  label: 'System',
                  icon: Icons.computer,
                ),
                ZarvanOption(
                  value: ThemeMode.dark,
                  label: 'Dark',
                  icon: Icons.dark_mode_outlined,
                ),
                ZarvanOption(
                  value: ThemeMode.light,
                  label: 'Light',
                  icon: Icons.light_mode_outlined,
                ),
              ],
              value: _themeMode,
              onChanged: (mode) {
                if (mode == null) return;
                setState(() {
                  _themeMode = mode;
                  _saved = false;
                });
              },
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
                          child: context.zarvanUi.textField(
                            controller: _shortcutFields[action],
                            hintText: action.defaultBinding,
                            errorText: _shortcutErrors[action],
                            onChanged: (_) => setState(() => _saved = false),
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

  Widget _pathSettingField({
    required TextEditingController controller,
    required String hintText,
    required IconData prefixIcon,
    required ValueChanged<String> onChanged,
    required VoidCallback onBrowse,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      final field = context.zarvanUi.textField(
        controller: controller,
        hintText: hintText,
        prefixIcon: prefixIcon,
        onChanged: onChanged,
      );
      final browse = context.zarvanUi.button(
        variant: ZarvanActionVariant.secondary,
        icon: Icons.folder_open_outlined,
        onPressed: onBrowse,
        child: const Text('Browse'),
      );
      if (constraints.maxWidth < 620) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field,
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: browse),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: field),
          const SizedBox(width: 10),
          browse,
        ],
      );
    },
  );
}

enum _SettingsExitAction { stay, discard, save }
