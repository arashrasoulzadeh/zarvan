import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:zarvan_studio/studio_extensions.dart';
import 'package:zarvan_studio/studio_ui.dart';

const _admobFields = <_EnvFieldDefinition>[
  _EnvFieldDefinition(
    'ADMOB_BANNER_ANDROID',
    'Android banner unit ID',
    'شناسهٔ واحد بنر اندروید',
  ),
  _EnvFieldDefinition(
    'ADMOB_INTERSTITIAL_ANDROID',
    'Android interstitial unit ID',
    'شناسهٔ واحد تبلیغ بینابینی اندروید',
  ),
  _EnvFieldDefinition(
    'ADMOB_REWARDED_ANDROID',
    'Android rewarded unit ID',
    'شناسهٔ واحد تبلیغ پاداشی اندروید',
  ),
  _EnvFieldDefinition(
    'ADMOB_BANNER_IOS',
    'iOS banner unit ID',
    'شناسهٔ واحد بنر iOS',
  ),
  _EnvFieldDefinition(
    'ADMOB_INTERSTITIAL_IOS',
    'iOS interstitial unit ID',
    'شناسهٔ واحد تبلیغ بینابینی iOS',
  ),
  _EnvFieldDefinition(
    'ADMOB_REWARDED_IOS',
    'iOS rewarded unit ID',
    'شناسهٔ واحد تبلیغ پاداشی iOS',
  ),
];

const _tapsellFields = <_EnvFieldDefinition>[
  _EnvFieldDefinition('TAPSELL_KEY', 'Tapsell app key', 'کلید اپلیکیشن تپسل'),
  _EnvFieldDefinition(
    'TAPSELL_BANNER_ZONE',
    'Banner zone ID',
    'شناسهٔ جایگاه بنر',
  ),
  _EnvFieldDefinition(
    'TAPSELL_INTERSTITIAL_ZONE',
    'Interstitial zone ID',
    'شناسهٔ جایگاه تبلیغ بینابینی',
  ),
  _EnvFieldDefinition(
    'TAPSELL_REWARDED_ZONE',
    'Rewarded zone ID',
    'شناسهٔ جایگاه تبلیغ پاداشی',
  ),
];

const _allFields = [..._admobFields, ..._tapsellFields];

/// Registers Studio’s built-in setup page for the optional `zarvan_ads` package.
///
/// Call from a Studio host before `runApp`. The Ads package remains a runtime
/// integration and does not depend on Studio.
void registerZarvanAdsStudio() {
  StudioPlugins.register(
    StudioPlugin(
      name: 'zarvan_ads',
      projectPages: [
        StudioProjectPage(
          id: 'ads',
          title: 'Ads',
          titleBuilder: (context) =>
              Directionality.of(context) == TextDirection.rtl
              ? 'تبلیغات'
              : 'Ads',
          ownerPackage: 'zarvan_ads',
          description: 'Configure AdMob units and Tapsell zones.',
          descriptionBuilder: (context) =>
              Directionality.of(context) == TextDirection.rtl
              ? 'تنظیم شناسه‌های AdMob و جایگاه‌های تپسل برای این پروژه.'
              : 'Configure AdMob units and Tapsell zones.',
          icon: Icons.campaign_outlined,
          showWhenDependencyMissing: true,
          builder: (context, project) => _AdsProjectPage(
            projectRoot: project.projectRoot,
            projectManifestChanges: project.projectManifestChanges,
            openDocument: project.openDocument,
            openTerminalCommand: project.openTerminalCommand,
            onDirtyChanged: project.onDirtyChanged,
            saveRequests: project.saveRequests,
          ),
        ),
      ],
    ),
  );
}

class _AdsProjectPage extends StatefulWidget {
  const _AdsProjectPage({
    required this.projectRoot,
    required this.projectManifestChanges,
    required this.openDocument,
    required this.openTerminalCommand,
    required this.onDirtyChanged,
    required this.saveRequests,
  });

