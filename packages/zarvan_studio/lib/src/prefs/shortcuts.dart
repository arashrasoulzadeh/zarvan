import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

/// Things the studio can do from the keyboard. Each has a default binding that a
/// user can override in `studio_prefs.json`.
enum StudioAction {
  save('Save current work', 'mod+s'),
  closeDocument('Close active document', 'mod+w'),
  nextDocument('Next open document', 'ctrl+tab'),
  previousDocument('Previous open document', 'ctrl+shift+tab'),
  find('Find or search', 'mod+f'),
  replace('Find and replace in file', 'mod+h'),
  searchProject('Search the whole project', 'mod+shift+f'),
  levelUndo('Undo level edit', 'mod+z'),
  levelRedo('Redo level edit', 'mod+shift+z'),
  levelDuplicate('Duplicate selected objects', 'mod+d'),
  levelDelete(
    'Delete selected objects',
    'delete',
    requiresCommandModifier: false,
  ),
  levelSelectAll('Select visible objects', 'mod+a'),
  levelToggleGrid('Toggle level grid', 'mod+g'),
  levelCancel(
    'Cancel gesture or clear selection',
    'escape',
    requiresCommandModifier: false,
  ),
  levelNudgeLeft(
    'Nudge selection left',
    'left',
    requiresCommandModifier: false,
  ),
  levelNudgeRight(
    'Nudge selection right',
    'right',
    requiresCommandModifier: false,
  ),
  levelNudgeUp('Nudge selection up', 'up', requiresCommandModifier: false),
  levelNudgeDown(
    'Nudge selection down',
    'down',
    requiresCommandModifier: false,
  ),
  levelSelectTool('Select tool', 'v', requiresCommandModifier: false),
  levelMoveTool('Move tool', 'm', requiresCommandModifier: false),
  levelPaintTool('Paint tool', 'b', requiresCommandModifier: false),
  levelEraseTool('Erase tool', 'e', requiresCommandModifier: false),
  levelFillTool('Fill tool', 'f', requiresCommandModifier: false),
  levelPlaceTool('Place tool', 'p', requiresCommandModifier: false),
  levelStampTool('Stamp tool', 'l', requiresCommandModifier: false);

  const StudioAction(
    this.label,
    this.defaultBinding, {
    this.requiresCommandModifier = true,
  });
  final String label;
  final String defaultBinding;

  /// Whether this action needs Cmd or Ctrl so it cannot consume ordinary text.
  final bool requiresCommandModifier;
}

/// Parses a binding such as `mod+shift+f` into the activators that trigger it.
///
/// `mod` is the platform's command key: it yields both the Command and the Control
/// variant, so one default works on macOS and elsewhere. `cmd` and `ctrl` pin one.
/// Returns an empty list for text that is not a binding (unknown modifier or key), so
/// a typo in the prefs file disables that shortcut instead of crashing the studio.
List<SingleActivator> parseBinding(String text) {
  final parts = text.toLowerCase().split('+').map((s) => s.trim()).toList();
  if (parts.isEmpty || parts.any((s) => s.isEmpty)) return const [];
  final key = _keys[parts.last];
  if (key == null) return const [];
  if (parts.length == 1) return [SingleActivator(key)];
  var shift = false, alt = false, cmd = false, ctrl = false, mod = false;
  for (final m in parts.sublist(0, parts.length - 1)) {
    switch (m) {
      case 'shift':
        shift = true;
      case 'alt' || 'option':
        alt = true;
      case 'cmd' || 'meta':
        cmd = true;
      case 'ctrl' || 'control':
        ctrl = true;
      case 'mod':
        mod = true;
      default:
        return const [];
    }
  }
  if (!mod && !cmd && !ctrl && !alt) return const [];
  SingleActivator make({required bool c, required bool m}) =>
      SingleActivator(key, shift: shift, alt: alt, control: c, meta: m);
  if (mod) {
    return [make(c: false, m: true), make(c: true, m: false)];
  }
  return [make(c: ctrl, m: cmd)];
}

