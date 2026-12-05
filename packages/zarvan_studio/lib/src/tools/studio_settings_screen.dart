import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

import '../bootstrap/update_config.dart';
import '../prefs/shortcuts.dart';
import '../prefs/studio_preferences.dart';
import '../prefs/strings.dart';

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
    this.onLocaleApplied,
    this.initialSection = 'General',
  });

  final File prefsFile;
  final List<String> availableLocales;
  final String initialLocale;
  final ThemeMode initialThemeMode;
  final ValueChanged<String> onLocaleChanged;
  final Future<void> Function(String)? onLocaleApplied;
  final ValueChanged<ThemeMode> onThemeChanged;
  final VoidCallback onOpenUpdates;
  final String initialSection;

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
  late final TextEditingController _updateManifestUrl;
  late final TextEditingController _updatePublicKey;
  late final Map<StudioAction, TextEditingController> _shortcutFields;
  late ThemeMode _themeMode;
  late String _locale;
  late String _section;
  bool _saved = false;
  bool _confirmingExit = false;

  String _sectionLabel(String section) =>
      StudioStrings.t('settings.section.${section.toLowerCase()}');

  @override
  void initState() {
    super.initState();
    final prefs = StudioPreferences.read(widget.prefsFile);
    _savedPreferences = Map<String, dynamic>.unmodifiable(prefs);
    final updatePrefs = prefs['updates'];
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
    _updateManifestUrl = TextEditingController(
      text: updatePrefs is Map && updatePrefs['manifestUrl'] is String
          ? updatePrefs['manifestUrl'] as String
          : '',
    );
    _updatePublicKey = TextEditingController(
      text: updatePrefs is Map && updatePrefs['publicKey'] is String
          ? updatePrefs['publicKey'] as String
          : '',
    );
    _themeMode = widget.initialThemeMode;
    _locale = widget.initialLocale;
    _section = widget.initialSection;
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
    _updateManifestUrl.dispose();
    _updatePublicKey.dispose();
    for (final controller in _shortcutFields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  ShortcutMap get _draftShortcuts => ShortcutMap({
    for (final entry in _shortcutFields.entries)
      entry.key: entry.value.text.trim(),
  });

  bool get _hasShortcutOverrides => StudioAction.values.any(
    (action) => _shortcutFields[action]!.text.trim() != action.defaultBinding,
  );

  void _restoreDefaultShortcuts() {
    setState(() {
      for (final action in StudioAction.values) {
        _shortcutFields[action]!.text = action.defaultBinding;
      }
      _saved = false;
    });
  }

  Map<StudioAction, String> get _shortcutErrors {
    final errors = <StudioAction, String>{};
    for (final action in StudioAction.values) {
      final activators = parseBinding(_shortcutFields[action]!.text.trim());
      if (activators.isEmpty) {
        errors[action] = StudioStrings.t('settings.shortcut.invalid');
      } else if (action.requiresCommandModifier &&
          activators.every(
            (activator) => !activator.meta && !activator.control,
          )) {
        errors[action] = StudioStrings.t('settings.shortcut.modifierRequired');
      }
    }
    for (final (first, second) in _draftShortcuts.conflicts()) {
      errors[first] = StudioStrings.t('settings.shortcut.conflict', {
        'action': StudioStrings.t('settings.shortcut.${second.name}'),
      });
      errors[second] = StudioStrings.t('settings.shortcut.conflict', {
        'action': StudioStrings.t('settings.shortcut.${first.name}'),
      });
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
        _updateManifestUrl.text.trim() != _savedUpdateValue('manifestUrl') ||
        _updatePublicKey.text.trim() != _savedUpdateValue('publicKey') ||
        _themeMode.name !=
            (_savedPreferences['themeMode'] as String? ??
                ThemeMode.system.name) ||
        StudioAction.values.any(
          (action) =>
              _shortcutFields[action]!.text.trim() !=
              originalShortcuts.bindingFor(action),
        );
  }

  String _savedUpdateValue(String key) {
    final updates = _savedPreferences['updates'];
    return updates is Map && updates[key] is String
        ? updates[key] as String
        : '';
  }

  String? get _updatesValidationError {
    final url = _updateManifestUrl.text.trim();
    final key = _updatePublicKey.text.trim();
    if (url.isEmpty && key.isEmpty) return null;
    if (url.isEmpty || key.isEmpty) {
      return StudioStrings.t('settings.updates.required');
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasAuthority ||
        !{'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return StudioStrings.t('settings.updates.bad_url');
    }
    try {
      if (base64Decode(key).length != 32) {
        return StudioStrings.t('settings.updates.bad_key');
      }
    } on FormatException {
      return StudioStrings.t('settings.updates.bad_key');
    }
    return null;
  }

  bool get _hasInvalidChangedUpdates =>
      _updatesValidationError != null &&
      (_updateManifestUrl.text.trim() != _savedUpdateValue('manifestUrl') ||
          _updatePublicKey.text.trim() != _savedUpdateValue('publicKey'));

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
    final file = await openFile(
      confirmButtonText: StudioStrings.t('settings.choose_cli'),
    );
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
      confirmButtonText: StudioStrings.t('settings.choose_flutter'),
    );
    if (directory != null && mounted) {
      setState(() {
        _flutterSdkPath.text = directory;
        _saved = false;
      });
    }
  }

  Future<void> _save() async {
    if (!_hasChanges ||
        _hasInvalidChangedShortcuts ||
        _hasInvalidChangedUpdates) {
      return;
    }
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
    final updateConfigChanged =
        _updateManifestUrl.text.trim() != _savedUpdateValue('manifestUrl') ||
        _updatePublicKey.text.trim() != _savedUpdateValue('publicKey');
    if (updateConfigChanged) {
      final updateSection = preferences['updates'];
      final updates = updateSection is Map
          ? Map<String, dynamic>.from(updateSection)
          : <String, dynamic>{};
      final url = _updateManifestUrl.text.trim();
      final key = _updatePublicKey.text.trim();
      if (url.isEmpty && key.isEmpty) {
        updates
          ..remove('manifestUrl')
          ..remove('publicKey');
        if (updates.isEmpty) {
          preferences.remove('updates');
        } else {
          preferences['updates'] = updates;
        }
      } else {
        preferences['updates'] = {
          ...updates,
          'manifestUrl': url,
          'publicKey': key,
        };
      }
    }
    try {
      StudioPreferences.write(widget.prefsFile, preferences);
    } on Object catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            StudioStrings.t('settings.save_failed', {'error': error}),
          ),
        ),
      );
      return;
    }
    _savedPreferences = Map<String, dynamic>.unmodifiable(preferences);
    ShortcutMap.current = ShortcutMap.fromJson(preferences);
    StudioPreferences.themeMode.value = _themeMode;
    widget.onThemeChanged(_themeMode);
    widget.onLocaleChanged(_locale);
    await widget.onLocaleApplied?.call(_locale);
    if (!mounted) return;
    setState(() => _saved = true);
  }

  Future<void> _confirmDiscardChanges() async {
    if (_confirmingExit || !mounted) return;
    _confirmingExit = true;
    try {
      final action = await showDialog<_SettingsExitAction>(
        context: context,
        builder: (context) => Directionality(
          textDirection: StudioStrings.isRtl
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: AlertDialog(
            title: Text(StudioStrings.t('settings.leave.title')),
            content: Text(StudioStrings.t('settings.leave.body')),
            actions: [
              context.zarvanUi.button(
                variant: ZarvanActionVariant.quiet,
                onPressed: () =>
                    Navigator.of(context).pop(_SettingsExitAction.stay),
                child: Text(StudioStrings.t('settings.leave.keep')),
              ),
              KeyedSubtree(
                key: const Key('settings-discard-changes'),
                child: context.zarvanUi.button(
                  variant: ZarvanActionVariant.destructive,
                  onPressed: () =>
                      Navigator.of(context).pop(_SettingsExitAction.discard),
                  child: Text(StudioStrings.t('settings.leave.discard')),
                ),
              ),
              KeyedSubtree(
                key: const Key('settings-save-and-exit'),
                child: context.zarvanUi.button(
                  variant: ZarvanActionVariant.primary,
                  onPressed: () =>
                      Navigator.of(context).pop(_SettingsExitAction.save),
                  child: Text(StudioStrings.t('settings.leave.save')),
                ),
              ),
            ],
          ),
        ),
      );
      if (!mounted) return;
      if (action == _SettingsExitAction.discard) {
        Navigator.of(context).pop();
      } else if (action == _SettingsExitAction.save) {
        await _save();
        if (mounted && !_hasChanges) Navigator.of(context).pop();
      }
    } finally {
      _confirmingExit = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    return Directionality(
      textDirection: StudioStrings.isRtl
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: PopScope(
        canPop: !_hasChanges,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _confirmDiscardChanges();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: context.zarvanUi.iconButton(
              tooltip: StudioStrings.t('settings.back'),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: Icons.arrow_back,
            ),
            title: Text(StudioStrings.t('settings.title')),
            actions: [
              if (_saved)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Center(
                    child: Text(
                      StudioStrings.t('settings.saved'),
                      style: TextStyle(color: palette.success),
                    ),
                  ),
                ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 760;
              final workspace = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        screenWidth < 1100 ? 20 : 32,
                        24,
                        screenWidth < 1100 ? 20 : 32,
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
                      screenWidth < 1100 ? 20 : 32,
                      12,
                      screenWidth < 1100 ? 20 : 32,
                      14,
                    ),
                    child: Row(
                      children: [
                        if (_hasChanges)
                          Text(
                            StudioStrings.t('settings.unsaved'),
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
                          onPressed:
                              _hasChanges &&
                                  !_hasInvalidChangedShortcuts &&
                                  !_hasInvalidChangedUpdates
                              ? _save
                              : null,
                          child: Text(StudioStrings.t('settings.save')),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              if (compact) {
                return Column(
                  children: [
                    _compactSectionPicker(context),
                    Expanded(child: workspace),
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(
                    width: screenWidth < 1100 ? 184 : 224,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.panel,
                        border: BorderDirectional(
                          end: BorderSide(color: palette.border),
                        ),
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
                                  label: _sectionLabel(section.$1),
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
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(child: workspace),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _compactSectionPicker(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: context.zarvanUi.select<String>(
      value: _section,
      label: StudioStrings.t('settings.section_picker'),
      options: [
        for (final section in _sections)
          ZarvanOption(
            value: section.$1,
            label: _sectionLabel(section.$1),
            icon: section.$2,
          ),
      ],
      onChanged: (section) {
        if (section == null) return;
        setState(() => _section = section);
      },
    ),
  );

  Widget _sectionContent(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    final theme = Theme.of(context);
    final updatesConfigured = UpdateConfig.load(widget.prefsFile) != null;
    final updateConfigUnchanged =
        _updateManifestUrl.text.trim() == _savedUpdateValue('manifestUrl') &&
        _updatePublicKey.text.trim() == _savedUpdateValue('publicKey');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        context.zarvanUi.sectionHeader(title: _sectionLabel(_section)),
        const SizedBox(height: 6),
        Text(
          StudioStrings.t(switch (_section) {
            'General' => 'settings.description.general',
            'Appearance' => 'settings.description.appearance',
            'Shortcuts' => 'settings.description.shortcuts',
            _ => 'settings.description.updates',
          }),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        if (_section == 'General') ...[
          _settingsCard(
            context,
            title: StudioStrings.t('settings.language.title'),
            description: StudioStrings.t('settings.language.description'),
            child: context.zarvanUi.select<String>(
              value: _locale,
              label: StudioStrings.t('settings.language.label'),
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
            title: StudioStrings.t('settings.project_folder.title'),
            description: StudioStrings.t('settings.project_folder.description'),
            child: _pathSettingField(
              controller: _directory,
              hintText: StudioStrings.t('settings.project_folder.hint'),
              prefixIcon: Icons.folder_outlined,
              onChanged: (_) => setState(() => _saved = false),
              onBrowse: _chooseProjectFolder,
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: StudioStrings.t('settings.cli.title'),
            description: StudioStrings.t('settings.cli.description'),
            child: _pathSettingField(
              controller: _zarvanCliPath,
              hintText: StudioStrings.t('settings.cli.hint'),
              prefixIcon: Icons.terminal,
              onChanged: (_) => setState(() => _saved = false),
              onBrowse: _chooseZarvanCli,
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: StudioStrings.t('settings.flutter.title'),
            description: StudioStrings.t('settings.flutter.description'),
            child: _pathSettingField(
              controller: _flutterSdkPath,
              hintText: StudioStrings.t('settings.flutter.hint'),
              prefixIcon: Icons.flutter_dash,
              onChanged: (_) => setState(() => _saved = false),
              onBrowse: _chooseFlutterSdk,
            ),
          ),
        ] else if (_section == 'Appearance') ...[
          _settingsCard(
            context,
            title: StudioStrings.t('settings.theme.title'),
            description: StudioStrings.t('settings.theme.description'),
            child: context.zarvanUi.segmented<ThemeMode>(
              options: [
                ZarvanOption(
                  value: ThemeMode.system,
                  label: StudioStrings.t('settings.theme.system'),
                  icon: Icons.computer,
                ),
                ZarvanOption(
                  value: ThemeMode.dark,
                  label: StudioStrings.t('settings.theme.dark'),
                  icon: Icons.dark_mode_outlined,
                ),
                ZarvanOption(
                  value: ThemeMode.light,
                  label: StudioStrings.t('settings.theme.light'),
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
            title: StudioStrings.t('settings.accent.title'),
            description: StudioStrings.t('settings.accent.description'),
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
                    margin: const EdgeInsetsDirectional.only(end: 10),
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 4),
                Text(StudioStrings.t('settings.studio_default')),
              ],
            ),
          ),
        ] else if (_section == 'Shortcuts') ...[
          _settingsCard(
            context,
            title: StudioStrings.t('settings.shortcuts.title'),
            description: StudioStrings.t('settings.shortcuts.description'),
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final description = Text(
                      StudioStrings.t('settings.shortcuts.reset_help'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    );
                    final reset = context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      icon: Icons.restart_alt,
                      onPressed: _hasShortcutOverrides
                          ? _restoreDefaultShortcuts
                          : null,
                      child: Text(StudioStrings.t('settings.shortcuts.reset')),
                    );
                    if (constraints.maxWidth < 500) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          description,
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: reset,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: description),
                        reset,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                for (final action in StudioAction.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final field = context.zarvanUi.textField(
                          controller: _shortcutFields[action],
                          hintText: action.defaultBinding,
                          errorText: _shortcutErrors[action],
                          onChanged: (_) => setState(() => _saved = false),
                        );
                        if (constraints.maxWidth < 560) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                StudioStrings.t(
                                  'settings.shortcut.${action.name}',
                                ),
                              ),
                              const SizedBox(height: 6),
                              field,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(
                              child: Text(
                                StudioStrings.t(
                                  'settings.shortcut.${action.name}',
                                ),
                              ),
                            ),
                            SizedBox(width: 180, child: field),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ] else ...[
          _settingsCard(
            context,
            title: StudioStrings.t('settings.updates.title'),
            description: StudioStrings.t('settings.updates.description'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      updatesConfigured
                          ? Icons.verified_outlined
                          : Icons.info_outline,
                      color: updatesConfigured
                          ? palette.success
                          : palette.warning,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        updatesConfigured
                            ? StudioStrings.t('settings.updates.configured')
                            : StudioStrings.t('settings.updates.none'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                context.zarvanUi.textField(
                  controller: _updateManifestUrl,
                  labelText: StudioStrings.t('settings.updates.url_label'),
                  hintText: StudioStrings.t('settings.updates.url_hint'),
                  prefixIcon: Icons.link_outlined,
                  onChanged: (_) => setState(() => _saved = false),
                ),
                const SizedBox(height: 10),
                context.zarvanUi.textField(
                  controller: _updatePublicKey,
                  labelText: StudioStrings.t('settings.updates.key_label'),
                  hintText: StudioStrings.t('settings.updates.key_hint'),
                  prefixIcon: Icons.key_outlined,
                  onChanged: (_) => setState(() => _saved = false),
                ),
                const SizedBox(height: 6),
                Text(
                  StudioStrings.t('settings.updates.key_help'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (_updatesValidationError case final error?) ...[
                  const SizedBox(height: 8),
                  Text(
                    error,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      icon: Icons.clear_all,
                      onPressed:
                          _updateManifestUrl.text.isEmpty &&
                              _updatePublicKey.text.isEmpty
                          ? null
                          : () => setState(() {
                              _updateManifestUrl.clear();
                              _updatePublicKey.clear();
                              _saved = false;
                            }),
                      child: Text(StudioStrings.t('settings.updates.clear')),
                    ),
                    context.zarvanUi.button(
                      variant: ZarvanActionVariant.secondary,
                      icon: Icons.system_update_alt,
                      onPressed: updatesConfigured && updateConfigUnchanged
                          ? widget.onOpenUpdates
                          : null,
                      child: Text(StudioStrings.t('settings.updates.open')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _settingsCard(
            context,
            title: StudioStrings.t('settings.preferences.title'),
            description: widget.prefsFile.path,
            child: Text(StudioStrings.t('settings.preferences.body')),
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
        child: Text(StudioStrings.t('settings.browse')),
      );
      if (constraints.maxWidth < 620) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field,
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: browse,
            ),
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
