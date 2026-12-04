import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:zarvan_ads/zarvan_ads.dart';
import 'package:zarvan_studio_api/zarvan_studio_api.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

const _admobFields = <_EnvFieldDefinition>[
  _EnvFieldDefinition('ADMOB_BANNER_ANDROID', 'Android banner unit ID'),
  _EnvFieldDefinition(
    'ADMOB_INTERSTITIAL_ANDROID',
    'Android interstitial unit ID',
  ),
  _EnvFieldDefinition('ADMOB_REWARDED_ANDROID', 'Android rewarded unit ID'),
  _EnvFieldDefinition('ADMOB_BANNER_IOS', 'iOS banner unit ID'),
  _EnvFieldDefinition('ADMOB_INTERSTITIAL_IOS', 'iOS interstitial unit ID'),
  _EnvFieldDefinition('ADMOB_REWARDED_IOS', 'iOS rewarded unit ID'),
];

const _tapsellFields = <_EnvFieldDefinition>[
  _EnvFieldDefinition('TAPSELL_KEY', 'Tapsell app key'),
  _EnvFieldDefinition('TAPSELL_BANNER_ZONE', 'Banner zone ID'),
  _EnvFieldDefinition('TAPSELL_INTERSTITIAL_ZONE', 'Interstitial zone ID'),
  _EnvFieldDefinition('TAPSELL_REWARDED_ZONE', 'Rewarded zone ID'),
];

const _allFields = [..._admobFields, ..._tapsellFields];

/// Registers the Ads page implemented and maintained by `zarvan_ads_studio`.
///
/// Call from a Studio host before `runApp`. The host only wires the package;
/// the Ads package owns the page UI and its `.env` editing behavior.
void registerZarvanAdsStudio() {
  StudioPlugins.register(
    StudioPlugin(
      name: 'zarvan_ads',
      projectPages: [
        StudioProjectPage(
          id: 'ads',
          title: 'Ads',
          description: 'Configure AdMob units and Tapsell zones.',
          icon: Icons.campaign_outlined,
          builder: (context, project) => _AdsProjectPage(
            projectRoot: project.projectRoot,
            openDocument: project.openDocument,
            onDirtyChanged: project.onDirtyChanged,
          ),
        ),
      ],
    ),
  );
}

class _AdsProjectPage extends StatefulWidget {
  const _AdsProjectPage({
    required this.projectRoot,
    required this.openDocument,
    required this.onDirtyChanged,
  });

  final String projectRoot;
  final ValueChanged<String> openDocument;
  final ValueChanged<bool> onDirtyChanged;

  @override
  State<_AdsProjectPage> createState() => _AdsProjectPageState();
}

class _AdsProjectPageState extends State<_AdsProjectPage> {
  final Map<String, TextEditingController> _controllers = {
    for (final field in _allFields) field.key: TextEditingController(),
  };
  String _original = '';
  String? _message;
  bool _saving = false;
  bool _adsDependencyDeclared = false;
  bool _envAssetDeclared = false;
  bool _loadingFailed = false;
  Map<String, String> _initialValues = const {};
  bool _reportedDirty = false;
  bool _sourceConflict = false;
  String _sourceStamp = 'missing';

  File get _envFile => File(p.join(widget.projectRoot, '.env'));