/// Shows a shortcut in the platform's usual notation without changing its stored
/// binding. For example, `mod+shift+z` becomes `⌘⇧Z` on macOS and
/// `Ctrl+Shift+Z` elsewhere.
String formatShortcut(String binding, {bool? macOS}) {
  final isMac = macOS ?? Platform.isMacOS;
  final parts = binding.toLowerCase().split('+').map((part) => part.trim());
  final values = parts.toList();
  if (values.isEmpty || values.any((part) => part.isEmpty)) {
    return binding.toUpperCase();
  }
  final key = values.last;
  final hasMod = values.contains('mod');
  const modifierNames = {
    'shift',
    'alt',
    'option',
    'cmd',
    'meta',
    'ctrl',
    'control',
    'mod',
  };
  final modifiers = values.sublist(0, values.length - 1);
  if (modifiers.any((modifier) => !modifierNames.contains(modifier)) ||
      !_keys.containsKey(key)) {
    return binding.toUpperCase();
  }
  if (isMac) {
    final symbols = [
      if (!hasMod && modifiers.any((m) => m == 'ctrl' || m == 'control')) '⌃',
      if (modifiers.any((m) => m == 'alt' || m == 'option')) '⌥',
      if (modifiers.contains('shift')) '⇧',
      if (hasMod || modifiers.any((m) => m == 'cmd' || m == 'meta')) '⌘',
    ];
    return '${symbols.join()}${_shortcutKeyLabel(key, macOS: true)}';
  }
  final labels = [
    if (hasMod || modifiers.any((m) => m == 'ctrl' || m == 'control')) 'Ctrl',
    if (!hasMod && modifiers.any((m) => m == 'cmd' || m == 'meta')) 'Cmd',
    if (modifiers.any((m) => m == 'alt' || m == 'option')) 'Alt',
    if (modifiers.contains('shift')) 'Shift',
    _shortcutKeyLabel(key, macOS: false),
  ];
  return labels.join('+');
}

String _shortcutKeyLabel(String key, {required bool macOS}) => switch (key) {
  'escape' => 'Esc',
  'tab' => 'Tab',
  'delete' => macOS ? '⌫' : 'Delete',
  'backspace' => macOS ? '⌫' : 'Backspace',
  'left' => '←',
  'right' => '→',
  'up' => '↑',
  'down' => '↓',
  _ => key.toUpperCase(),
};

final Map<String, LogicalKeyboardKey> _keys = {
  for (var c = 'a'.codeUnitAt(0); c <= 'z'.codeUnitAt(0); c++)
    String.fromCharCode(c): LogicalKeyboardKey.findKeyByKeyId(
      LogicalKeyboardKey.keyA.keyId + (c - 'a'.codeUnitAt(0)),
    )!,
  for (var d = 0; d <= 9; d++)
    '$d': LogicalKeyboardKey.findKeyByKeyId(
      LogicalKeyboardKey.digit0.keyId + d,
    )!,
  'escape': LogicalKeyboardKey.escape,
  'tab': LogicalKeyboardKey.tab,
  'delete': LogicalKeyboardKey.delete,
  'backspace': LogicalKeyboardKey.backspace,
  'left': LogicalKeyboardKey.arrowLeft,
  'right': LogicalKeyboardKey.arrowRight,
  'up': LogicalKeyboardKey.arrowUp,
  'down': LogicalKeyboardKey.arrowDown,
};

/// The studio's active keyboard bindings: defaults with the user's overrides on top.
class ShortcutMap {
  ShortcutMap([Map<StudioAction, String> overrides = const {}])
    : _overrides = Map.of(overrides);

  /// What screens read. Set once at startup from the prefs file.
  static ShortcutMap current = ShortcutMap();

  final Map<StudioAction, String> _overrides;

  /// The binding text for [action], as written (for showing in a menu).
  String bindingFor(StudioAction action) =>
      _overrides[action] ?? action.defaultBinding;

