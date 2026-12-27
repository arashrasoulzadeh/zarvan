import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart' show ValueListenable, compute;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/studio_ui.dart';

import '../lsp/dart_session.dart';
import '../lsp/sdk_locator.dart';
import '../debug/debug_panel.dart';
import '../debug/breakpoints.dart';
import '../lsp/edits.dart' show RenamePlan, TextEdit, applyEdits, planRename;
import 'analysis.dart';
import 'auto_close.dart';
import 'auto_indent.dart';
import 'editor_settings.dart';
import 'bracket_match.dart';
import 'completion.dart';
import 'code_flow.dart';
import 'code_flow_panel.dart';
import 'dart_highlighter.dart';
import 'json_document.dart';
import 'find_replace.dart';
import 'marks.dart';
import 'project_symbols.dart';
import '../prefs/strings.dart';
import '../prefs/shortcuts.dart';
import '../project/atomic_file.dart';
import 'folding.dart';
import '../project/document_recovery.dart';
import '../project/studio_project.dart';

Future<ProjectSymbols> _scanProjectSymbolsInIsolate(String root) =>
    Isolate.run(() => ProjectSymbols.scan(root));

typedef _CodeFlowLoadRequest = ({
  String rootPath,
  String scope,
  String filePath,
  String source,
  Map<int, String> statuses,
});

Future<List<CodeFlowFunction>> _loadCodeFlowScopeInBackground(
  _CodeFlowLoadRequest request,
) => loadCodeFlowScope(
  rootPath: request.rootPath,
  scope: request.scope,
  currentFile: request.filePath,
  currentSource: request.source,
  currentLineStatuses: request.statuses,
);

/// A request from the project workspace to move an already-mounted editor caret.
@immutable
class CodeEditorNavigationRequest {
  const CodeEditorNavigationRequest({
    required this.id,
    required this.line,
    required this.character,
  });

  final int id;
  final int line;
  final int character;
}

/// A text editor for one project file. Dart files are coloured as they are typed
/// and offer completions from the project's own names (classes, atlas ids, entity
/// names) and the engine's components. The text saved is exactly what was typed;
/// colouring and completion only change what is shown.
///
/// Saving writes through a temporary file and a rename, so a crash mid-save keeps
/// the old file. Saving does not rebuild the game.
class CodeEditorScreen extends StatefulWidget {
  final String filePath;

  /// The project the file belongs to, for discovering its names. Null means no
  /// project-specific completions.
  final String? projectRoot;

  /// Shared by editors belonging to the same project.
  final BreakpointStore? breakpoints;

  /// Lets the project keep the debugger open across document switches.
  final VoidCallback? onToggleDebugger;

  /// Flutter SDK selected in Studio tool settings.
  final String? flutterSdk;

  /// Runs the analyzer. Tests pass a fake; the app uses the default.
  final ProjectAnalyzer? analyzer;

  /// Whether to start the Dart language server for completions. Tests turn it off.
  final bool useLanguageServer;

  /// Reports whether this document has unsaved text changes to its workspace tab.
  final ValueChanged<bool>? onDirtyChanged;

  /// Prevents overwriting a file changed outside Studio until the workspace
  /// conflict banner has been resolved.
  final bool externalConflict;

  /// Rechecks the project file baseline immediately before committing a save.
  final bool Function(bool hasLocalEdits)? canSave;

  /// Receives cross-file navigation so the project can activate its document tab
  /// without replacing the editor buffer or stacking another editor route.
  final void Function(String filePath, int line, int character)? onOpenLocation;

  /// Delivers caret requests to an existing editor while it remains mounted.
  final ValueListenable<CodeEditorNavigationRequest?>? navigationRequests;

  /// Publishes this editor's text writer so project-wide edits can update its
  /// clean open buffer after the matching disk write succeeds.
  final ValueNotifier<void Function(String text)?>? workspaceTextWriter;

  /// Synchronizes already-open project documents after related files are saved.
  final void Function(Map<String, String> writtenFiles)? onRelatedFilesWritten;

  /// Whether an open project document is clean and able to accept a related edit.
  final bool Function(String filePath)? canApplyRelatedFile;

  /// Where the cursor starts, for opening a file at a result such as a reference.
  final int initialLine;
  final int initialCharacter;

  /// Fold regions to offer when there is no language server to ask (tests, offline use).
  final List<FoldingRange> staticFoldingRanges;

  /// Returns false when the host is closing or reloading this editor after the
  /// user explicitly discarded unsaved changes, preventing a resurrected draft.
  final bool Function()? shouldSaveRecoveryOnDispose;

  const CodeEditorScreen({
    super.key,
    required this.filePath,
    this.projectRoot,
    this.breakpoints,
    this.onToggleDebugger,
    this.flutterSdk,
    this.analyzer,
    this.useLanguageServer = true,
    this.onDirtyChanged,
    this.externalConflict = false,
    this.canSave,
    this.onOpenLocation,
    this.navigationRequests,
    this.workspaceTextWriter,
    this.onRelatedFilesWritten,
    this.canApplyRelatedFile,
    this.initialLine = 0,
    this.initialCharacter = 0,
    this.staticFoldingRanges = const [],
    this.shouldSaveRecoveryOnDispose,
  });

  @override
  State<CodeEditorScreen> createState() => _CodeEditorScreenState();
}

/// The line height multiplier shared by the text field and the line-number
/// gutter so a line in one lines up with the same line in the other. Font
/// size itself is a per-project setting (see [EditorSettings]), not a
/// constant, so the gutter's line height is computed from it per instance.
const _editorLineHeightMultiplier = 1.4;

class _CodeEditorScreenState extends State<CodeEditorScreen> {
  late final _breakpoints = widget.breakpoints ?? BreakpointStore(projectRoot: widget.projectRoot);
  bool _debugVisible = false;
  late final _dartExecutable = findDartBinary(
    projectRoot: widget.projectRoot,
    flutterSdk: widget.flutterSdk,
  );

  SourceBreakpoint? _breakpointAt(int line) {
    for (final point in _breakpoints.forSource(widget.filePath)) {
      if (point.line == line) return point;
    }
    return null;
  }

  Widget _breakpointMarker(int line, ThemeData theme) {
    final point = _breakpointAt(line);
    if (point == null) return const SizedBox.shrink();
    return Tooltip(
      message: point.message ?? (point.verified ? 'Verified breakpoint' : 'Breakpoint'),
      child: Icon(
        point.verified ? Icons.circle : Icons.circle_outlined,
        size: 10,
        color: theme.colorScheme.error,
      ),
    );
  }

  void _breakpointsChanged() {
    if (mounted) setState(() {});
  }
  late final TextEditingController _text;
  // Two separate controllers, not one shared: a ScrollController can only ever
  // attach to a single scroll view, so the text field's own scrolling is
  // mirrored onto the gutter's by hand instead (see _syncGutterScroll).
  final ScrollController _editorScroll = ScrollController();
  final ScrollController _gutterScroll = ScrollController();
  ProjectSymbols _symbols = const ProjectSymbols(
    classes: {},
    atlasIds: {},
    entityNames: {},
    components: {},
  );
  int _symbolScanRequest = 0;
  int _lastNavigationRequest = 0;
  late String _saved;
  String? _error;
  String? _errorDetails;
  List<AnalysisIssue>? _issues;
  final FocusNode _editorFocus = FocusNode();
  final UndoHistoryController _undoHistory = UndoHistoryController();
  int _completionIndex = 0;
  bool _completionDismissed = false;
  bool _showAllCompletions = false;
  _CodeViewMode _viewMode = _CodeViewMode.codeAndFlow;
  List<CodeFlowFunction> _flowFunctions = const [];
  List<CodeFlowGroup> _flowGroups = const [];
  CodeFlowGroup? _flowSelectedGroup;
  bool _flowOverviewLoading = false;
  bool _flowLoading = false;
  int _flowScanRequest = 0;
  Timer? _flowTimer;
  DartSession? _session;
  StreamSubscription<List<LiveDiagnostic>>? _liveSub;
  List<LiveDiagnostic>? _live;
  String? _hover;
  List<SourceLocation>? _references;
  List<DocumentSymbolEntry>? _outline;
  late List<FoldingRange> _foldingRanges = widget.staticFoldingRanges;

  /// Start lines of the folds currently collapsed, and the text they were collapsed against. A fold is a
  /// view over the text as it was when the ranges were computed, so any edit expands them all again.
  final Set<int> _collapsed = {};
  String _foldedText = '';
  List<CodeActionItem>? _quickFixes;
  int _quickFixRequest = 0;
  List<CompletionItem>? _serverItems;
  int _serverRequest = 0;
  bool _analyzing = false;
  bool _connectingServer = false;
  bool? _lastReportedDirty;
  bool _findOpen = false;
  bool _replaceOpen = false;
  bool _outlineSidebarVisible = false;
  Timer? _jsonOutlineTimer;
  Timer? _jsonValidationTimer;
  Timer? _jsonPointerTimer;
  String? _jsonPointer;
  int _jsonCursor = -2;
  bool _dockVisible = true;
  double _dockHeight = 210;
  _CodeDockPanel? _activeDockPanel;
  int _matchIndex = 0;
  final TextEditingController _findController = TextEditingController();
  final TextEditingController _replaceController = TextEditingController();
  final FocusNode _findFocus = FocusNode();

  /// The buffer's text right before the latest keystroke, so [_maybeAutoClose]
  /// can tell a single typed character apart from a paste or a programmatic
  /// edit (format, rename, completion), which must never be auto-closed.
  late String _previousText;

  EditorSettings _settings = const EditorSettings();
  EditorSettingsStore? _settingsStore;
  ProjectDocumentRecovery? _recovery;
  String? _recoveryDraft;
  Timer? _recoveryTimer;

  double get _fontSize => _settings.fontSize;
  double get _lineHeight => _fontSize * _editorLineHeightMultiplier;
  String get _indentUnit => ' ' * _settings.tabWidth;

  bool get _isDart => widget.filePath.endsWith('.dart');
  bool get _isJson => widget.filePath.toLowerCase().endsWith('.json');

  DartSession? get _readySession {
    final session = _session;
    return session != null && session.isRunning ? session : null;
  }

  void _reportLanguageRequestFailure(Object error) {
    if (!mounted) return;
    setState(
      () => _error = StudioStrings.t('code.languageRequestFailed', {
        'error': '$error',
      }),
    );
  }

  @override
  void initState() {
    super.initState();
    _breakpoints.addListener(_breakpointsChanged);
    _lastNavigationRequest = widget.navigationRequests?.value?.id ?? 0;
    widget.navigationRequests?.addListener(_onNavigationRequested);
    widget.workspaceTextWriter?.value = _acceptWorkspaceText;
    try {
      _saved = File(widget.filePath).readAsStringSync();
    } on Object catch (error) {
      _saved = '';
      _error = StudioStrings.t('code.loadFailed', {'error': '$error'});
    }
    if (widget.projectRoot != null) {
      _recovery = ProjectDocumentRecovery(
        projectRoot: widget.projectRoot!,
        filePath: widget.filePath,
      );
      final draft = _recovery!.read();
      if (draft != null && draft != _saved) _recoveryDraft = draft;
      if (draft == _saved) _recovery!.clear();
    }
    _previousText = _saved;
    _text = _isDart
        ? DartHighlightController(text: _saved)
        : _isJson
        ? JsonHighlightController(text: _saved)
        : TextEditingController(text: _saved);
    if (_isDart) _refreshFlow();
    if (_isJson) {
      _scheduleJsonValidation(immediate: true);
      _scheduleJsonPointer();
    }
    _text.addListener(_onTextChanged);
    _editorScroll.addListener(_syncGutterScroll);
    if (widget.initialLine > 0 || widget.initialCharacter > 0) {
      final start = _offsetOf(widget.initialLine, widget.initialCharacter);
      _text.selection = TextSelection.collapsed(offset: start);
    }
    final root = widget.projectRoot;
    if (root != null) {
      _settingsStore = EditorSettingsStore(root);
      _settings = _settingsStore!.read();
    }
    if (_isDart && root != null && widget.useLanguageServer) {
      _connectingServer = true;
      _startServer(root);
    }
    if (_isDart && root != null) unawaited(_loadProjectSymbols(root));
  }