  @override
  void initState() {
    super.initState();
    _readFiles();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _readFiles() {
    try {
      _original = _envFile.existsSync() ? _envFile.readAsStringSync() : '';
      _sourceStamp = _envFileStamp();
      final values = _parseEnv(_original);
      for (final entry in _controllers.entries) {
        entry.value.text = values[entry.key] ?? '';
      }
      _initialValues = {
        for (final entry in _controllers.entries) entry.key: entry.value.text,
      };
      _adsDependencyDeclared = _pubspecDeclaresAds();
      _envAssetDeclared = _pubspecDeclaresEnvAsset();
    } on Object catch (error) {
      _loadingFailed = true;
      _message = 'Could not read the project Ads settings: $error';
    }
  }

  bool get _hasChanges => _controllers.entries.any(
    (entry) => entry.value.text != _initialValues[entry.key],
  );

  void _reportChanges() {
    final dirty = _hasChanges;
    if (_reportedDirty == dirty) return;
    _reportedDirty = dirty;
    widget.onDirtyChanged(dirty);
  }

  String _envFileStamp() {
    try {
      if (!_envFile.existsSync()) return 'missing';
      final stat = _envFile.statSync();
      if (stat.type != FileSystemEntityType.file) return 'missing';
      return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
    } on Object {
      return 'unavailable';
    }
  }

  bool _pubspecDeclaresAds() {
    final manifest = loadYaml(
      File(p.join(widget.projectRoot, 'pubspec.yaml')).readAsStringSync(),
    );
    if (manifest is! YamlMap) return false;
    for (final sectionName in ['dependencies', 'dev_dependencies']) {
      final section = manifest[sectionName];
      if (section is YamlMap && section.containsKey('zarvan_ads')) return true;
    }
    return false;
  }

  void _refreshProjectSetup() {
    try {
      setState(() {
        _adsDependencyDeclared = _pubspecDeclaresAds();
        _envAssetDeclared = _pubspecDeclaresEnvAsset();
        _message = 'Project setup refreshed.';
      });
    } on Object catch (error) {
      setState(() => _message = 'Could not refresh project setup: $error');
    }
  }

  bool _pubspecDeclaresEnvAsset() {
    final manifest = loadYaml(
      File(p.join(widget.projectRoot, 'pubspec.yaml')).readAsStringSync(),
    );
    if (manifest is! YamlMap) return false;
    final flutter = manifest['flutter'];
    if (flutter is! YamlMap) return false;
    final assets = flutter['assets'];
    return assets is YamlList && assets.any((asset) => asset == '.env');
  }

  Map<String, String> _parseEnv(String contents) {
    final values = <String, String>{};
    for (final line in contents.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final separator = trimmed.indexOf('=');
      if (separator <= 0) continue;
      var value = trimmed.substring(separator + 1).trim();
      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1);
      }
      values[trimmed.substring(0, separator).trim()] = value;
    }
    return values;
  }

  String _updatedEnv() {
    final values = {
      for (final entry in _controllers.entries) entry.key: entry.value.text,
    };
    final seen = <String>{};
    final lines = _original.isEmpty
        ? <String>[]
        : _original.split(RegExp(r'\r?\n'));
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    final output = <String>[];
    final keyAtStart = RegExp(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=');
    for (final line in lines) {
      final key = keyAtStart.firstMatch(line)?.group(1);
      if (key == null || !values.containsKey(key)) {
        output.add(line);
      } else if (seen.add(key)) {
        output.add('$key=${values[key]}');
      }
    }
    for (final entry in values.entries) {
      if (seen.add(entry.key)) output.add('${entry.key}=${entry.value}');
    }
    return '${output.join('\n')}\n';
  }

  Future<void> _reloadEnv() async {
    if (_saving) return;
    if (_hasChanges) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Reload .env and discard edits?'),
          content: const Text(
            'Reloading replaces the current form values with the contents on disk.',
          ),
          actions: [
            context.zarvanUi.button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep editing'),
            ),
            context.zarvanUi.button(
              variant: ZarvanActionVariant.destructive,
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Reload and discard'),
            ),
          ],
        ),
      );
      if (!mounted || discard != true) return;
    }
    try {
      final before = _envFileStamp();
      if (before == 'unavailable') throw const _EnvFileChanged();
      final contents = await _envFile.exists()
          ? await _envFile.readAsString()
          : '';
      final after = _envFileStamp();
      if (after != before) throw const _EnvFileChanged();
      final values = _parseEnv(contents);
      if (!mounted) return;
      setState(() {
        _original = contents;
        _sourceStamp = after;
        _sourceConflict = false;
        _initialValues = {
          for (final entry in _controllers.entries)
            entry.key: values[entry.key] ?? '',
        };
        for (final entry in _controllers.entries) {
          entry.value.text = values[entry.key] ?? '';
        }
        _reportedDirty = false;
        _message = 'Reloaded .env';
      });
      widget.onDirtyChanged(false);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _sourceConflict = error is _EnvFileChanged;
          _message = error is _EnvFileChanged
              ? '.env changed while reloading. Try again.'
              : 'Could not reload .env: $error';
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving || _loadingFailed) return;
    if (_sourceConflict ||
        _sourceStamp == 'unavailable' ||
        _envFileStamp() != _sourceStamp) {
      setState(() {
        _sourceConflict = true;
        _message = '.env changed outside Studio. Reload it before saving.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    final target = _envFile;
    try {
      final contents = _updatedEnv();
      await _writeEnvAtomically(target, contents, expectedStamp: _sourceStamp);
      if (!mounted) return;
      setState(() {
        _original = contents;
        _sourceStamp = _envFileStamp();
        _sourceConflict = false;
        _initialValues = {
          for (final entry in _controllers.entries) entry.key: entry.value.text,
        };
        _reportedDirty = false;
        _saving = false;
        _message = 'Saved .env';
      });
      widget.onDirtyChanged(false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _sourceConflict = error is _EnvFileChanged;
        _message = error is _EnvFileChanged
            ? '.env changed outside Studio. Reload it before saving.'
            : 'Could not save .env: $error';
      });
    }
  }

  Future<void> _writeEnvAtomically(
    File target,
    String contents, {
    required String expectedStamp,
  }) async {
    await target.parent.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final temporary = File('${target.path}.studio-$stamp.tmp');
    final backup = File('${target.path}.studio-$stamp.bak');
    var hadOriginal = false;
    var committed = false;
    try {
      await temporary.writeAsString(contents, flush: true);
      if (_envFileStamp() != expectedStamp) throw const _EnvFileChanged();
      hadOriginal = await target.exists();
      if (hadOriginal) await target.rename(backup.path);
      try {
        await temporary.rename(target.path);
        committed = true;
      } on Object {
        if (hadOriginal && await backup.exists() && !await target.exists()) {
          await backup.rename(target.path);
        }
        rethrow;
      }
    } finally {
      if (await temporary.exists()) {
        try {
          await temporary.delete();
        } on Object {
          // A leftover uniquely named temp file does not affect the target.
        }
      }
      if (committed && await backup.exists()) {
        try {
          await backup.delete();
        } on Object {
          // Keep the backup if cleanup fails after a successful replacement.
        }
      }
    }
  }

  void _useAdMobTestIds({required bool ios}) {
    final ids = ios ? AdUnitIds.iosTest : AdUnitIds.androidTest;
    final suffix = ios ? 'IOS' : 'ANDROID';
    _controllers['ADMOB_BANNER_$suffix']!.text = ids.banner;
    _controllers['ADMOB_INTERSTITIAL_$suffix']!.text = ids.interstitial;
    _controllers['ADMOB_REWARDED_$suffix']!.text = ids.rewarded;
    setState(() => _message = 'Google test IDs are ready to save.');
    _reportChanges();
  }

  Widget _section(
    String title,
    String description,
    List<_EnvFieldDefinition> fields,
  ) => context.zarvanUi.surface(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        context.zarvanUi.sectionHeader(title: title),
        const SizedBox(height: 4),
        Text(
          description,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        for (final field in fields) ...[
          context.zarvanUi.textField(
            key: Key('ads-setting-${field.key}'),
            controller: _controllers[field.key],
            hintText: '',
            labelText: field.label,
            onChanged: (_) {
              setState(() {});
              _reportChanges();
            },
          ),
          const SizedBox(height: 12),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tapsellConfigured = _controllers['TAPSELL_KEY']!.text
        .trim()
        .isNotEmpty;
    final hasError =
        _sourceConflict || (_message?.startsWith('Could not') ?? false);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                Icon(
                  Icons.campaign_outlined,
                  size: 28,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ads',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        'Project settings provided by zarvan_ads_studio',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                KeyedSubtree(
                  key: const Key('ads-settings-save'),
                  child: context.zarvanUi.button(
                    variant: ZarvanActionVariant.primary,
                    icon: _saving ? null : Icons.save_outlined,
                    onPressed: _saving || _loadingFailed ? null : _save,
                    child: _saving
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text('Saving…'),
                            ],
                          )
                        : const Text('Save .env'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (!_adsDependencyDeclared || !_envAssetDeclared) ...[
              KeyedSubtree(
                key: const Key('ads-project-setup'),
                child: context.zarvanUi.surface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!_adsDependencyDeclared)
                        _SetupNote(
                          icon: Icons.extension_outlined,
                          text:
                              'Add zarvan_ads to pubspec.yaml and run Get Packages to enable the Ads runtime integration.',
                        ),
                      if (!_adsDependencyDeclared && !_envAssetDeclared)
                        const SizedBox(height: 10),
                      if (!_envAssetDeclared)
                        const _SetupNote(
                          icon: Icons.description_outlined,
                          text:
                              'List .env under flutter.assets so the game can load these settings.',
                        ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          context.zarvanUi.button(
                            variant: ZarvanActionVariant.quiet,
                            onPressed: () =>
                                widget.openDocument('pubspec.yaml'),
                            child: const Text('Open pubspec'),
                          ),
                          if (!_adsDependencyDeclared)
                            context.zarvanUi.button(
                              variant: ZarvanActionVariant.quiet,
                              onPressed: _refreshProjectSetup,
                              child: const Text('Refresh status'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  KeyedSubtree(
                    key: const Key('ads-settings-status'),
                    child: context.zarvanUi.badge(
                      label: _message!,
                      tone: hasError
                          ? ZarvanStatusTone.danger
                          : ZarvanStatusTone.success,
                      icon: hasError ? Icons.error_outline : Icons.check_circle,
                    ),
                  ),
                  if (_sourceConflict)
                    context.zarvanUi.button(
                      variant: ZarvanActionVariant.primary,
                      icon: Icons.refresh,
                      onPressed: _saving ? null : _reloadEnv,
                      child: const Text('Reload .env'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            _section(
              'AdMob',
              'Empty unit IDs use Google sample ads at runtime. You can fill test IDs below before adding live units.',
              _admobFields,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                children: [
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    icon: Icons.android,
                    onPressed: () => _useAdMobTestIds(ios: false),
                    child: const Text('Android test IDs'),
                  ),
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    icon: Icons.phone_iphone_outlined,
                    onPressed: () => _useAdMobTestIds(ios: true),
                    child: const Text('iOS test IDs'),
                  ),
                ],
              ),
            ),
            _section(
              'Tapsell',
              tapsellConfigured
                  ? 'Tapsell is configured. Keep the app key and zones aligned with the provider dashboard.'
                  : 'Add the app key and zone IDs to enable Tapsell. Empty values leave it unconfigured.',
              _tapsellFields,
            ),
            const SizedBox(height: 12),
            Text(
              'Settings are written to .env. Keep .env listed as a Flutter asset, then rebuild or restart the game for its bundled configuration to refresh.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupNote extends StatelessWidget {
  const _SetupNote({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 10),
      Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}

class _EnvFieldDefinition {
  const _EnvFieldDefinition(this.key, this.label);

  final String key;
  final String label;
}

class _EnvFileChanged implements Exception {
  const _EnvFileChanged();
}
