import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../prefs/strings.dart';
import '../project/project_open_screen.dart';
import 'asset_viewer_screen.dart';
import 'database_editor_screen.dart';

const _openFileChannel = MethodChannel('com.zarvan.asset_viewer/open_file');

/// Studio's tool launcher and the receiver for files opened by Finder.
class StudioHomeScreen extends StatefulWidget {
  const StudioHomeScreen({super.key, this.initialPath});

  final String? initialPath;

  @override
  State<StudioHomeScreen> createState() => _StudioHomeScreenState();
}

class _StudioHomeScreenState extends State<StudioHomeScreen> {
  String? _lastOpenedPath;

  @override
  void initState() {
    super.initState();
    _openFileChannel.setMethodCallHandler((call) async {
      if (call.method == 'openFile' && call.arguments is String) {
        _openAsset(call.arguments as String);
      }
    });
    unawaited(_notifyNativeReady());
    final initialPath = widget.initialPath;
    if (initialPath != null && initialPath.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openAsset(initialPath);
      });
    }
  }

  Future<void> _notifyNativeReady() async {
    try {
      await _openFileChannel.invokeMethod<void>('ready');
    } on MissingPluginException {
      // Finder's open-file bridge is optional on non-macOS runners and in tests.
    }
  }

  @override
  void dispose() {
    _openFileChannel.setMethodCallHandler(null);
    super.dispose();
  }

  void _openAsset(String path) {
    if (_lastOpenedPath == path) return;
    _lastOpenedPath = path;
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => AssetViewerScreen(initialPath: path),
          ),
        )
        .whenComplete(() {
          if (_lastOpenedPath == path) _lastOpenedPath = null;
        });
  }

  void _openTool(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Future<void> _showTools() async {
    final tool = await showDialog<String>(
      context: context,
      builder: (context) => Directionality(
        textDirection: StudioStrings.isRtl
            ? TextDirection.rtl
            : TextDirection.ltr,
        child: SimpleDialog(
          title: Text(StudioStrings.t('studio_home.tools_title')),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'assets'),
              child: ListTile(
                leading: Image.asset(
                  'assets/branding/asset_viewer_icon.png',
                  width: 36,
                  height: 36,
                  fit: BoxFit.cover,
                ),
                title: Text(StudioStrings.t('studio_home.asset_viewer')),
                subtitle: Text(
                  StudioStrings.t('studio_home.asset_viewer_help'),
                ),
              ),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 'database'),
              child: ListTile(
                leading: Image.asset(
                  'assets/branding/database_editor_icon.png',
                  width: 36,
                  height: 36,
                  fit: BoxFit.cover,
                ),
                title: Text(StudioStrings.t('studio_home.database_editor')),
                subtitle: Text(
                  StudioStrings.t('studio_home.database_editor_help'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (tool == 'assets') _openTool(const AssetViewerScreen());
    if (tool == 'database') _openTool(const DatabaseEditorScreen());
  }

  @override
  Widget build(BuildContext context) => ProjectOpenScreen(
    onOpened: (context, project) => ProjectOpenScreen.openProject(
      context,
      project,
      onOpenTools: _showTools,
    ),
    onOpenProject: (context, project) => ProjectOpenScreen.openProject(
      context,
      project,
      onOpenTools: _showTools,
    ),
    onOpenTools: _showTools,
  );
}