  /// The activators for [action]; empty if its binding text is invalid.
  List<SingleActivator> activatorsFor(StudioAction action) =>
      parseBinding(bindingFor(action));

  /// [CallbackShortcuts] bindings for the actions in [handlers].
  Map<ShortcutActivator, VoidCallback> bindings(
    Map<StudioAction, VoidCallback> handlers,
  ) => {
    for (final e in handlers.entries)
      for (final a in activatorsFor(e.key)) a: e.value,
  };

  /// Pairs of actions whose bindings can fire on the same keys. A conflict makes one
  /// of them unreachable, so the prefs screen and loader surface them.
  List<(StudioAction, StudioAction)> conflicts() {
    final out = <(StudioAction, StudioAction)>[];
    final all = StudioAction.values;
    for (var i = 0; i < all.length; i++) {
      for (var j = i + 1; j < all.length; j++) {
        final a = activatorsFor(all[i]), b = activatorsFor(all[j]);
        final clash = a.any(
          (x) => b.any((y) => _activatorsOverlap(all[i], x, all[j], y)),
        );
        if (clash) out.add((all[i], all[j]));
      }
    }
    return out;
  }

  /// Reads the `shortcuts` object of a prefs document. Unknown actions are ignored
  /// (a newer studio's prefs file still loads in an older one).
  factory ShortcutMap.fromJson(Map<String, dynamic> json) {
    final raw = json['shortcuts'];
    final overrides = <StudioAction, String>{};
    if (raw is Map) {
      for (final action in StudioAction.values) {
        final v = raw[action.name];
        if (v is String) overrides[action] = v;
      }
    }
    return ShortcutMap(overrides);
  }

  Map<String, dynamic> toJson() => {
    'shortcuts': {for (final e in _overrides.entries) e.key.name: e.value},
  };
}

bool _activatorsOverlap(
  StudioAction firstAction,
  SingleActivator first,
  StudioAction secondAction,
  SingleActivator second,
) {
  if (first.trigger != second.trigger ||
      first.alt != second.alt ||
      first.control != second.control ||
      first.meta != second.meta) {
    return false;
  }
  if (first.shift == second.shift) return true;

  // Shift+an unshifted nudge key accelerates the nudge, so it overlaps a
  // different action bound to Shift+that key.
  final firstAcceleratesShift = _isNudge(firstAction) && !first.shift;
  final secondAcceleratesShift = _isNudge(secondAction) && !second.shift;
  return firstAcceleratesShift || secondAcceleratesShift;
}

bool _isNudge(StudioAction action) => switch (action) {
  StudioAction.levelNudgeLeft ||
  StudioAction.levelNudgeRight ||
  StudioAction.levelNudgeUp ||
  StudioAction.levelNudgeDown => true,
  _ => false,
};

/// Where the studio keeps per-user settings: outside any project, so they follow the
/// person and never land in a game's repository.
File studioPrefsFile({Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  final home = e['HOME'] ?? e['USERPROFILE'] ?? '.';
  return File(p.join(home, '.zarvan', 'studio_prefs.json'));
}

/// Loads the shortcut map from [file]. A missing or unreadable file gives the defaults
/// - a broken prefs file must never keep the studio from starting.
ShortcutMap loadShortcuts(File file) {
  try {
    if (!file.existsSync()) return ShortcutMap();
    final json = jsonDecode(file.readAsStringSync());
    return json is Map<String, dynamic>
        ? ShortcutMap.fromJson(json)
        : ShortcutMap();
  } on Object {
    return ShortcutMap();
  }
}

/// Writes [map] to [file], creating its folder.
void saveShortcuts(File file, ShortcutMap map) {
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(map.toJson()),
  );
}

/// The `locale` the user chose in [file], or `en` when unset or unreadable.
String loadLocale(File file) {
  try {
    final json = jsonDecode(file.readAsStringSync());
    final v = json is Map ? json['locale'] : null;
    return v is String && v.isNotEmpty ? v : 'en';
  } on Object {
    return 'en';
  }
}