  @override
  void didUpdateWidget(covariant CodeEditorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationRequests == widget.navigationRequests) return;
    oldWidget.navigationRequests?.removeListener(_onNavigationRequested);
    _lastNavigationRequest = widget.navigationRequests?.value?.id ?? 0;
    widget.navigationRequests?.addListener(_onNavigationRequested);
  }

  void _onNavigationRequested() {
    final request = widget.navigationRequests?.value;
    if (request == null || request.id == _lastNavigationRequest) return;
    _lastNavigationRequest = request.id;
    _jumpToPosition(request.line, request.character);
  }

  Future<void> _loadProjectSymbols(String root) async {
    final request = ++_symbolScanRequest;
    try {
      final symbols = await _scanProjectSymbolsInIsolate(root);
      if (!mounted || request != _symbolScanRequest) return;
      setState(() => _symbols = symbols);
    } on Object {
      // Local completion is optional; the language server can still serve names.
    }
  }

  Future<void> _quickOpen() async {
    final root = widget.projectRoot;
    if (root == null) return;
    List<String> files;
    try {
      files = await Isolate.run(() => StudioProject.open(root).codeFiles());
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (!mounted) return;
    final selected = await showDialog<String>(
      context: context,
      builder: (context) => _QuickOpenDialog(
        files: files,
        currentFile: p.relative(widget.filePath, from: root),
      ),
    );
    if (selected == null || !mounted) return;
    final path = p.normalize(p.absolute(p.join(root, selected)));
    if (p.equals(path, widget.filePath)) {
      _jumpToPosition(0, 0);
    } else if (widget.onOpenLocation case final openLocation?) {
      openLocation(path, 0, 0);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CodeEditorScreen(
            filePath: path,
            projectRoot: root,
            analyzer: widget.analyzer,
            useLanguageServer: widget.useLanguageServer,
          ),
        ),
      );
    }
  }

  void _toggleLineComment() {
    if (!_isDart) return;
    final source = _text.text;
    final selection = _text.selection;
    if (!selection.isValid) return;
    final first = selection.start.clamp(0, source.length).toInt();
    final last = selection.end.clamp(0, source.length).toInt();
    final start = source.lastIndexOf('\n', first - 1) + 1;
    final lastSelected =
        last > first &&
            last <= source.length &&
            source.substring(first, last).endsWith('\n')
        ? last - 1
        : last;
    final endAt = source.indexOf('\n', lastSelected);
    final end = endAt < 0 ? source.length : endAt;
    final lines = source.substring(start, end).split('\n');
    final nonEmpty = lines.where((line) => line.trim().isNotEmpty).toList();
    final uncomment =
        nonEmpty.isNotEmpty &&
        nonEmpty.every((line) => line.trimLeft().startsWith('//'));
    final changes = <int>[];
    final updated = <String>[];
    for (final line in lines) {
      final indent = line.length - line.trimLeft().length;
      if (uncomment) {
        final marker = line.indexOf('//', indent);
        if (marker >= 0) {
          var removeLength = 2;
          if (marker + 2 < line.length && line[marker + 2] == ' ') {
            removeLength++;
          }
          updated.add(line.replaceRange(marker, marker + removeLength, ''));
          changes.add(-removeLength);
        } else {
          updated.add(line);
          changes.add(0);
        }
      } else {
        updated.add(line.replaceRange(indent, indent, '// '));
        changes.add(3);
      }
    }
    final replacement = updated.join('\n');
    final nextText = source.replaceRange(start, end, replacement);

    int shifted(int position) {
      var delta = 0;
      var lineStart = start;
      for (var index = 0; index < lines.length; index++) {
        final lineEnd = lineStart + lines[index].length;
        if (position < lineStart) break;
        if (position <= lineEnd) {
          final indent = lines[index].length - lines[index].trimLeft().length;
          if (position >= lineStart + indent) delta += changes[index];
          break;
        }
        delta += changes[index];
        lineStart = lineEnd + 1;
      }
      return (position + delta).clamp(0, nextText.length).toInt();
    }

    _text.value = TextEditingValue(
      text: nextText,
      selection: TextSelection(
        baseOffset: shifted(selection.baseOffset),
        extentOffset: shifted(selection.extentOffset),
      ),
    );
    _editorFocus.requestFocus();
  }

  /// Starts the language server for the project and opens this file in it. If the
  /// server cannot start, completion falls back to the local list.
  Future<void> _startServer(String root) async {
    try {
      final session = await DartSession.open(
        root,
        flutterSdk: widget.flutterSdk,
      );
      if (!mounted) {
        await session.close();
        return;
      }
      session.openFile(widget.filePath, _text.text);
      _liveSub = session
          .diagnosticsFor(widget.filePath)
          .listen(
            (list) {
              if (!mounted) return;
              setState(() {
                _live = list;
                if (list.isNotEmpty) {
                  _activeDockPanel ??= _CodeDockPanel.problems;
                  _dockVisible = true;
                }
              });
              _underline(list);
              _flowTimer?.cancel();
              _flowTimer = Timer(
                const Duration(milliseconds: 180),
                _refreshFlow,
              );
            },
            onDone: () {
              if (!mounted) return;
              setState(() {
                _live = const [];
                _serverItems = null;
                _outline = null;
                _outlineSidebarVisible = false;
                _references = null;
                _quickFixes = null;
                _hover = null;
                _connectingServer = false;
                if (_activeDockPanel != _CodeDockPanel.problems) {
                  _activeDockPanel = null;
                }
              });
              _flowTimer?.cancel();
              _flowTimer = Timer(
                const Duration(milliseconds: 180),
                _refreshFlow,
              );
              _underline(const []);
            },
          );
      setState(() {
        _session = session;
        _connectingServer = false;
      });
      final ranges = await session.foldingRanges(widget.filePath);
      if (mounted) setState(() => _foldingRanges = ranges);
    } on Object {
      // Fall back to the local list; the editor works without the server.
      if (mounted) setState(() => _connectingServer = false);
    }
  }

  void _onTextChanged() {
    if (_isJson) {
      if (_text.text != _previousText) _scheduleJsonValidation();
      if (_text.text != _previousText ||
          _text.selection.baseOffset != _jsonCursor) {
        _scheduleJsonPointer();
      }
    }
    if (_isJson && _outlineSidebarVisible && _text.text != _previousText) {
      _jsonOutlineTimer?.cancel();
      _jsonOutlineTimer = Timer(const Duration(milliseconds: 250), () {
        if (mounted && _outlineSidebarVisible) {
          setState(() => _outline = _jsonSymbols());
        }
      });
    }
    _scheduleRecovery();
    _syncFolds();
    _session?.change(widget.filePath, _text.text);
    _scheduleFoldRefresh();
    setState(() {
      _completionIndex = 0;
      _completionDismissed = false;
      _showAllCompletions = false;
      _serverItems = null;
    });
    _flowTimer?.cancel();
    _flowTimer = Timer(const Duration(milliseconds: 220), _refreshFlow);
    _requestServerCompletions();
    _updateSearchHighlights();
    _updateBracketHighlight();
    _maybeAutoClose();
  }

  Future<void> _refreshFlow() async {
    if (!_isDart) return;
    final selectedGroup = _flowSelectedGroup;
    if (selectedGroup != null) {
      if (selectedGroup.scope == 'Project') {
        await _openFlowGroup(selectedGroup);
      }
      return;
    }
    if (_flowGroups.isNotEmpty || _flowOverviewLoading) return;
    final request = ++_flowScanRequest;
    _flowOverviewLoading = true;
    if (mounted) setState(() {});
    try {
      final groups = await loadCodeFlowOverview(
        widget.projectRoot ?? p.dirname(widget.filePath),
      );
      if (!mounted || request != _flowScanRequest) return;
      setState(() {
        _flowGroups = groups;
        _flowOverviewLoading = false;
      });
    } on Object catch (error) {
      if (mounted && request == _flowScanRequest) {
        setState(() {
          _flowOverviewLoading = false;
          _error = StudioStrings.t('code.flowLoadFailed', {
            'error': '$error'.split('\n').first,
          });
        });
        _errorDetails = '$error';
      }
    }
  }

  Future<void> _openFlowGroup(CodeFlowGroup group) async {
    final request = ++_flowScanRequest;
    final statuses = <int, String>{
      for (final diagnostic in _live ?? const <LiveDiagnostic>[])
        diagnostic.line: diagnostic.isError ? 'error' : 'warning',
    };
    setState(() {
      _flowSelectedGroup = group;
      _flowFunctions = const [];
      _flowLoading = true;
    });
    try {
      final functions = await compute(_loadCodeFlowScopeInBackground, (
        rootPath: group.rootPath,
        scope: group.scope,
        filePath: widget.filePath,
        source: _text.text,
        statuses: statuses,
      ));
      if (!mounted || request != _flowScanRequest) return;
      setState(() => _flowFunctions = functions);
    } on Object catch (error) {
      if (mounted && request == _flowScanRequest) {
        final shortError = '$error'.split('\n').first;
        setState(() {
          _error = StudioStrings.t('code.flowLoadFailed', {
            'error': shortError.length > 180
                ? '${shortError.substring(0, 177)}…'
                : shortError,
          });
        });
        _errorDetails = '$error';
      }
    } finally {
      if (mounted && request == _flowScanRequest) {
        setState(() => _flowLoading = false);
      }
    }
  }

  void _openFlowLocation(String filePath, int line) {
    if (p.equals(
      p.normalize(p.absolute(filePath)),
      p.normalize(p.absolute(widget.filePath)),
    )) {
      _jumpToPosition(line, 0);
      _editorFocus.requestFocus();
      return;
    }
    if (widget.onOpenLocation case final openLocation?) {
      openLocation(filePath, line, 0);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CodeEditorScreen(
            filePath: filePath,
            projectRoot: widget.projectRoot,
            analyzer: widget.analyzer,
            useLanguageServer: widget.useLanguageServer,
          ),
        ),
      );
    }
  }

  Future<void> _goToJsonPointer() async {
    var pointer = '';
    String? error;
    final rtl = StudioStrings.isRtl;
    final offset = await showDialog<int>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          void navigate() {
            if (validateJson(_text.text) != null) {
              setDialogState(
                () => error = rtl
                    ? 'ابتدا خطای JSON را برطرف کنید'
                    : 'Fix JSON syntax before navigating',
              );
              return;
            }
            final target = jsonOffsetForPointer(_text.text, pointer);
            if (target == null) {
              setDialogState(
                () => error = rtl
                    ? 'مسیر نامعتبر است یا وجود ندارد'
                    : 'Invalid or missing JSON Pointer',
              );
              return;
            }
            Navigator.of(dialogContext).pop(target);
          }

          return AlertDialog(
            title: Text(rtl ? 'رفتن به مسیر JSON' : 'Go to JSON Pointer'),
            content: TextFormField(
              autofocus: true,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                hintText: '/items/0',
                helperText: rtl
                    ? 'مسیر خالی به ریشه می‌رود'
                    : 'Leave empty for the root',
                errorText: error,
              ),
              onChanged: (value) {
                pointer = value;
                if (error != null) setDialogState(() => error = null);
              },
              onFieldSubmitted: (_) => navigate(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(StudioStrings.t('common.cancel')),
              ),
              FilledButton(
                onPressed: navigate,
                child: Text(rtl ? 'رفتن' : 'Go'),
              ),
            ],
          );
        },
      ),
    );
    if (offset == null || !mounted) return;
    _text.selection = TextSelection.collapsed(offset: offset);
    _editorFocus.requestFocus();
  }

  Future<void> _copyJsonPointer() async {
    final pointer = jsonPointerAtOffset(_text.text, _text.selection.baseOffset);
    final rtl = StudioStrings.isRtl;
    if (pointer != null) {
      await Clipboard.setData(ClipboardData(text: pointer));
    }
    if (!mounted) return;
    final message = pointer == null
        ? (rtl
              ? 'ابتدا خطای JSON را برطرف کنید'
              : 'Fix JSON syntax before copying a pointer')
        : pointer.isEmpty
        ? (rtl ? 'مسیر ریشه کپی شد' : 'Root JSON Pointer copied')
        : (rtl ? 'مسیر کپی شد: $pointer' : 'JSON Pointer copied: $pointer');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyErrorText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(StudioStrings.t('code.errorCopied'))),
    );
  }

  void _scheduleRecovery() {
    final recovery = _recovery;
    if (recovery == null) return;
    if (!_dirty) {
      _recoveryTimer?.cancel();
      _recoveryTimer = null;
      recovery.clear();
      return;
    }
    if (_recoveryTimer?.isActive ?? false) return;
    _recoveryTimer = Timer(const Duration(seconds: 2), () {
      _recoveryTimer = null;
      if (mounted && _dirty) {
        final saved = recovery.write(_text.text);
        if (!saved) {
          setState(() => _error = StudioStrings.t('code.recoverySaveFailed'));
        } else if (_error?.startsWith(
              StudioStrings.t('code.recoverySaveFailedShort'),
            ) ??
            false) {
          setState(() => _error = null);
        }
      }
    });
  }

  void _restoreRecoveryDraft() {
    final draft = _recoveryDraft;
    if (draft == null) return;
    setState(() {
      _recoveryDraft = null;
      _text.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
    });
  }

  void _discardRecoveryDraft() {
    _recovery?.clear();
    setState(() => _recoveryDraft = null);
  }

  /// Keeps the folds honest: an edit invalidates every fold (their line numbers describe the old text), and a
  /// caret that lands inside hidden text opens the fold it is in, since the player could not see what they
  /// were typing into.
  void _syncFolds() {
    if (_collapsed.isEmpty) return;
    if (_text.text != _foldedText) {
      _collapsed.clear();
      _applyFolds();
      return;
    }
    final hidden = hiddenRangesFor(_text.text, _foldingRanges, _collapsed);
    final caret = _text.selection.baseOffset;
    if (caret < 0 || !insideHidden(hidden, caret)) return;
    final line = '\n'.allMatches(_text.text.substring(0, caret)).length;
    _collapsed.removeWhere((start) {
      final r = _foldingRanges.firstWhere((r) => r.startLine == start);
      return line > r.startLine && line <= r.endLine;
    });
    _applyFolds();
  }

  Timer? _foldRefresh;

  /// Asks the server for fresh fold regions shortly after typing stops, so the indicators describe the text
  /// as it is now (the ones from before the edit point at the wrong lines).
  void _scheduleFoldRefresh() {
    final session = _readySession;
    if (session == null) return;
    _foldRefresh?.cancel();
    _foldRefresh = Timer(const Duration(milliseconds: 600), () async {
      try {
        final ranges = await session.foldingRanges(widget.filePath);
        if (mounted) setState(() => _foldingRanges = ranges);
      } on Object {
        // Keep the old indicators; the next edit retries.
      }
    });
  }

  /// Pushes the collapsed folds to the highlighter (non-Dart files have no folding).
  void _applyFolds() {
    final highlighter = _text;
    _foldedText = _text.text;
    if (highlighter is DartHighlightController) {
      highlighter.folded = hiddenRangesFor(
        _text.text,
        _foldingRanges,
        _collapsed,
      );
    }
  }

  /// Collapses or expands the fold that starts on [line].
  void _toggleFold(int line) {
    setState(() {
      if (!_collapsed.remove(line)) _collapsed.add(line);
      _applyFolds();
    });
  }

  /// Auto-closes a bracket or quote just typed, or types through one already
  /// auto-closed, by diffing against [_previousText] (see [autoCloseResult]).
  /// Mutating `_text.value` here re-enters this listener once more, but with
  /// [_previousText] already updated to match, so that nested call's own diff
  /// finds nothing to do and the recursion stops there.
  void _maybeAutoClose() {
    final previous = _previousText;
    final cursor = _text.selection.baseOffset;
    _previousText = _text.text;
    if (cursor < 0) return;
    final result = autoCloseResult(previous, _text.text, cursor);
    if (result == null) return;
    final (newText, newCursor) = result;
    _previousText = newText;
    _text.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }

  /// Replaces a default Enter with one that matches the current line's
  /// indentation (see [indentedNewline]).
  void _insertIndentedNewline() {
    final cursor = _text.selection.baseOffset.clamp(0, _text.text.length);
    final (newText, newCursor) = indentedNewline(
      _text.text,
      cursor,
      indentUnit: _indentUnit,
    );
    _text.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }

  /// Highlights the bracket at the cursor and the one it pairs with. Does
  /// nothing for a non-Dart file, which has no highlighter to mark.
  void _updateBracketHighlight() {
    final highlighter = _text;
    if (highlighter is! DartHighlightController) return;
    final cursor = _text.selection.baseOffset;
    if (cursor < 0) {
      highlighter.bracketMarks = const [];
      return;
    }
    final found = matchingBracket(_text.text, cursor);
    if (found == null) {
      highlighter.bracketMarks = const [];
      return;
    }
    final (at, pair) = found;
    highlighter.bracketMarks = [
      TextMark(at, at + 1, kind: MarkKind.bracket),
      TextMark(pair, pair + 1, kind: MarkKind.bracket),
    ];
  }

  /// Asks the server for completions at the cursor. A reply that arrives after the
  /// text has moved on is ignored, so an old list never replaces a newer one.
  Future<void> _requestServerCompletions() async {
    final session = _readySession;
    if (session == null || !_isDart) {
      return;
    }
    final request = ++_serverRequest;
    final offset = _text.selection.baseOffset;
    if (offset < 0) {
      return;
    }
    final before = _text.text.substring(0, offset);
    final line = '\n'.allMatches(before).length;
    final character = offset - (before.lastIndexOf('\n') + 1);
    try {
      final items = await session.completionsAt(
        widget.filePath,
        line,
        character,
      );
      if (!mounted || request != _serverRequest) {
        return;
      }
      setState(() {
        _serverItems = [
          for (final item in items)
            CompletionItem(
              item.insertText,
              item.kind,
              label: item.label,
              detail: item.detail,
              filterText: item.filterText,
              sortText: item.sortText,
              textEdits: [
                for (final edit in item.textEdits)
                  CompletionTextEdit(
                    _offsetOf(edit.startLine, edit.startCharacter),
                    _offsetOf(edit.endLine, edit.endCharacter),
                    edit.newText,
                  ),
              ],
            ),
        ];
      });
    } on Object {
      // A failed request leaves the local list in place.
    }
  }

  @override
  void dispose() {
    _breakpoints.removeListener(_breakpointsChanged);
    if (widget.breakpoints == null) _breakpoints.dispose();
    _symbolScanRequest++;
    _recoveryTimer?.cancel();
    _jsonOutlineTimer?.cancel();
    _jsonValidationTimer?.cancel();
    _jsonPointerTimer?.cancel();
    _flowTimer?.cancel();
    if (widget.shouldSaveRecoveryOnDispose?.call() ?? true) {
      if (_dirty) _recovery?.write(_text.text);
    } else {
      _recovery?.clear();
    }
    _liveSub?.cancel();
    widget.navigationRequests?.removeListener(_onNavigationRequested);
    if (widget.workspaceTextWriter?.value == _acceptWorkspaceText) {
      widget.workspaceTextWriter?.value = null;
    }
    _session?.closeFile(widget.filePath);
    _session?.close();
    _foldRefresh?.cancel();
    _text.removeListener(_onTextChanged);
    _text.dispose();
    _editorFocus.dispose();
    _undoHistory.dispose();
    _findController.dispose();
    _replaceController.dispose();
    _findFocus.dispose();
    _editorScroll.removeListener(_syncGutterScroll);
    _editorScroll.dispose();
    _gutterScroll.dispose();
    super.dispose();
  }

  /// Mirrors the text field's scroll offset onto the gutter's own controller,
  /// clamped to what the gutter can actually scroll (it may be shorter or
  /// taller than the text field by a line or two).
  void _syncGutterScroll() {
    if (!_editorScroll.hasClients || !_gutterScroll.hasClients) return;
    final max = _gutterScroll.position.maxScrollExtent;
    _gutterScroll.jumpTo(_editorScroll.offset.clamp(0, max));
  }

  bool get _dirty => _text.text != _saved;

  void _acceptWorkspaceText(String updatedText) {
    if (!mounted) return;
    _saved = updatedText;
    _previousText = updatedText;
    _recovery?.clear();
    _text.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(
        offset: _text.selection.baseOffset.clamp(0, updatedText.length),
      ),
    );
    setState(() {
      _error = null;
      _recoveryDraft = null;
    });
  }

  void _reportDirty() {
    final callback = widget.onDirtyChanged;
    final current = _dirty;
    if (callback == null || _lastReportedDirty == current) return;
    _lastReportedDirty = current;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _lastReportedDirty == current) {
        widget.onDirtyChanged?.call(current);
      }
    });
  }

  /// The identifier being typed right before the cursor, or '' when there is none.
  String get _wordBeforeCursor {
    final cursor = _text.selection.baseOffset;
    if (cursor < 0) return '';
    final before = _text.text.substring(0, cursor);
    final match = RegExp(r'[A-Za-z_]\w*$').firstMatch(before);
    return match?.group(0) ?? '';
  }

  /// Handles keys while the completion list is open: arrows move the selection, Enter
  /// or Tab accepts it, and Escape closes the list. Other keys type as usual.
  KeyEventResult _onEditorKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      final keyboard = HardwareKeyboard.instance;
      final command = keyboard.isControlPressed || keyboard.isMetaPressed;
      if (keyboard.isShiftPressed &&
          event.logicalKey == LogicalKeyboardKey.f12) {
        _showReferences();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.f12) {
        _goToDefinition();
        return KeyEventResult.handled;
      }
      if (!keyboard.isShiftPressed &&
          event.logicalKey == LogicalKeyboardKey.f2) {
        _renameSymbol();
        return KeyEventResult.handled;
      }
      if (command && event.logicalKey == LogicalKeyboardKey.keyK) {
        _showHover();
        return KeyEventResult.handled;
      }
      if (command && event.logicalKey == LogicalKeyboardKey.keyG) {
        _goToLine();
        return KeyEventResult.handled;
      }
      if (command && event.logicalKey == LogicalKeyboardKey.space) {
        setState(() {
          _showAllCompletions = true;
          _completionDismissed = false;
          _completionIndex = 0;
        });
        _requestServerCompletions();
        return KeyEventResult.handled;
      }
      if (command && event.logicalKey == LogicalKeyboardKey.slash) {
        _toggleLineComment();
        return KeyEventResult.handled;
      }
      if (command && event.logicalKey == LogicalKeyboardKey.period) {
        _showQuickFixes();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyF &&
          keyboard.isAltPressed &&
          keyboard.isShiftPressed) {
        _format();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter &&
          !command &&
          !keyboard.isShiftPressed &&
          _completionItems().isEmpty) {
        _insertIndentedNewline();
        return KeyEventResult.handled;
      }
    }
    final items = _completionItems();
    if (items.isEmpty || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() => _completionIndex = (_completionIndex + 1) % items.length);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _completionIndex =
            (_completionIndex - 1 + items.length) % items.length,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.tab) {
      _complete(items[_completionIndex.clamp(0, items.length - 1)]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      setState(() => _completionDismissed = true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// The suggestions for the word at the cursor, or none in a non-Dart file or
  /// after Escape closed the list.
  List<CompletionItem> _completionItems() {
    if (!_isDart || _completionDismissed) {
      return const [];
    }
    final word = _wordBeforeCursor;
    final server = _serverItems;
    final cursor = _text.selection.baseOffset;
    final beforeCursor = cursor > 0 ? _text.text.substring(0, cursor) : '';
    final memberContext = beforeCursor.trimRight().endsWith('.');
    if (server != null &&
        (word.isNotEmpty || _showAllCompletions || memberContext)) {
      return _rankedByMatch(server, word);
    }
    return completionsFor(word, _symbols);
  }

  /// The items matching [word], case-insensitively, ranked the way an IDE's list
  /// is: a name that starts with what was typed comes before one that merely
  /// contains it, and among ties the shorter (closer) name comes first.
  List<CompletionItem> _rankedByMatch(List<CompletionItem> items, String word) {
    final needle = word.toLowerCase();
    final matches = [
      for (final item in items)
        if (needle.isEmpty ||
            item.filterText?.toLowerCase().contains(needle) == true ||
            item.name.toLowerCase().contains(needle))
          item,
    ];
    matches.sort((a, b) {
      final aStarts = a.name.toLowerCase().startsWith(needle);
      final bStarts = b.name.toLowerCase().startsWith(needle);
      if (aStarts != bStarts) return aStarts ? -1 : 1;
      final bySortText = (a.sortText ?? '').compareTo(b.sortText ?? '');
      if (bySortText != 0 && (a.sortText != null || b.sortText != null)) {
        return bySortText;
      }
      return a.name.length.compareTo(b.name.length);
    });
    return matches;
  }

  /// Jumps to where the symbol under the cursor is declared. A declaration in this
  /// file moves the cursor; one in another file opens that file.
  Future<void> _goToDefinition() async {
    final session = _readySession;
    if (session == null) return;
    final offset = _text.selection.baseOffset;
    if (offset < 0) return;
    final before = _text.text.substring(0, offset);
    final line = '\n'.allMatches(before).length;
    final character = offset - (before.lastIndexOf('\n') + 1);
    SourceLocation? target;
    try {
      target = await session.definitionAt(widget.filePath, line, character);
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (target == null || !mounted) return;
    final location = target;
    if (p.equals(location.path, widget.filePath)) {
      _jumpToPosition(location.line, location.character);
    } else if (widget.onOpenLocation case final openLocation?) {
      openLocation(location.path, location.line, location.character);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CodeEditorScreen(
            filePath: location.path,
            projectRoot: widget.projectRoot,
            analyzer: widget.analyzer,
            useLanguageServer: widget.useLanguageServer,
          ),
        ),
      );
    }
  }

  /// The identifier touching the cursor: the letters/digits/underscore run the
  /// cursor is inside or right after. Used to prefill the rename dialog.
  String _identifierAtCursor() {
    final offset = _text.selection.baseOffset.clamp(0, _text.text.length);
    final text = _text.text;
    var start = offset;
    while (start > 0 && RegExp(r'\w').hasMatch(text[start - 1])) {
      start--;
    }
    var end = offset;
    while (end < text.length && RegExp(r'\w').hasMatch(text[end])) {
      end++;
    }
    return text.substring(start, end);
  }

  /// Renames the symbol at the cursor: asks for the new name, applies the server's
  /// edits to this buffer (undoable, unsaved until the file is saved), and asks
  /// before writing the edits in other files to disk.
  Future<void> _renameSymbol() async {
    final session = _readySession;
    if (session == null) return;
    final current = _identifierAtCursor();
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(initialName: current),
    );
    if (newName == null || newName.isEmpty || newName == current || !mounted) {
      return;
    }

    final (line, character) = _cursorPosition();
    Map<String, List<TextEdit>> grouped;
    try {
      grouped = await session.renameAt(
        widget.filePath,
        line,
        character,
        newName,
      );
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (!mounted || grouped.isEmpty) return;
    final plan = planRename(grouped, widget.filePath, _text.text);

    if (plan.otherFiles.isNotEmpty) {
      final applied = await _confirmAndWriteOthers(plan, session);
      if (!applied || !mounted) return;
    }
    if (plan.currentFileText != null) {
      _text.value = TextEditingValue(text: plan.currentFileText!);
    }
  }

  /// Shows the files a rename would also change, then writes them atomically.
  /// The current buffer is changed only after this succeeds, so cancelling or
  /// failing the project-wide part never leaves a half-applied rename.
  Future<bool> _confirmAndWriteOthers(
    RenamePlan plan,
    DartSession session,
  ) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(StudioStrings.t('code.applyEditsOthersTitle')),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final path in plan.otherFiles.keys)
                    Text(
                      p.basename(path),
                      key: Key('rename-file-${p.basename(path)}'),
                    ),
                ],
              ),
            ),
            actions: [
              context.zarvanUi.button(
                variant: ZarvanActionVariant.quiet,
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(StudioStrings.t('common.cancel')),
              ),
              KeyedSubtree(
                key: const Key('rename-apply'),
                child: context.zarvanUi.button(
                  variant: ZarvanActionVariant.primary,
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(StudioStrings.t('code.apply')),
                ),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return false;

    final originals = <String, String>{};
    final replacements = <String, String>{};
    try {
      for (final entry in plan.otherFiles.entries) {
        final file = File(entry.key);
        if (!file.existsSync()) {
          setState(
            () => _error = StudioStrings.t('code.renameFileMissing', {
              'file': p.basename(entry.key),
            }),
          );
          return false;
        }
        final original = file.readAsStringSync();
        final openText = session.openDocumentText(entry.key);
        if (openText != null &&
            widget.canApplyRelatedFile != null &&
            !widget.canApplyRelatedFile!(entry.key)) {
          setState(
            () => _error = StudioStrings.t('code.renameFileChanged', {
              'file': p.basename(entry.key),
            }),
          );
          return false;
        }
        if (openText != null && openText != original) {
          setState(
            () => _error = StudioStrings.t('code.renameFileChanged', {
              'file': p.basename(entry.key),
            }),
          );
          return false;
        }
        originals[entry.key] = original;
        replacements[entry.key] = applyEdits(original, entry.value);
      }
    } on Object catch (error) {
      setState(
        () => _error = StudioStrings.t('code.renameApplyFailed', {
          'error': '$error',
        }),
      );
      return false;
    }

    final written = <String>[];
    try {
      for (final entry in replacements.entries) {
        writeTextAtomically(File(entry.key), entry.value);
        written.add(entry.key);
      }
      widget.onRelatedFilesWritten?.call(replacements);
      return true;
    } on Object catch (error) {
      var rollbackFailed = false;
      for (final path in written.reversed) {
        try {
          writeTextAtomically(File(path), originals[path]!);
        } on Object {
          rollbackFailed = true;
        }
      }
      if (mounted) {
        setState(
          () => _error = StudioStrings.t('code.renameApplyFailed', {
            'error': '$error${rollbackFailed ? ' (rollback incomplete)' : ''}',
          }),
        );
      }
      return false;
    }
  }

  /// Lists every use of the symbol at the cursor, across the project. Tapping one
  /// opens its file at that line.
  Future<void> _showReferences() async {
    final session = _readySession;
    if (session == null) return;
    final (line, character) = _cursorPosition();
    List<SourceLocation> found;
    try {
      found = await session.referencesAt(widget.filePath, line, character);
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (!mounted) return;
    setState(() {
      _references = found;
      _activeDockPanel = _CodeDockPanel.references;
      _dockVisible = true;
    });
  }

  void _scheduleJsonPointer() {
    _jsonCursor = _text.selection.baseOffset;
    _jsonPointerTimer?.cancel();
    _jsonPointerTimer = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      final pointer = jsonPointerAtOffset(_text.text, _jsonCursor);
      if (pointer != _jsonPointer) setState(() => _jsonPointer = pointer);
    });
  }

  void _navigateJsonPointer(String pointer) {
    final offset = jsonOffsetForPointer(_text.text, pointer);
    if (offset == null) return;
    _text.selection = TextSelection.collapsed(offset: offset);
    _editorFocus.requestFocus();
  }

  Widget _jsonBreadcrumbs(BuildContext context, String pointer) {
    final theme = Theme.of(context);
    final crumbs = jsonPointerCrumbs(pointer);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < crumbs.length; i++) ...[
              if (i > 0)
                Icon(
                  Icons.chevron_right,
                  size: 13,
                  color: theme.colorScheme.outline,
                ),
              Tooltip(
                message: crumbs[i].pointer.isEmpty ? 'Root' : crumbs[i].pointer,
                child: InkWell(
                  key: ValueKey('json-crumb-${crumbs[i].pointer}'),
                  onTap: () => _navigateJsonPointer(crumbs[i].pointer),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 3,
                    ),
                    child: Text(
                      i == 0
                          ? (StudioStrings.isRtl ? 'ریشه' : 'Root')
                          : crumbs[i].label.isEmpty
                          ? '""'
                          : crumbs[i].label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: i == crumbs.length - 1
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _scheduleJsonValidation({bool immediate = false}) {
    _jsonValidationTimer?.cancel();
    _jsonValidationTimer = Timer(
      immediate ? Duration.zero : const Duration(milliseconds: 300),
      () {
        if (!mounted) return;
        final issue = validateJson(_text.text);
        final diagnostics = <LiveDiagnostic>[
          if (issue != null)
            LiveDiagnostic(
              line: issue.line,
              character: issue.column,
              endLine: issue.line,
              endCharacter: issue.column + 1,
              severity: 1,
              message: issue.message,
            ),
        ];
        setState(() => _live = diagnostics);
        _underline(diagnostics);
      },
    );
  }

  /// Lists the file's classes/methods/fields. Tapping one moves the cursor
  /// there. Toggling it closed again when it's already open, rather than
  /// re-requesting it, matches how the hover/references/quick-fix panels
  /// each already behave.
  List<DocumentSymbolEntry> _jsonSymbols() => [
    for (final entry in jsonOutline(_text.text))
      DocumentSymbolEntry(
        entry.name,
        'property',
        entry.line,
        entry.column,
        entry.depth,
      ),
  ];

  Future<void> _toggleOutline() async {
    if (_outlineSidebarVisible) {
      setState(() => _outlineSidebarVisible = false);
      return;
    }
    if (_isJson) {
      setState(() {
        _outline = _jsonSymbols();
        _outlineSidebarVisible = true;
      });
      return;
    }
    if (_outline != null) {
      setState(() => _outlineSidebarVisible = true);
      return;
    }
    final session = _readySession;
    if (session == null) return;
    List<DocumentSymbolEntry> found;
    try {
      found = await session.documentSymbols(widget.filePath);
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (!mounted) return;
    setState(() {
      _outline = found;
      _outlineSidebarVisible = true;
    });
  }

  void _openReference(SourceLocation at) {
    if (p.equals(at.path, widget.filePath)) {
      _jumpToPosition(at.line, at.character);
      return;
    }
    if (widget.onOpenLocation case final openLocation?) {
      openLocation(at.path, at.line, at.character);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CodeEditorScreen(
          filePath: at.path,
          projectRoot: widget.projectRoot,
          analyzer: widget.analyzer,
          useLanguageServer: widget.useLanguageServer,
          initialLine: at.line,
          initialCharacter: at.character,
        ),
      ),
    );
  }

  /// Lists the analyzer's fixes for the cursor's line: both quick fixes for a
  /// problem there and refactoring assists. The nearby diagnostics are sent as
  /// context, which is how the server matches a fix to the right problem.
  Future<void> _showQuickFixes() async {
    final session = _readySession;
    if (session == null) return;
    final request = ++_quickFixRequest;
    final (line, character) = _cursorPosition();
    final diagnostics = session
        .rawDiagnosticsFor(widget.filePath)
        .where((d) => (d['range']['start']['line'] as int) == line)
        .toList();
    List<CodeActionItem> found;
    try {
      found = await session.codeActionsAt(
        widget.filePath,
        line,
        character,
        diagnosticsJson: diagnostics,
      );
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (!mounted || request != _quickFixRequest) return;
    setState(() {
      _quickFixes = found.isEmpty ? null : found;
      if (found.isNotEmpty) {
        _activeDockPanel = _CodeDockPanel.quickFixes;
        _dockVisible = true;
      } else {
        if (_activeDockPanel == _CodeDockPanel.quickFixes) {
          _activeDockPanel = null;
        }
        _dockVisible = _availableDockPanels.isNotEmpty;
      }
    });
  }

  /// Runs a quick fix: applies it to this buffer if it touches this file, and asks
  /// before writing any edits it makes in other files.
  Future<void> _applyQuickFix(CodeActionItem item) async {
    final session = _readySession;
    if (session == null) return;
    setState(() {
      _quickFixes = null;
      if (_activeDockPanel == _CodeDockPanel.quickFixes) {
        _activeDockPanel = null;
      }
    });
    Map<String, List<TextEdit>> grouped;
    try {
      grouped = await session.applyCodeAction(item);
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (!mounted || grouped.isEmpty) return;
    final plan = planRename(grouped, widget.filePath, _text.text);
    if (plan.otherFiles.isNotEmpty) {
      final applied = await _confirmAndWriteOthers(plan, session);
      if (!applied || !mounted) return;
    }
    if (plan.currentFileText != null) {
      _text.value = TextEditingValue(text: plan.currentFileText!);
    }
  }

  /// Shows what the server knows about the symbol at the cursor: its type and its
  /// documentation. Nothing is shown when the server has nothing for that spot.
  Future<void> _showHover() async {
    final session = _readySession;
    if (session == null) return;
    final (line, character) = _cursorPosition();
    String? text;
    try {
      text = await session.hoverAt(widget.filePath, line, character);
    } on Object catch (error) {
      _reportLanguageRequestFailure(error);
      return;
    }
    if (!mounted) return;
    setState(() {
      _hover = text ?? StudioStrings.t('code.nothingToShow');
      _activeDockPanel = _CodeDockPanel.hover;
      _dockVisible = true;
    });
  }

  /// The cursor as a 0-based line and character, the way the server counts.
  (int, int) _cursorPosition() {
    final offset = _text.selection.baseOffset.clamp(0, _text.text.length);
    final before = _text.text.substring(0, offset);
    final line = '\n'.allMatches(before).length;
    final character = offset - (before.lastIndexOf('\n') + 1);
    return (line, character);
  }

  /// Formats the file with the language server, as one undoable edit: the whole
  /// formatted text replaces the old one, and the file is marked changed until saved.
  Future<bool> _format() async {
    if (_isJson) {
      try {
        final formatted =
            '${const JsonEncoder.withIndent('  ').convert(jsonDecode(_text.text))}\n';
        if (formatted != _text.text) {
          _text.value = TextEditingValue(
            text: formatted,
            selection: TextSelection.collapsed(
              offset: _text.selection.baseOffset.clamp(0, formatted.length),
            ),
          );
        }
        if (mounted) setState(() => _error = null);
        return true;
      } on FormatException catch (error) {
        if (mounted) {
          setState(
            () => _error = StudioStrings.t('code.formatFailed', {
              'error': '$error',
            }),
          );
        }
        return false;
      }
    }
    final session = _readySession;
    if (session == null) {
      if (mounted) {
        setState(() => _error = StudioStrings.t('code.formatUnavailable'));
      }
      return false;
    }
    try {
      final formatted = await session.formatted(widget.filePath, _text.text);
      if (!mounted) return false;
      if (formatted == null || formatted == _text.text) return true;
      _text.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(
          offset: _text.selection.baseOffset.clamp(0, formatted.length),
        ),
      );
      return true;
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = StudioStrings.t('code.formatFailed', {
            'error': '$error',
          }),
        );
      }
      return false;
    }
  }

  int _offsetOf(int line, int character) {
    var offset = 0;
    var current = 0;
    final text = _text.text;
    while (current < line && offset < text.length) {
      if (text.codeUnitAt(offset) == 10) current++;
      offset++;
    }
    return (offset + character).clamp(0, text.length);
  }

  void _jumpToPosition(int line, int character) {
    var offset = 0;
    var current = 0;
    final text = _text.text;
    while (current < line && offset < text.length) {
      if (text.codeUnitAt(offset) == 10) current++;
      offset++;
    }
    final target = (offset + character).clamp(0, text.length);
    _text.selection = TextSelection.collapsed(offset: target);
  }

  Future<void> _goToLine() async {
    final currentLine = _cursorPosition().$1 + 1;
    final lineCount = '\n'.allMatches(_text.text).length + 1;
    final target = await showDialog<int>(
      context: context,
      builder: (context) =>
          _GoToLineDialog(currentLine: currentLine, lineCount: lineCount),
    );
    if (target == null || !mounted) return;
    _jumpToPosition(target - 1, 0);
    _editorFocus.requestFocus();
  }

  void _complete(CompletionItem item) {
    final cursor = _text.selection.baseOffset;
    final word = _wordBeforeCursor;
    final fallbackStart = cursor - word.length;
    final edits = item.textEdits.isEmpty
        ? [CompletionTextEdit(fallbackStart, cursor, item.name)]
        : item.textEdits;
    final primary = edits.first;
    final expanded = _expandCompletionSnippet(primary.newText);
    final normalizedEdits = [
      CompletionTextEdit(primary.start, primary.end, expanded.text),
      for (final edit in edits.skip(1)) edit,
    ]..sort((a, b) => b.start.compareTo(a.start));
    var updated = _text.text;
    var target = primary.start + expanded.cursorOffset;
    for (final edit in normalizedEdits) {
      final start = edit.start.clamp(0, updated.length);
      final end = edit.end.clamp(start, updated.length);
      updated = updated.replaceRange(start, end, edit.newText);
      if (start < target) target += edit.newText.length - (end - start);
    }
    _text.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: target.clamp(0, updated.length),
      ),
    );
    // The text listener reopens the list on any text change, so this runs after it.
    setState(() => _completionDismissed = true);
  }

  ({String text, int cursorOffset}) _expandCompletionSnippet(String value) {
    var cursor = -1;
    var text = value.replaceAllMapped(RegExp(r'\$\{(\d+):([^}]*)\}|\$(\d+)'), (
      match,
    ) {
      final index = int.tryParse(match[1] ?? match[3] ?? '1') ?? 1;
      final content = match[2] ?? '';
      if (index == 0) cursor = (match.start + content.length);
      return content;
    });
    if (cursor < 0) cursor = text.length;
    // Remove escaped snippet markers while retaining their displayed character.
    text = text.replaceAll(r'\$', r'$');
    return (text: text, cursorOffset: cursor.clamp(0, text.length));
  }

  /// Runs the Dart analyzer on the project and keeps the findings for this file. The
  /// analyzer reads the saved files, so unsaved edits are saved first.
  Future<void> _analyze() async {
    final root = widget.projectRoot;
    if (root == null || _analyzing) {
      return;
    }
    if (_dirty) {
      await _save();
      if (!mounted || _dirty) return;
    }
    setState(() => _analyzing = true);
    try {
      final all = await (widget.analyzer ?? ProjectAnalyzer()).analyze(root);
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _issues = [
          for (final issue in all)
            if (p.equals(issue.file, widget.filePath)) issue,
        ];
        _activeDockPanel = _CodeDockPanel.problems;
        _dockVisible = true;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _analyzing = false;
        _error = StudioStrings.t('code.analysisFailed', {'error': '$error'});
      });
    }
  }

  /// Underlines each live problem in the text, from where it starts to where it ends.
  void _underline(List<LiveDiagnostic> diagnostics) {
    final highlighter = _text;
    if (highlighter is! DartHighlightController &&
        highlighter is! JsonHighlightController) {
      return;
    }
    final lineStarts = <int>[0];
    for (var i = 0; i < _text.text.length; i++) {
      if (_text.text.codeUnitAt(i) == 10) lineStarts.add(i + 1);
    }
    int offsetOf(int line, int character) {
      if (line >= lineStarts.length) return _text.text.length;
      return (lineStarts[line] + character).clamp(0, _text.text.length);
    }

    final marks = [
      for (final d in diagnostics)
        TextMark(
          highlighter is JsonHighlightController &&
                  offsetOf(d.line, d.character) == _text.text.length &&
                  _text.text.isNotEmpty
              ? _text.text.length - 1
              : offsetOf(d.line, d.character),
          offsetOf(d.endLine, d.endCharacter),
          kind: d.isError ? MarkKind.error : MarkKind.warning,
        ),
    ];
    if (highlighter is DartHighlightController) {
      highlighter.marks = marks;
    }
    if (highlighter is JsonHighlightController) {
      highlighter.diagnosticMarks = marks;
    }
  }

  /// The find bar's matches in the current text, recomputed from the query.
  List<TextMatch> get _matches => findMatches(_text.text, _findController.text);

  /// Opens the find bar (Cmd/Ctrl+F), or just focuses it if already open.
  void _openFind() {
    setState(() {
      _findOpen = true;
      _matchIndex = 0;
    });
    _findFocus.requestFocus();
    _updateSearchHighlights();
  }

  /// Opens the find bar with its replace row (Cmd/Ctrl+H).
  void _openReplace() {
    setState(() {
      _findOpen = true;
      _replaceOpen = true;
      _matchIndex = 0;
    });
    _findFocus.requestFocus();
    _updateSearchHighlights();
  }

  /// Closes the find bar and clears its highlights.
  void _closeFind() {
    setState(() {
      _findOpen = false;
      _replaceOpen = false;
    });
    _updateSearchHighlights();
    _editorFocus.requestFocus();
  }

  /// Selects the next match, wrapping to the first after the last.
  void _nextMatch() {
    final matches = _matches;
    if (matches.isEmpty) return;
    setState(() => _matchIndex = (_matchIndex + 1) % matches.length);
    _selectCurrentMatch();
  }

  /// Selects the previous match, wrapping to the last before the first.
  void _previousMatch() {
    final matches = _matches;
    if (matches.isEmpty) return;
    setState(
      () => _matchIndex = (_matchIndex - 1 + matches.length) % matches.length,
    );
    _selectCurrentMatch();
  }

  void _selectCurrentMatch() {
    final matches = _matches;
    if (matches.isEmpty) return;
    final match = matches[_matchIndex.clamp(0, matches.length - 1)];
    _text.selection = TextSelection(
      baseOffset: match.start,
      extentOffset: match.end,
    );
    _updateSearchHighlights();
  }

  /// Replaces the current match and moves on to the next one.
  void _replaceCurrent() {
    final matches = _matches;
    if (matches.isEmpty) return;
    final match = matches[_matchIndex.clamp(0, matches.length - 1)];
    final replacement = _replaceController.text;
    final updated = _text.text.replaceRange(
      match.start,
      match.end,
      replacement,
    );
    _text.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(
        offset: match.start + replacement.length,
      ),
    );
  }

  /// Replaces every match in the file in one edit.
  void _replaceAll() {
    final updated = replaceAllMatches(
      _text.text,
      _findController.text,
      _replaceController.text,
    );
    _text.value = TextEditingValue(
      text: updated,
      selection: const TextSelection.collapsed(offset: 0),
    );
    setState(() => _matchIndex = 0);
  }

  /// Marks every match in Dart and JSON, with the current one brighter.
  void _updateSearchHighlights() {
    final highlighter = _text;
    if (highlighter is! DartHighlightController &&
        highlighter is! JsonHighlightController) {
      return;
    }
    void setMarks(List<TextMark> marks) {
      if (highlighter is DartHighlightController) {
        highlighter.searchMarks = marks;
      }
      if (highlighter is JsonHighlightController) {
        highlighter.searchMarks = marks;
      }
    }

    if (!_findOpen || _findController.text.isEmpty) {
      setMarks(const []);
      return;
    }
    final matches = _matches;
    final current = _matchIndex.clamp(
      0,
      matches.isEmpty ? 0 : matches.length - 1,
    );
    setMarks([
      for (var i = 0; i < matches.length; i++)
        TextMark(
          matches[i].start,
          matches[i].end,
          kind: i == current ? MarkKind.currentMatch : MarkKind.searchMatch,
        ),
    ]);
  }

  /// Handles keys inside the find field: Escape closes the bar, Shift+Enter
  /// goes to the previous match (plain Enter goes to the next, via onSubmitted).
  KeyEventResult _onFindKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _closeFind();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.enter &&
          HardwareKeyboard.instance.isShiftPressed) {
        _previousMatch();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// Moves the cursor to the start of [line] (1-based), so tapping a finding shows it.
  void _jumpTo(int line) {
    var offset = 0;
    var current = 1;
    final text = _text.text;
    while (current < line && offset < text.length) {
      if (text.codeUnitAt(offset) == 10) {
        current++;
      }
      offset++;
    }
    _text.selection = TextSelection.collapsed(offset: offset);
  }

  Future<void> _save() async {
    if (widget.externalConflict) return;
    if (!_dirty) {
      return;
    }
    var formattingError = false;
    if (_settings.formatOnSave && _isDart) {
      formattingError = !await _format();
    }
    if (!mounted ||
        widget.externalConflict ||
        !(widget.canSave?.call(_dirty) ?? true)) {
      return;
    }
    try {
      final target = File(widget.filePath);
      writeTextAtomically(target, _text.text);
      setState(() {
        _saved = _text.text;
        if (!formattingError) _error = null;
        _recoveryDraft = null;
      });
      _recovery?.clear();
    } on FileSystemException catch (e) {
      setState(
        () => _error = StudioStrings.t('code.saveFailed', {'error': e.message}),
      );
    }
  }

  /// Opens the editor settings dialog and saves whatever comes back.
  Future<void> _showSettings() async {
    final store = _settingsStore;
    if (store == null) return;
    final updated = await showDialog<EditorSettings>(
      context: context,
      builder: (context) => _EditorSettingsDialog(initial: _settings),
    );
    if (updated == null || !mounted) return;
    store.write(updated);
    setState(() => _settings = updated);
  }

  /// The live list under the cursor: keywords and project names matching the word
  /// being typed. The selected row is highlighted; a click accepts a row.
  Widget _completionList(List<CompletionItem> items) {
    final theme = Theme.of(context);
    final index = _completionIndex.clamp(0, items.length - 1);
    return Container(
      key: const Key('completion-list'),
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      // A Material (not a decorated Container) paints the background so the
      // ListTiles' selection and ink effects are visible on top of it.
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (var i = 0; i < items.length && i < 30; i++)
              ListTile(
                key: Key('completion-${items[i].name}'),
                dense: true,
                selected: i == index,
                leading: Icon(iconForCompletionKind(items[i].kind), size: 16),
                title: Text(
                  items[i].label,
                  style: const TextStyle(fontFamily: 'JetBrains Mono'),
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    items[i].detail ?? items[i].kind,
                    style: theme.textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
                onTap: () => _complete(items[i]),
              ),
          ],
        ),
      ),
    );
  }

  List<_CodeDockPanel> get _availableDockPanels => [
    if (_issues != null || (_live?.isNotEmpty ?? false))
      _CodeDockPanel.problems,
    if (_references != null) _CodeDockPanel.references,
    if (_quickFixes != null) _CodeDockPanel.quickFixes,
    if (_hover != null) _CodeDockPanel.hover,
  ];

  String _dockPanelLabel(_CodeDockPanel panel) => switch (panel) {
    _CodeDockPanel.problems => StudioStrings.t('code.problems'),
    _CodeDockPanel.references => StudioStrings.t('code.referencesPanel', {
      'count': _references?.length ?? 0,
    }),
    _CodeDockPanel.quickFixes => StudioStrings.t('code.quickFixesPanel', {
      'count': _quickFixes?.length ?? 0,
    }),
    _CodeDockPanel.hover => StudioStrings.t('code.hoverPanel'),
  };

  IconData _dockPanelIcon(_CodeDockPanel panel) => switch (panel) {
    _CodeDockPanel.problems => Icons.fact_check_outlined,
    _CodeDockPanel.references => Icons.link_outlined,
    _CodeDockPanel.quickFixes => Icons.lightbulb_outline,
    _CodeDockPanel.hover => Icons.info_outline,
  };

  Widget _workspaceFrame({
    required Widget child,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: context.zarvanUi.surface(padding: padding, child: child),
  );

  void _selectDockPanel(_CodeDockPanel panel) {
    setState(() {
      _activeDockPanel = panel;
      _dockVisible = true;
    });
  }

  Widget _codeDock(BuildContext context) {
    final panels = _availableDockPanels;
    if (panels.isEmpty) return const SizedBox.shrink();
    final selected = panels.contains(_activeDockPanel)
        ? _activeDockPanel!
        : panels.first;
    final maxHeight = (MediaQuery.sizeOf(context).height * .42)
        .clamp(190.0, 360.0)
        .toDouble();
    final height = _dockHeight.clamp(140.0, maxHeight).toDouble();
    return Padding(
      key: const Key('code-auxiliary-dock'),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 8),
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.resizeUpDown,
              child: GestureDetector(
                key: const Key('code-dock-resize-handle'),
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (details) => setState(() {
                  _dockHeight = (_dockHeight - details.delta.dy)
                      .clamp(140.0, maxHeight)
                      .toDouble();
                }),
                child: SizedBox(
                  height: 10,
                  child: Center(
                    child: Container(
                      width: 42,
                      height: 3,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  _workspaceFrame(
                    child: SizedBox(
                      height: 44,
                      child: Row(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: context.zarvanUi
                                    .segmented<_CodeDockPanel>(
                                      options: [
                                        for (final panel in panels)
                                          ZarvanOption<_CodeDockPanel>(
                                            value: panel,
                                            label: _dockPanelLabel(panel),
                                            icon: _dockPanelIcon(panel),
                                          ),
                                      ],
                                      value: selected,
                                      onChanged: (panel) {
                                        if (panel != null) {
                                          _selectDockPanel(panel);
                                        }
                                      },
                                    ),
                              ),
                            ),
                          ),
                          _ideToolButton(
                            context,
                            key: const Key('code-dock-close'),
                            tooltip: StudioStrings.t('common.close'),
                            icon: Icons.close,
                            onPressed: () =>
                                setState(() => _dockVisible = false),
                          ),
                          const SizedBox(width: 4),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: _workspaceFrame(
                      child: _dockPanelContent(context, selected),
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

  Widget _dockPanelContent(BuildContext context, _CodeDockPanel panel) =>
      switch (panel) {
        _CodeDockPanel.problems => _analysisPanel(context),
        _CodeDockPanel.references => _referencesPanel(context),
        _CodeDockPanel.quickFixes => _quickFixesPanel(context),
        _CodeDockPanel.hover => _hoverCard(context),
      };

  /// The analyzer's findings for this file, or a clean message. Tapping a finding
  /// moves the cursor to its line.
  Widget _analysisPanel(BuildContext context) {
    final live = _live ?? const <LiveDiagnostic>[];
    final issues = _issues ?? const <AnalysisIssue>[];
    if (issues.isEmpty && live.isNotEmpty) {
      return _liveList(context, live);
    }
    final theme = Theme.of(context);
    return Container(
      key: const Key('analysis-panel'),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: issues.isEmpty
          ? ListTile(
              dense: true,
              title: Text(StudioStrings.t('code.noProblems')),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                for (final issue in issues)
                  ListTile(
                    dense: true,
                    key: Key('finding-${issue.line}-${issue.column}'),
                    leading: Icon(
                      issue.severity == AnalysisSeverity.error
                          ? Icons.error_outline
                          : Icons.warning_amber_outlined,
                      color: issue.severity == AnalysisSeverity.error
                          ? theme.colorScheme.error
                          : theme.colorScheme.tertiary,
                    ),
                    title: Text(
                      '${issue.line}:${issue.column}  ${issue.message}',
                    ),
                    subtitle: Text(issue.code),
                    trailing: IconButton(
                      tooltip: StudioStrings.t('code.copyError'),
                      icon: const Icon(Icons.copy_outlined, size: 17),
                      onPressed: () => _copyErrorText(
                        '${issue.line}:${issue.column} ${issue.severity.name} ${issue.code}: ${issue.message}',
                      ),
                    ),
                    onTap: () => _jumpTo(issue.line),
                  ),
              ],
            ),
    );
  }

  /// The references list: each use of the symbol, with its file and line.
  Widget _referencesPanel(BuildContext context) {
    final theme = Theme.of(context);
    final found = _references!;
    return Container(
      key: const Key('references-panel'),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Text(
                    StudioStrings.t('code.references', {'count': found.length}),
                  ),
                ),
              ),
              KeyedSubtree(
                key: const Key('references-close'),
                child: context.zarvanUi.iconButton(
                  icon: Icons.close,
                  tooltip: StudioStrings.t('common.close'),
                  onPressed: () => setState(() => _references = null),
                ),
              ),
            ],
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final at in found)
                  ListTile(
                    dense: true,
                    key: Key('reference-${at.path}-${at.line}-${at.character}'),
                    title: Text(
                      '${p.basename(at.path)}:${at.line + 1}:${at.character + 1}',
                    ),
                    subtitle: Text(at.path, overflow: TextOverflow.ellipsis),
                    onTap: () => _openReference(at),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The quick-fix list for the cursor's line. Tapping one applies it.
  Widget _quickFixesPanel(BuildContext context) {
    final theme = Theme.of(context);
    final found = _quickFixes!;
    return Container(
      key: const Key('quick-fixes-panel'),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: Text(
                    StudioStrings.t('code.fixes', {'count': found.length}),
                  ),
                ),
              ),
              KeyedSubtree(
                key: const Key('quick-fixes-close'),
                child: context.zarvanUi.iconButton(
                  icon: Icons.close,
                  tooltip: StudioStrings.t('common.close'),
                  onPressed: () => setState(() => _quickFixes = null),
                ),
              ),
            ],
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final item in found)
                  ListTile(
                    dense: true,
                    key: Key('quick-fix-${item.title}'),
                    leading: const Icon(Icons.lightbulb_outline),
                    title: Text(item.title),
                    onTap: () => _applyQuickFix(item),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The line-number gutter: one number per line, the current line highlighted.
  /// It scrolls with the text field via the shared [_editorScroll] controller,
  /// and each number sits in a fixed-height box matching the text field's own
  /// line height, so the two stay lined up.
  Widget _gutter(BuildContext context) {
    final theme = Theme.of(context);
    final lineCount = '\n'.allMatches(_text.text).length + 1;
    final currentLine = _cursorPosition().$1;
    final digits = '$lineCount'.length;
    final foldStarts = {for (final r in _foldingRanges) r.startLine: r};
    final hasFolds = foldStarts.isNotEmpty;
    final hiddenLines = hiddenLinesFor(_foldingRanges, _collapsed);
    final diagnosticMarkers = <int, ({bool isError, String message})>{};
    void addMarker(int line, bool isError, String message) {
      final existing = diagnosticMarkers[line];
      if (existing?.isError == true && !isError) return;
      diagnosticMarkers[line] = (isError: isError, message: message);
    }

    for (final diagnostic in _live ?? const <LiveDiagnostic>[]) {
      addMarker(diagnostic.line, diagnostic.isError, diagnostic.message);
    }
    for (final issue in _issues ?? const <AnalysisIssue>[]) {
      addMarker(
        issue.line - 1,
        issue.severity == AnalysisSeverity.error,
        issue.message,
      );
    }
    final hasDiagnostics = diagnosticMarkers.isNotEmpty;
    return Container(
      key: const Key('editor-gutter'),
      width:
          40.0 + digits * 8.0 + (hasFolds ? 16 : 0) + (hasDiagnostics ? 12 : 0),
      color: theme.colorScheme.surfaceContainerHighest,
      child: SingleChildScrollView(
        controller: _gutterScroll,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var line = 0; line < lineCount; line++)
              if (!hiddenLines.contains(line))
                Container(
                  key: Key('gutter-line-${line + 1}'),
                  height: _lineHeight,
                  width: double.infinity,
                  padding: const EdgeInsets.only(right: 8),
                  color: line == currentLine
                      ? theme.colorScheme.surfaceContainerHigh
                      : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (_isDart)
                        SizedBox(
                          width: 16,
                          height: _lineHeight,
                          child: InkWell(
                            key: Key('breakpoint-${line + 1}'),
                            onTap: () => setState(() {
                              _breakpoints.toggle(widget.filePath, line + 1);
                            }),
                            child: _breakpointMarker(line + 1, theme),
                          ),
                        ),
                      if (hasFolds)
                        SizedBox(
                          width: 16,
                          height: _lineHeight,
                          child: foldStarts.containsKey(line)
                              ? InkWell(
                                  key: Key('fold-$line'),
                                  onTap: () => _toggleFold(line),
                                  child: Icon(
                                    _collapsed.contains(line)
                                        ? Icons.chevron_right
                                        : Icons.expand_more,
                                    size: 12,
                                    semanticLabel: StudioStrings.t(
                                      _collapsed.contains(line)
                                          ? 'code.expandFold'
                                          : 'code.collapseFold',
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      if (hasDiagnostics)
                        SizedBox(
                          width: 12,
                          height: _lineHeight,
                          child: diagnosticMarkers[line] == null
                              ? null
                              : Tooltip(
                                  message: diagnosticMarkers[line]!.message,
                                  child: Align(
                                    alignment: AlignmentDirectional.center,
                                    child: Icon(
                                      Icons.circle,
                                      size: 6,
                                      color: diagnosticMarkers[line]!.isError
                                          ? theme.colorScheme.error
                                          : theme.colorScheme.tertiary,
                                    ),
                                  ),
                                ),
                        ),
                      Text(
                        '${line + 1}',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: _fontSize,
                          height: _editorLineHeightMultiplier,
                          color: line == currentLine
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onSurfaceVariant,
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

  /// The find bar: a query field with a match count and next/previous, plus a
  /// replace row when opened with Cmd/Ctrl+H.
  Widget _findBar(BuildContext context) {
    final theme = Theme.of(context);
    final matches = _matches;
    final count = matches.isEmpty
        ? '0/0'
        : '${_matchIndex.clamp(0, matches.length - 1) + 1}/${matches.length}';
    return Container(
      key: const Key('find-bar'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Focus(
                  onKeyEvent: _onFindKey,
                  child: context.zarvanUi.textField(
                    key: const Key('find-input'),
                    controller: _findController,
                    focusNode: _findFocus,
                    autofocus: true,
                    hintText: StudioStrings.t('code.find'),
                    onSubmitted: (_) => _nextMatch(),
                    onChanged: (_) {
                      setState(() => _matchIndex = 0);
                      _updateSearchHighlights();
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(count, key: const Key('find-count')),
              ),
              KeyedSubtree(
                key: const Key('find-prev'),
                child: context.zarvanUi.iconButton(
                  icon: Icons.keyboard_arrow_up,
                  tooltip: StudioStrings.t('code.prevMatch'),
                  onPressed: _previousMatch,
                ),
              ),
              KeyedSubtree(
                key: const Key('find-next'),
                child: context.zarvanUi.iconButton(
                  icon: Icons.keyboard_arrow_down,
                  tooltip: StudioStrings.t('code.nextMatch'),
                  onPressed: _nextMatch,
                ),
              ),
              KeyedSubtree(
                key: const Key('find-close'),
                child: context.zarvanUi.iconButton(
                  icon: Icons.close,
                  tooltip: StudioStrings.t('code.closeFind'),
                  onPressed: _closeFind,
                ),
              ),
            ],
          ),
          if (_replaceOpen)
            Row(
              children: [
                Expanded(
                  child: context.zarvanUi.textField(
                    key: const Key('replace-input'),
                    controller: _replaceController,
                    hintText: StudioStrings.t('code.replace'),
                  ),
                ),
                KeyedSubtree(
                  key: const Key('replace-one'),
                  child: context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    onPressed: _replaceCurrent,
                    child: Text(StudioStrings.t('code.replace')),
                  ),
                ),
                KeyedSubtree(
                  key: const Key('replace-all'),
                  child: context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    onPressed: _replaceAll,
                    child: Text(StudioStrings.t('code.replaceAll')),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// The hover card: the symbol's description, with a close button.
  Widget _hoverCard(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('hover-card'),
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 160),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: SelectableText(
                _hover!,
                style: const TextStyle(fontFamily: 'JetBrains Mono', fontSize: 12),
              ),
            ),
          ),
          KeyedSubtree(
            key: const Key('hover-close'),
            child: context.zarvanUi.iconButton(
              icon: Icons.close,
              tooltip: StudioStrings.t('common.close'),
              onPressed: () => setState(() => _hover = null),
            ),
          ),
        ],
      ),
    );
  }

  /// The server's live problems for this file, as the file changes.
  Widget _liveList(BuildContext context, List<LiveDiagnostic> live) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('live-problems'),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final d in live)
            ListTile(
              dense: true,
              key: Key('live-${d.line}-${d.character}'),
              leading: Icon(
                d.isError ? Icons.error_outline : Icons.warning_amber_outlined,
                color: d.isError
                    ? theme.colorScheme.error
                    : theme.colorScheme.tertiary,
              ),
              title: Text('${d.line + 1}:${d.character + 1}  ${d.message}'),
              trailing: IconButton(
                tooltip: StudioStrings.t('code.copyError'),
                icon: const Icon(Icons.copy_outlined, size: 17),
                onPressed: () => _copyErrorText(
                  '${p.basename(widget.filePath)}:${d.line + 1}:${d.character + 1} ${d.isError ? 'error' : 'warning'}: ${d.message}',
                ),
              ),
              onTap: () => _jumpToPosition(d.line, d.character),
            ),
        ],
      ),
    );
  }

  Widget _ideHeader(BuildContext context) {
    final theme = Theme.of(context);
    final name = p.basename(widget.filePath);
    final relativePath = widget.projectRoot == null
        ? name
        : p.relative(widget.filePath, from: widget.projectRoot!);
    final folders = p.split(relativePath);
    final analyzerColor = _readySession != null
        ? theme.colorScheme.tertiary
        : _connectingServer
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    final stateText = widget.externalConflict
        ? StudioStrings.t('project.changedOnDisk')
        : StudioStrings.t(_dirty ? 'project.unsaved' : 'project.saved');
    final stateColor = widget.externalConflict
        ? theme.colorScheme.error
        : _dirty
        ? theme.colorScheme.primary
        : theme.colorScheme.tertiary;
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 1100;
      return Container(
      key: const Key('code-ide-header'),
      height: 52,
      padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          Icon(
            _isDart ? Icons.code : Icons.description_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Tooltip(
              message: widget.filePath,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    for (var index = compact ? folders.length - 1 : 0; index < folders.length; index++) ...[
                      if (!compact && index > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(
                            Icons.chevron_right,
                            size: 15,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          folders[index],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: index == folders.length - 1
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: index == folders.length - 1
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * .75),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                const SizedBox(width: 12),
                if (_isDart)
                  PopupMenuButton<_CodeViewMode>(
                    key: const Key('code-view-mode'),
                    tooltip: 'Editor view',
                    initialValue: _viewMode,
                    onSelected: (mode) => setState(() => _viewMode = mode),
                    itemBuilder: (context) => [
                      for (final mode in _CodeViewMode.values)
                        PopupMenuItem(value: mode, child: Text(mode.label())),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.view_quilt_outlined, size: 16),
                          const SizedBox(width: 5),
                          if (!compact) Text(_viewMode.label(), style: theme.textTheme.labelSmall),
                          const Icon(Icons.arrow_drop_down, size: 16),
                        ],
                      ),
                    ),
                  ),
                if (_isDart) const SizedBox(width: 6),
                if (compact)
                  Tooltip(
                    message: stateText,
                    child: Icon(
                      widget.externalConflict
                          ? Icons.sync_problem_outlined
                          : _dirty
                          ? Icons.circle
                          : Icons.check_circle_outline,
                      key: const Key('code-document-state'),
                      size: 17,
                      color: stateColor,
                    ),
                  )
                else
                  _codeStateBadge(
                    context,
                    icon: widget.externalConflict
                        ? Icons.sync_problem_outlined
                        : _dirty
                        ? Icons.circle
                        : Icons.check_circle_outline,
                    label: stateText,
                    color: stateColor,
                    key: const Key('code-document-state'),
                  ),
                const SizedBox(width: 10),
                if (_isDart && widget.projectRoot != null)
                  _ideToolButton(
                    context,
                    key: const Key('code-debug-open'),
                    tooltip: 'Dart debugger',
                    icon: Icons.bug_report_outlined,
                    onPressed: widget.onToggleDebugger ??
                        () => setState(() => _debugVisible = !_debugVisible),
                  ),
                if (_isDart && widget.projectRoot != null)
                  Tooltip(
                    message: StudioStrings.t(
                      _readySession == null
                          ? _connectingServer
                                ? 'code.analyzerConnecting'
                                : 'code.analyzerOffline'
                          : 'code.analyzerReady',
                    ),
                    child: Icon(Icons.circle, size: 8, color: analyzerColor),
                  ),
                if (_findOpen) ...[
                  const SizedBox(width: 4),
                  _ideToolButton(
                    context,
                    key: const Key('code-find-toggle'),
                    tooltip: StudioStrings.t('code.closeFind'),
                    icon: Icons.search_off,
                    onPressed: _closeFind,
                  ),
                ] else
                  _ideToolButton(
                    context,
                    key: const Key('code-find-toggle'),
                    tooltip: StudioStrings.t('code.find'),
                    icon: Icons.search,
                    onPressed: _openFind,
                  ),
                if (!compact && widget.projectRoot != null)
                  _ideToolButton(
                    context,
                    key: const Key('code-quick-open'),
                    tooltip: StudioStrings.t('code.quickOpenHint'),
                    icon: Icons.folder_open_outlined,
                    onPressed: _quickOpen,
                  ),
                if (!compact && _isDart)
                  _ideToolButton(
                    context,
                    key: const Key('code-toggle-comment'),
                    tooltip: StudioStrings.t('code.toggleComment'),
                    icon: Icons.comment_outlined,
                    onPressed: _toggleLineComment,
                  ),
                if (!compact && widget.projectRoot != null)
                  _ideToolButton(
                    context,
                    key: const Key('code-analyze'),
                    tooltip: StudioStrings.t('code.analyze'),
                    icon: _analyzing
                        ? Icons.hourglass_top
                        : Icons.fact_check_outlined,
                    onPressed: _analyzing ? null : _analyze,
                  ),
                if (!compact && (_readySession != null || _isJson))
                  _ideToolButton(
                    context,
                    key: const Key('code-outline'),
                    tooltip: StudioStrings.t('code.outline'),
                    icon: Icons.account_tree_outlined,
                    selected: _outlineSidebarVisible,
                    onPressed: _toggleOutline,
                  ),
                if (!compact && widget.projectRoot != null)
                  _ideToolButton(
                    context,
                    key: const Key('code-settings'),
                    tooltip: StudioStrings.t('code.settings'),
                    icon: Icons.tune,
                    onPressed: _showSettings,
                  ),
                ValueListenableBuilder<UndoHistoryValue>(
                  valueListenable: _undoHistory,
                  builder: (context, history, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ideToolButton(
                        context,
                        key: const Key('code-undo'),
                        tooltip: StudioStrings.t('code.undo'),
                        icon: Icons.undo,
                        onPressed: history.canUndo ? _undoHistory.undo : null,
                      ),
                      _ideToolButton(
                        context,
                        key: const Key('code-redo'),
                        tooltip: StudioStrings.t('code.redo'),
                        icon: Icons.redo,
                        onPressed: history.canRedo ? _undoHistory.redo : null,
                      ),
                    ],
                  ),
                ),
                if (widget.projectRoot != null || _isDart || _isJson)
                  PopupMenuButton<_CodeHeaderAction>(
                    key: const Key('code-more-actions'),
                    tooltip: StudioStrings.t('code.moreActions'),
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (action) {
                      switch (action) {
                        case _CodeHeaderAction.analyze:
                          _analyze();
                          break;
                        case _CodeHeaderAction.outline:
                          _toggleOutline();
                          break;
                        case _CodeHeaderAction.settings:
                          _showSettings();
                          break;
                        case _CodeHeaderAction.quickOpen:
                          _quickOpen();
                          break;
                        case _CodeHeaderAction.goToLine:
                          _goToLine();
                          break;
                        case _CodeHeaderAction.toggleComment:
                          _toggleLineComment();
                          break;
                        case _CodeHeaderAction.format:
                          _format();
                          break;
                        case _CodeHeaderAction.copyJsonPointer:
                          _copyJsonPointer();
                          break;
                        case _CodeHeaderAction.goToJsonPointer:
                          _goToJsonPointer();
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      if (widget.projectRoot != null)
                        PopupMenuItem(
                          value: _CodeHeaderAction.quickOpen,
                          child: _codeActionMenuItem(
                            Icons.folder_open_outlined,
                            StudioStrings.t('code.quickOpen'),
                          ),
                        ),
                      PopupMenuItem(
                        value: _CodeHeaderAction.goToLine,
                        child: _codeActionMenuItem(
                          Icons.format_list_numbered,
                          StudioStrings.t('code.goToLineShortcut'),
                        ),
                      ),
                      if (_isDart)
                        PopupMenuItem(
                          value: _CodeHeaderAction.toggleComment,
                          child: _codeActionMenuItem(
                            Icons.comment_outlined,
                            StudioStrings.t('code.toggleComment'),
                          ),
                        ),
                      if (_isJson)
                        PopupMenuItem(
                          value: _CodeHeaderAction.goToJsonPointer,
                          child: _codeActionMenuItem(
                            Icons.directions_outlined,
                            StudioStrings.isRtl
                                ? 'رفتن به مسیر JSON'
                                : 'Go to JSON Pointer',
                          ),
                        ),
                      if (_isJson)
                        PopupMenuItem(
                          value: _CodeHeaderAction.copyJsonPointer,
                          child: _codeActionMenuItem(
                            Icons.link,
                            StudioStrings.isRtl
                                ? 'کپی مسیر JSON'
                                : 'Copy JSON Pointer',
                          ),
                        ),
                      if (_isJson || (_isDart && _readySession != null))
                        PopupMenuItem(
                          value: _CodeHeaderAction.format,
                          child: _codeActionMenuItem(
                            Icons.auto_fix_high_outlined,
                            StudioStrings.t('code.format'),
                          ),
                        ),
                      if (widget.projectRoot != null)
                        PopupMenuItem(
                          key: const Key('code-menu-analyze'),
                          value: _CodeHeaderAction.analyze,
                          enabled: !_analyzing,
                          child: _codeActionMenuItem(
                            Icons.fact_check_outlined,
                            StudioStrings.t('code.analyze'),
                          ),
                        ),
                      if (_readySession != null || _isJson)
                        PopupMenuItem(
                          value: _CodeHeaderAction.outline,
                          child: _codeActionMenuItem(
                            Icons.account_tree_outlined,
                            StudioStrings.t('code.outline'),
                          ),
                        ),
                      if (widget.projectRoot != null)
                        PopupMenuItem(
                          key: const Key('code-menu-settings'),
                          value: _CodeHeaderAction.settings,
                          child: _codeActionMenuItem(
                            Icons.tune,
                            StudioStrings.t('code.settings'),
                          ),
                        ),
                    ],
                  ),
                const SizedBox(width: 6),
                KeyedSubtree(
                  key: const Key('code-save'),
                  child: compact
                      ? context.zarvanUi.iconButton(
                          icon: Icons.save_outlined,
                          tooltip: StudioStrings.t('level.save'),
                          onPressed: _dirty && !widget.externalConflict
                              ? _save
                              : null,
                          variant: ZarvanActionVariant.primary,
                        )
                      : context.zarvanUi.button(
                          variant: ZarvanActionVariant.primary,
                          onPressed: _dirty && !widget.externalConflict
                              ? _save
                              : null,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.save_outlined, size: 16),
                              const SizedBox(width: 7),
                              Text(StudioStrings.t('level.save')),
                            ],
                          ),
                        ),
                ),
                const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ],
      ),
      );
    });
  }

  Widget _codeEditorFrame(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: _workspaceFrame(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _gutter(context),
            Expanded(
              child: Focus(
                focusNode: _editorFocus,
                onKeyEvent: _onEditorKey,
                child: TextField(
                  key: const Key('code-text'),
                  controller: _text,
                  undoController: _undoHistory,
                  scrollController: _editorScroll,
                  textDirection: TextDirection.ltr,
                  textAlignVertical: TextAlignVertical.top,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  keyboardType: TextInputType.multiline,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.none,
                  cursorColor: Theme.of(context).colorScheme.primary,
                  strutStyle: const StrutStyle(fontSize: 0.01, height: 0.01),
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: _fontSize,
                    height: _editorLineHeightMultiplier,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _flowPane() {
    if (_flowOverviewLoading || (_flowLoading && _flowFunctions.isEmpty)) {
      return const Center(child: CircularProgressIndicator());
    }
    final selectedGroup = _flowSelectedGroup;
    if (selectedGroup == null) {
      return CodeFlowOverviewPanel(
        groups: _flowGroups,
        currentFile: widget.filePath,
        onOpenGroup: _openFlowGroup,
      );
    }
    return CodeFlowPanel(
      functions: _flowFunctions,
      currentFile: widget.filePath,
      onOpenLocation: _openFlowLocation,
      onBack: () => setState(() {
        _flowSelectedGroup = null;
        _flowFunctions = const [];
      }),
    );
  }

  Widget _editorAndFlow(
    BuildContext context,
    List<CompletionItem> suggestions,
  ) {
    final mode = _isDart ? _viewMode : _CodeViewMode.code;
    return Column(
      children: [
        if (suggestions.isNotEmpty && mode != _CodeViewMode.flow)
          _completionList(suggestions),
        Expanded(
          child: switch (mode) {
            _CodeViewMode.code => _codeEditorFrame(context),
            _CodeViewMode.flow => Padding(
              padding: const EdgeInsets.all(8),
              child: _workspaceFrame(child: _flowPane()),
            ),
            _CodeViewMode.codeAndFlow => LayoutBuilder(
              builder: (context, constraints) {
                final horizontal = constraints.maxWidth >= 900;
                return Flex(
                  direction: horizontal ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: _codeEditorFrame(context)),
                    Expanded(
                      flex: 2,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                        child: _workspaceFrame(child: _flowPane()),
                      ),
                    ),
                  ],
                );
              },
            ),
          },
        ),
        if (_availableDockPanels.isNotEmpty && _dockVisible) _codeDock(context),
      ],
    );
  }

  Widget _codeActionMenuItem(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: 10),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );

  Widget _codeStateBadge(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    Key? key,
  }) {
    final theme = Theme.of(context);
    return Container(
      key: key,
      padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 9, 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }

  Widget _ideToolButton(
    BuildContext context, {
    required Key key,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    bool selected = false,
  }) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 2),
    child: KeyedSubtree(
      key: key,
      child: context.zarvanUi.iconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        selected: selected,
        icon: icon,
      ),
    ),
  );

  Widget _outlineSidebar(BuildContext context) {
    final theme = Theme.of(context);
    final symbols = _outline ?? const <DocumentSymbolEntry>[];
    return Container(
      key: const Key('code-outline-sidebar'),
      width: 252,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: BorderDirectional(start: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 38,
            child: Row(
              children: [
                const SizedBox(width: 12),
                Icon(
                  Icons.account_tree_outlined,
                  size: 15,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    StudioStrings.t('code.outline'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: .5,
                    ),
                  ),
                ),
                Text(
                  '${symbols.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                _ideToolButton(
                  context,
                  key: const Key('outline-sidebar-close'),
                  tooltip: StudioStrings.t('common.close'),
                  icon: Icons.close,
                  onPressed: () =>
                      setState(() => _outlineSidebarVisible = false),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor),
          Expanded(
            child: symbols.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        StudioStrings.t('code.noSymbols'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: symbols.length,
                    itemBuilder: (context, index) {
                      final symbol = symbols[index];
                      return Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: 8 + symbol.depth * 12,
                          end: 6,
                        ),
                        child: InkWell(
                          key: Key(
                            'outline-${symbol.name}-${symbol.line}-${symbol.character}',
                          ),
                          borderRadius: BorderRadius.circular(5),
                          onTap: () {
                            _jumpToPosition(symbol.line, symbol.character);
                            _editorFocus.requestFocus();
                          },
                          child: SizedBox(
                            height: 31,
                            child: Row(
                              children: [
                                Icon(
                                  iconForCompletionKind(symbol.kind),
                                  size: 15,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    symbol.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(fontFamily: 'JetBrains Mono'),
                                  ),
                                ),
                                Text(
                                  '${symbol.line + 1}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _ideStatusBar(BuildContext context) {
    final theme = Theme.of(context);
    final (line, character) = _cursorPosition();
    final selected = _text.selection;
    final selectionLength = selected.isValid && !selected.isCollapsed
        ? (selected.end - selected.start)
        : 0;
    final diagnosticCount = _live?.isNotEmpty == true
        ? _live!.length
        : (_issues?.length ?? 0);
    return Container(
      key: const Key('code-ide-status'),
      height: 27,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: theme.colorScheme.surfaceContainerHighest,
      child: Row(
        children: [
          if (_isJson) ...[
            Icon(
              diagnosticCount == 0
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              size: 13,
              color: diagnosticCount == 0
                  ? theme.colorScheme.tertiary
                  : theme.colorScheme.error,
            ),
            const SizedBox(width: 6),
            Text(
              diagnosticCount == 0
                  ? (StudioStrings.isRtl ? 'JSON معتبر' : 'Valid JSON')
                  : (StudioStrings.isRtl ? 'خطای JSON' : 'JSON error'),
              style: theme.textTheme.labelSmall,
            ),
          ] else ...[
            Icon(
              _readySession == null
                  ? _connectingServer
                        ? Icons.sync
                        : Icons.cloud_off_outlined
                  : Icons.check_circle_outline,
              size: 13,
              color: _readySession == null
                  ? theme.colorScheme.onSurfaceVariant
                  : theme.colorScheme.tertiary,
            ),
            const SizedBox(width: 6),
            Text(
              StudioStrings.t(
                _readySession == null
                    ? _connectingServer
                          ? 'code.analyzerConnecting'
                          : 'code.analyzerOffline'
                    : 'code.analyzerReady',
              ),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (diagnosticCount > 0) ...[
            const SizedBox(width: 14),
            InkWell(
              key: const Key('code-problem-count'),
              onTap: () => _selectDockPanel(_CodeDockPanel.problems),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 13,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(width: 4),
                  Text('$diagnosticCount', style: theme.textTheme.labelSmall),
                ],
              ),
            ),
          ],
          if (_isJson && _jsonPointer != null) ...[
            const SizedBox(width: 12),
            Expanded(child: _jsonBreadcrumbs(context, _jsonPointer!)),
          ] else
            const Spacer(),
          if (selectionLength > 0) ...[
            Text(
              StudioStrings.t('code.selectedCharacters', {
                'count': selectionLength,
              }),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 14),
          ],
          Tooltip(
            message: StudioStrings.t('code.goToLineShortcut'),
            child: InkWell(
              key: const Key('code-go-to-line'),
              borderRadius: BorderRadius.circular(4),
              onTap: _goToLine,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    StudioStrings.t('code.cursorPosition', {
                      'line': line + 1,
                      'column': character + 1,
                    }),
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Text(
            _isDart
                ? 'Dart'
                : _isJson
                ? 'JSON'
                : StudioStrings.t('code.plainText'),
            style: theme.textTheme.labelSmall,
          ),
          const SizedBox(width: 14),
          Text('UTF-8', style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }

  /// Asks before discarding unsaved changes, so closing a dirty file
  /// (popping this screen off the navigation stack — opened via go-to-
  /// definition or a project-search result) never silently loses an edit.
  /// A clean file pops immediately, with no dialog.
  Future<void> _onPopInvoked(bool didPop, Object? result) async {
    if (didPop) return;
    final discard =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(StudioStrings.t('code.discardTitle')),
            content: Text(
              StudioStrings.t('project.documentHasChanges', {
                'name': p.basename(widget.filePath),
              }),
            ),
            actions: [
              context.zarvanUi.button(
                variant: ZarvanActionVariant.quiet,
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(StudioStrings.t('common.cancel')),
              ),
              KeyedSubtree(
                key: const Key('discard-changes'),
                child: context.zarvanUi.button(
                  variant: ZarvanActionVariant.destructive,
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(StudioStrings.t('code.discard')),
                ),
              ),
            ],
          ),
        ) ??
        false;
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    _reportDirty();
    final suggestions = _completionItems();
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: _onPopInvoked,
      child: CallbackShortcuts(
        bindings:
            ShortcutMap.current.bindings({
              StudioAction.save: _save,
              StudioAction.find: _openFind,
              StudioAction.replace: _openReplace,
            })..addAll({
              const SingleActivator(LogicalKeyboardKey.keyP, control: true):
                  _quickOpen,
              const SingleActivator(LogicalKeyboardKey.keyP, meta: true):
                  _quickOpen,
              const SingleActivator(LogicalKeyboardKey.slash, control: true):
                  _toggleLineComment,
              const SingleActivator(LogicalKeyboardKey.slash, meta: true):
                  _toggleLineComment,
            }),
        child: Column(
          key: const Key('code-ide-workspace'),
          children: [
            _ideHeader(context),
            if (_error != null)
              MaterialBanner(
                key: const Key('code-error'),
                content: Text(_error!),
                leading: Icon(
                  Icons.error_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                actions: [
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    onPressed: () => _copyErrorText(_errorDetails ?? _error!),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.copy_outlined, size: 15),
                        const SizedBox(width: 6),
                        Text(StudioStrings.t('code.copyError')),
                      ],
                    ),
                  ),
                  context.zarvanUi.button(
                    variant: ZarvanActionVariant.quiet,
                    onPressed: () => setState(() {
                      _error = null;
                      _errorDetails = null;
                    }),
                    child: Text(StudioStrings.t('common.close')),
                  ),
                ],
              ),
            if (_recoveryDraft != null)
              MaterialBanner(
                key: const Key('code-recovery-banner'),
                content: Text(StudioStrings.t('code.recoveryAvailable')),
                actions: [
                  KeyedSubtree(
                    key: const Key('code-recovery-restore'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.secondary,
                      onPressed: _restoreRecoveryDraft,
                      child: Text(StudioStrings.t('common.restore')),
                    ),
                  ),
                  KeyedSubtree(
                    key: const Key('code-recovery-discard'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      onPressed: _discardRecoveryDraft,
                      child: Text(StudioStrings.t('common.discard')),
                    ),
                  ),
                ],
              ),
            if (_findOpen) _findBar(context),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final debug = _debugVisible && widget.projectRoot != null
                      ? DebugPanel(
                          projectRoot: widget.projectRoot!,
                          program: widget.filePath,
                          dartExecutable: _dartExecutable,
                          breakpoints: _breakpoints,
                          onClose: () => setState(() => _debugVisible = false),
                          onOpenLocation: widget.onOpenLocation,
                        )
                      : null;
                  final compact = constraints.maxWidth < 1000;
                  final showOutline = _outlineSidebarVisible &&
                      constraints.maxWidth >= (debug == null ? 760 : 1300);
                  return Flex(
                    direction: compact && debug != null
                        ? Axis.vertical
                        : Axis.horizontal,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _editorAndFlow(context, suggestions)),
                      if (showOutline) _outlineSidebar(context),
                      if (debug != null)
                        if (compact)
                          SizedBox(height: 220, child: debug)
                        else
                          SizedBox(width: 320, child: debug),
                    ],
                  );
                },
              ),
            ),
            _ideStatusBar(context),
          ],
        ),
      ),
    );
  }
}

enum _CodeDockPanel { problems, references, quickFixes, hover }

enum _CodeViewMode {
  code('code.viewCode'),
  flow('code.viewFlow'),
  codeAndFlow('code.viewBoth');

  const _CodeViewMode(this.labelKey);
  final String labelKey;

  String label() => StudioStrings.t(labelKey);
}

enum _CodeHeaderAction {
  analyze,
  outline,
  settings,
  quickOpen,
  goToLine,
  toggleComment,
  format,
  copyJsonPointer,
  goToJsonPointer,
}

class _QuickOpenDialog extends StatefulWidget {
  const _QuickOpenDialog({required this.files, required this.currentFile});

  final List<String> files;
  final String currentFile;

  @override
  State<_QuickOpenDialog> createState() => _QuickOpenDialogState();
}

class _QuickOpenDialogState extends State<_QuickOpenDialog> {
  final TextEditingController _query = TextEditingController();
  int _selectedIndex = 0;

  List<String> get _results {
    final query = _query.text.trim().toLowerCase();
    final parts = query.split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
    final matches = widget.files.where((file) {
      final normalized = file.toLowerCase();
      return parts.every(normalized.contains);
    }).toList();
    matches.sort((a, b) {
      if (a == b) return 0;
      if (a == widget.currentFile) return -1;
      if (b == widget.currentFile) return 1;
      final aBase = p.basename(a).toLowerCase();
      final bBase = p.basename(b).toLowerCase();
      final aStarts = aBase.startsWith(query);
      final bStarts = bBase.startsWith(query);
      if (aStarts != bStarts) return aStarts ? -1 : 1;
      return a.compareTo(b);
    });
    return matches.take(80).toList();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final results = _results;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
        results.isNotEmpty) {
      setState(() => _selectedIndex = (_selectedIndex + 1) % results.length);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp && results.isNotEmpty) {
      setState(
        () => _selectedIndex =
            (_selectedIndex - 1 + results.length) % results.length,
      );
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter && results.isNotEmpty) {
      Navigator.of(context)
          .pop(results[_selectedIndex.clamp(0, results.length - 1)]);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final results = _results;
    if (_selectedIndex >= results.length) _selectedIndex = 0;
    return Dialog(
      child: SizedBox(
        width: 580,
        height: 520,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.search, color: theme.colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Focus(
                      onKeyEvent: _onKey,
                      child: context.zarvanUi.textField(
                        key: const Key('quick-open-search'),
                        controller: _query,
                        autofocus: true,
                        hintText: StudioStrings.t('code.quickOpenSearch'),
                        onChanged: (_) => setState(() => _selectedIndex = 0),
                        onSubmitted: (_) {
                          if (results.isNotEmpty) {
                            Navigator.of(context).pop(
                              results[_selectedIndex.clamp(
                                0,
                                results.length - 1,
                              )],
                            );
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Text(
                          StudioStrings.t('code.quickOpenEmpty'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final path = results[index];
                          final selected = index == _selectedIndex;
                          return Material(
                            color: selected
                                ? theme.colorScheme.secondaryContainer
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            child: InkWell(
                              key: Key(
                                'quick-open-${path.replaceAll('/', '-')}',
                              ),
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => Navigator.of(context).pop(path),
                              onHover: (hovering) {
                                if (hovering) {
                                  setState(() => _selectedIndex = index);
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.code,
                                      size: 17,
                                      color: theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        p.basename(path),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: Text(
                                        p.dirname(path),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                '${results.length} / ${widget.files.length}',
                textAlign: TextAlign.end,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoToLineDialog extends StatefulWidget {
  const _GoToLineDialog({required this.currentLine, required this.lineCount});

  final int currentLine;
  final int lineCount;

  @override
  State<_GoToLineDialog> createState() => _GoToLineDialogState();
}

class _GoToLineDialogState extends State<_GoToLineDialog> {
  late final TextEditingController _line = TextEditingController(
    text: '${widget.currentLine}',
  );
  String? _error;

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  void _submit() {
    final normalized = _line.text.trim().replaceAllMapped(RegExp(r'[۰-۹٠-٩]'), (
      match,
    ) {
      final digit = match.group(0)!.runes.single;
      return '${digit >= 0x6f0 ? digit - 0x6f0 : digit - 0x660}';
    });
    final line = int.tryParse(normalized);
    if (line == null || line < 1 || line > widget.lineCount) {
      setState(
        () => _error = StudioStrings.t('code.goToLineRange', {
          'count': widget.lineCount,
        }),
      );
      return;
    }
    Navigator.of(context).pop(line);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(StudioStrings.t('code.goToLineDialogTitle')),
    content: SizedBox(
      width: 300,
      child: context.zarvanUi.textField(
        key: const Key('go-to-line-input'),
        controller: _line,
        autofocus: true,
        keyboardType: TextInputType.number,
        hintText: StudioStrings.t('code.goToLineHint', {
          'count': widget.lineCount,
        }),
        errorText: _error,
        onSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      context.zarvanUi.button(
        variant: ZarvanActionVariant.quiet,
        onPressed: () => Navigator.of(context).pop(),
        child: Text(StudioStrings.t('common.cancel')),
      ),
      context.zarvanUi.button(
        variant: ZarvanActionVariant.primary,
        onPressed: _submit,
        child: Text(StudioStrings.t('code.goToLine')),
      ),
    ],
  );
}

/// Asks for the new name when renaming a symbol, prefilled with the current one.
class _RenameDialog extends StatefulWidget {
  final String initialName;

  const _RenameDialog({required this.initialName});

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(StudioStrings.t('code.renameTitle')),
      content: context.zarvanUi.textField(
        key: const Key('rename-input'),
        controller: _controller,
        autofocus: true,
        hintText: StudioStrings.t('code.renameTitle'),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        context.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(StudioStrings.t('common.cancel')),
        ),
        KeyedSubtree(
          key: const Key('rename-confirm'),
          child: context.zarvanUi.button(
            variant: ZarvanActionVariant.primary,
            onPressed: () => Navigator.of(context).pop(_controller.text),
            child: Text(StudioStrings.t('code.rename')),
          ),
        ),
      ],
    );
  }
}

/// Lets the designer change font size, tab width, and format-on-save
/// (docs/studio/design.md IDE.13). Returns the new settings on Save, or null if
/// cancelled.
class _EditorSettingsDialog extends StatefulWidget {
  final EditorSettings initial;

  const _EditorSettingsDialog({required this.initial});

  @override
  State<_EditorSettingsDialog> createState() => _EditorSettingsDialogState();
}

class _EditorSettingsDialogState extends State<_EditorSettingsDialog> {
  late double _fontSize;
  late int _tabWidth;
  late bool _formatOnSave;

  @override
  void initState() {
    super.initState();
    _fontSize = widget.initial.fontSize;
    _tabWidth = widget.initial.tabWidth;
    _formatOnSave = widget.initial.formatOnSave;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(StudioStrings.t('code.settings')),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(StudioStrings.t('code.fontSize', {'size': _fontSize.round()})),
            Slider(
              key: const Key('settings-font-size'),
              value: _fontSize,
              min: 8,
              max: 32,
              divisions: 24,
              label: _fontSize.round().toString(),
              onChanged: (v) => setState(() => _fontSize = v),
            ),
            Text(StudioStrings.t('code.tabWidth', {'width': _tabWidth})),
            Slider(
              key: const Key('settings-tab-width'),
              value: _tabWidth.toDouble(),
              min: 1,
              max: 8,
              divisions: 7,
              label: '$_tabWidth',
              onChanged: (v) => setState(() => _tabWidth = v.round()),
            ),
            KeyedSubtree(
              key: const Key('settings-format-on-save'),
              child: context.zarvanUi.toggle(
                label: StudioStrings.t('code.formatOnSave'),
                value: _formatOnSave,
                onChanged: (value) => setState(() => _formatOnSave = value),
              ),
            ),
          ],
        ),
      ),
      actions: [
        context.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(StudioStrings.t('common.cancel')),
        ),
        KeyedSubtree(
          key: const Key('settings-save'),
          child: context.zarvanUi.button(
            variant: ZarvanActionVariant.primary,
            onPressed: () => Navigator.of(context).pop(
              EditorSettings(
                fontSize: _fontSize,
                tabWidth: _tabWidth,
                formatOnSave: _formatOnSave,
              ),
            ),
            child: Text(StudioStrings.t('graph.save')),
          ),
        ),
      ],
    );
  }
}