  final String projectRoot;
  final ValueListenable<int> projectManifestChanges;
  final ValueChanged<String> openDocument;
  final ValueChanged<String> openTerminalCommand;
  final ValueChanged<bool> onDirtyChanged;
  final ValueListenable<int> saveRequests;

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
  bool _messageIsError = false;
  String? _loadFailure;
  Map<String, String> _initialValues = const {};
  bool _reportedDirty = false;
  bool _sourceConflict = false;
  String _sourceStamp = 'missing';
  late int _lastSaveRequest;

  File get _envFile => File(p.join(widget.projectRoot, '.env'));

  bool get _isRtl => Directionality.of(context) == TextDirection.rtl;

  String _copy(String english, String persian) => _isRtl ? persian : english;

  bool get _tapsellConfigured => _tapsellFields.every(
    (field) => _controllers[field.key]!.text.trim().isNotEmpty,
  );

  @override
  void initState() {
    super.initState();
    _lastSaveRequest = widget.saveRequests.value;
    widget.saveRequests.addListener(_onSaveRequested);
    widget.projectManifestChanges.addListener(_onProjectManifestChanged);
    _readFiles();
  }

  @override
  void dispose() {
    widget.saveRequests.removeListener(_onSaveRequested);
    widget.projectManifestChanges.removeListener(_onProjectManifestChanged);
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onSaveRequested() {
    final request = widget.saveRequests.value;
    if (request == _lastSaveRequest) return;
    _lastSaveRequest = request;
    _save();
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
      _messageIsError = true;
      _loadFailure = '$error';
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
        _message = _copy(
          'Project setup refreshed.',
          'وضعیت پروژه تازه‌سازی شد.',
        );
        _messageIsError = false;
      });
    } on Object catch (error) {
      setState(() {
        _message = _copy(
          'Could not refresh project setup: $error',
          'تازه‌سازی وضعیت پروژه ممکن نشد: $error',
        );
        _messageIsError = true;
      });
    }
  }

  void _onProjectManifestChanged() {
    if (!mounted) return;
    try {
      final adsDependencyDeclared = _pubspecDeclaresAds();
      final envAssetDeclared = _pubspecDeclaresEnvAsset();
      if (adsDependencyDeclared == _adsDependencyDeclared &&
          envAssetDeclared == _envAssetDeclared) {
        return;
      }
      setState(() {
        _adsDependencyDeclared = adsDependencyDeclared;
        _envAssetDeclared = envAssetDeclared;
      });
    } on Object {
      // The Engine workspace reports malformed or missing manifest details.
      // Leave the last valid setup state visible until the next manifest change.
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
          title: Text(
            _copy(
              'Reload .env and discard edits?',
              'بارگذاری دوبارهٔ .env و دور انداختن ویرایش‌ها؟',
            ),
          ),
          content: Text(
            _copy(
              'Reloading replaces the current form values with the contents on disk.',
              'بارگذاری دوباره، مقادیر فرم را با محتوای ذخیره‌شده روی دیسک جایگزین می‌کند.',
            ),
          ),
          actions: [
            context.zarvanUi.button(
              variant: ZarvanActionVariant.quiet,
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(_copy('Keep editing', 'ادامهٔ ویرایش')),
            ),
            context.zarvanUi.button(
              variant: ZarvanActionVariant.destructive,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                _copy('Reload and discard', 'بارگذاری دوباره و دور انداختن'),
              ),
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
        _message = _copy('Reloaded .env', '.env دوباره بارگذاری شد.');
        _messageIsError = false;
      });
      widget.onDirtyChanged(false);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _sourceConflict = error is _EnvFileChanged;
          _message = error is _EnvFileChanged
              ? _copy(
                  '.env changed while reloading. Try again.',
                  '.env هنگام بارگذاری تغییر کرد. دوباره تلاش کنید.',
                )
              : _copy(
                  'Could not reload .env: $error',
                  'بارگذاری دوبارهٔ .env ممکن نشد: $error',
                );
          _messageIsError = true;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving || _loadingFailed || !_hasChanges) return;
    if (_sourceConflict ||
        _sourceStamp == 'unavailable' ||
        _envFileStamp() != _sourceStamp) {
      setState(() {
        _sourceConflict = true;
        _message = _copy(
          '.env changed outside Studio. Reload it before saving.',
          '.env بیرون از Studio تغییر کرده است. پیش از ذخیره دوباره بارگذاری‌اش کنید.',
        );
        _messageIsError = true;
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
      _messageIsError = false;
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
        _message = _copy('.env saved.', '.env ذخیره شد.');
        _messageIsError = false;
      });
      widget.onDirtyChanged(false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _sourceConflict = error is _EnvFileChanged;
        _message = error is _EnvFileChanged
            ? _copy(
                '.env changed outside Studio. Reload it before saving.',
                '.env بیرون از Studio تغییر کرده است. پیش از ذخیره دوباره بارگذاری‌اش کنید.',
              )
            : _copy(
                'Could not save .env: $error',
                'ذخیرهٔ .env ممکن نشد: $error',
              );
        _messageIsError = true;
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
    final banner = ios
        ? 'ca-app-pub-3940256099942544/2934735716'
        : 'ca-app-pub-3940256099942544/6300978111';
    final interstitial = ios
        ? 'ca-app-pub-3940256099942544/4411468910'
        : 'ca-app-pub-3940256099942544/1033173712';
    final rewarded = ios
        ? 'ca-app-pub-3940256099942544/1712485313'
        : 'ca-app-pub-3940256099942544/5224354917';
    final suffix = ios ? 'IOS' : 'ANDROID';
    _controllers['ADMOB_BANNER_$suffix']!.text = banner;
    _controllers['ADMOB_INTERSTITIAL_$suffix']!.text = interstitial;
    _controllers['ADMOB_REWARDED_$suffix']!.text = rewarded;
    setState(() {
      _message = _copy(
        'Google test IDs are ready to save.',
        'شناسه‌های آزمایشی گوگل آمادهٔ ذخیره هستند.',
      );
      _messageIsError = false;
    });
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
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 640 ? 2 : 1;
            const spacing = 12.0;
            final fieldWidth = columns == 1
                ? constraints.maxWidth
                : (constraints.maxWidth - spacing) / 2;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final field in fields)
                  SizedBox(
                    width: fieldWidth,
                    child: context.zarvanUi.textField(
                      key: Key('ads-setting-${field.key}'),
                      controller: _controllers[field.key],
                      hintText: '',
                      labelText: field.labelFor(_isRtl),
                      onChanged: (_) {
                        setState(() {});
                        _reportChanges();
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final tapsellConfigured = _tapsellConfigured;
    final hasError = _sourceConflict || _loadingFailed || _messageIsError;
    final statusMessage = _loadingFailed
        ? _copy(
            'Could not read the project Ads settings: ${_loadFailure ?? ''}',
            'خواندن تنظیمات تبلیغات پروژه ممکن نشد: ${_loadFailure ?? ''}',
          )
        : _message;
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
                        _copy('Ads', 'تبلیغات'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text(
                        _copy(
                          'Project settings provided by zarvan_ads',
                          'تنظیمات پروژه از پکیج zarvan_ads',
                        ),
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
                    onPressed: _saving || _loadingFailed || !_hasChanges
                        ? null
                        : _save,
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
                              Text(_copy('Saving…', 'در حال ذخیره…')),
                            ],
                          )
                        : Text(_copy('Save .env', 'ذخیرهٔ .env')),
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
                          text: _copy(
                            'Add zarvan_ads to pubspec.yaml and run Get Packages to enable the Ads runtime integration.',
                            'برای فعال‌کردن تبلیغات، zarvan_ads را به pubspec.yaml اضافه کنید و دریافت پکیج‌ها را اجرا کنید.',
                          ),
                        ),
                      if (!_adsDependencyDeclared && !_envAssetDeclared)
                        const SizedBox(height: 10),
                      if (!_envAssetDeclared)
                        _SetupNote(
                          icon: Icons.description_outlined,
                          text: _copy(
                            'List .env under flutter.assets so the game can load these settings.',
                            'برای بارگذاری این تنظیمات در بازی، .env را زیر flutter.assets فهرست کنید.',
                          ),
                        ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (!_adsDependencyDeclared)
                            context.zarvanUi.button(
                              variant: ZarvanActionVariant.primary,
                              icon: Icons.download_outlined,
                              onPressed: () => widget.openTerminalCommand(
                                'flutter pub add zarvan_ads',
                              ),
                              child: Text(
                                _copy(
                                  'Prepare install command',
                                  'آماده‌کردن فرمان نصب',
                                ),
                              ),
                            ),
                          context.zarvanUi.button(
                            variant: ZarvanActionVariant.quiet,
                            onPressed: () =>
                                widget.openDocument('pubspec.yaml'),
                            child: Text(
                              _copy('Open pubspec', 'باز کردن pubspec'),
                            ),
                          ),
                          if (!_adsDependencyDeclared || !_envAssetDeclared)
                            context.zarvanUi.button(
                              variant: ZarvanActionVariant.quiet,
                              onPressed: _refreshProjectSetup,
                              child: Text(
                                _copy('Refresh status', 'تازه‌سازی وضعیت'),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (statusMessage != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  KeyedSubtree(
                    key: const Key('ads-settings-status'),
                    child: context.zarvanUi.badge(
                      label: statusMessage,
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
                      child: Text(
                        _copy('Reload .env', 'بارگذاری دوبارهٔ .env'),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            _section(
              'AdMob',
              _copy(
                'Empty unit IDs use Google sample ads at runtime. You can fill test IDs below before adding live units.',
                'شناسه‌های خالی در زمان اجرا از تبلیغات نمونهٔ گوگل استفاده می‌کنند. پیش از شناسه‌های واقعی، می‌توانید شناسه‌های آزمایشی را وارد کنید.',
              ),
              _admobFields,
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Wrap(
                spacing: 8,
                children: [
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    icon: Icons.android,
                    onPressed: () => _useAdMobTestIds(ios: false),
                    child: Text(
                      _copy('Android test IDs', 'شناسه‌های آزمایشی اندروید'),
                    ),
                  ),
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    icon: Icons.phone_iphone_outlined,
                    onPressed: () => _useAdMobTestIds(ios: true),
                    child: Text(_copy('iOS test IDs', 'شناسه‌های آزمایشی iOS')),
                  ),
                ],
              ),
            ),
            _section(
              'Tapsell',
              tapsellConfigured
                  ? _copy(
                      'Tapsell is configured. Keep the app key and zones aligned with the provider dashboard.',
                      'تپسل کامل تنظیم شده است. کلید و جایگاه‌ها را با پنل ارائه‌دهنده هماهنگ نگه دارید.',
                    )
                  : _copy(
                      'Add the app key and zone IDs to enable Tapsell. Empty values leave it unconfigured.',
                      'برای فعال‌کردن تپسل، کلید اپ و شناسهٔ همهٔ جایگاه‌ها را وارد کنید.',
                    ),
              _tapsellFields,
            ),
            const SizedBox(height: 12),
            Text(
              _copy(
                'Settings are written to .env. Keep .env listed as a Flutter asset, then rebuild or restart the game for its bundled configuration to refresh.',
                'تنظیمات در .env ذخیره می‌شوند. .env را در دارایی‌های Flutter نگه دارید و برای بارگذاری تنظیمات، بازی را دوباره بسازید یا اجرا کنید.',
              ),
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
  const _EnvFieldDefinition(this.key, this.label, this.labelFa);

  final String key;
  final String label;
  final String labelFa;

  String labelFor(bool isRtl) => isRtl ? labelFa : label;
}

class _EnvFileChanged implements Exception {
  const _EnvFileChanged();
}
