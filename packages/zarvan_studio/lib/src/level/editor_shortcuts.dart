import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SingleActivator;

import '../prefs/shortcuts.dart';
import 'level_editor.dart';

/// What a keyboard shortcut does in the level editor. The mapping from keys is
/// kept apart from the screen, so the table is testable and the screen only
/// runs the actions.
enum EditorAction {
  undo,
  redo,
  save,
  duplicateSelected,
  deleteSelected,
  nudgeSelection,
  escape,
  selectAll,
  toggleGrid,
  tool,
}

/// The action a key press triggers, with the tool it selects for [EditorAction.tool].
class ShortcutResult {
  final EditorAction action;
  final EditorTool? tool;
  final Offset? nudge;
  final double nudgeMultiplier;

  const ShortcutResult(
    this.action, [
    this.tool,
    this.nudge,
    this.nudgeMultiplier = 1,
  ]);
}

/// Maps a key press to an editor action, or null when the key does nothing here.
///
/// Tool keys are bare letters, which is why the screen ignores them while a text
/// field has focus; the mapping itself does not know about focus. [command] is
/// Cmd on macOS and Ctrl elsewhere.
ShortcutResult? shortcutFor(
  LogicalKeyboardKey key, {
  required bool command,
  required bool shift,
  bool? meta,
  bool? control,
  bool alt = false,
}) {
  final shortcuts = ShortcutMap.current;
  for (final entry in _editorActions.entries) {
    final isNudge = _nudgeDirections.containsKey(entry.key);
    for (final activator in shortcuts.activatorsFor(entry.key)) {
      final triggerMatches =
          activator.trigger == key ||
          (entry.key == StudioAction.levelDelete &&
              key == LogicalKeyboardKey.backspace &&
              activator.trigger == LogicalKeyboardKey.delete);
      if (!triggerMatches ||
          !_modifiersMatch(
            activator,
            command: command,
            shift: shift,
            meta: meta,
            control: control,
            alt: alt,
            allowShiftAcceleration: isNudge,
          )) {
        continue;
      }
      final direction = _nudgeDirections[entry.key];
      return ShortcutResult(
        entry.value,
        _toolForAction(entry.key),
        direction,
        direction == null || !shift ? 1 : 10,
      );
    }
  }
  return null;
}

bool _modifiersMatch(
  SingleActivator activator, {
  required bool command,
  required bool shift,
  required bool? meta,
  required bool? control,
  required bool alt,
  required bool allowShiftAcceleration,
}) {
  final shiftMatches = allowShiftAcceleration && !activator.shift
      ? true
      : activator.shift == shift;
  if (!shiftMatches || activator.alt != alt) return false;
  if (meta != null || control != null) {
    return activator.meta == (meta ?? false) &&
        activator.control == (control ?? false);
  }
  final requiresCommand = activator.meta || activator.control;
  if (requiresCommand != command) return false;
  return !(activator.meta && activator.control);
}

final _editorActions = <StudioAction, EditorAction>{
  StudioAction.save: EditorAction.save,
  StudioAction.levelUndo: EditorAction.undo,
  StudioAction.levelRedo: EditorAction.redo,
  StudioAction.levelDuplicate: EditorAction.duplicateSelected,
  StudioAction.levelDelete: EditorAction.deleteSelected,
  StudioAction.levelSelectAll: EditorAction.selectAll,
  StudioAction.levelToggleGrid: EditorAction.toggleGrid,
  StudioAction.levelCancel: EditorAction.escape,
  StudioAction.levelSelectTool: EditorAction.tool,
  StudioAction.levelMoveTool: EditorAction.tool,
  StudioAction.levelPaintTool: EditorAction.tool,
  StudioAction.levelEraseTool: EditorAction.tool,
  StudioAction.levelFillTool: EditorAction.tool,
  StudioAction.levelPlaceTool: EditorAction.tool,
  StudioAction.levelStampTool: EditorAction.tool,
  StudioAction.levelNudgeLeft: EditorAction.nudgeSelection,
  StudioAction.levelNudgeRight: EditorAction.nudgeSelection,
  StudioAction.levelNudgeUp: EditorAction.nudgeSelection,
  StudioAction.levelNudgeDown: EditorAction.nudgeSelection,
};

const _nudgeDirections = <StudioAction, Offset>{
  StudioAction.levelNudgeLeft: Offset(-1, 0),
  StudioAction.levelNudgeRight: Offset(1, 0),
  StudioAction.levelNudgeUp: Offset(0, -1),
  StudioAction.levelNudgeDown: Offset(0, 1),
};

EditorTool? _toolForAction(StudioAction action) => switch (action) {
  StudioAction.levelSelectTool => EditorTool.select,
  StudioAction.levelMoveTool => EditorTool.move,
  StudioAction.levelPaintTool => EditorTool.paintTile,
  StudioAction.levelEraseTool => EditorTool.eraseTile,
  StudioAction.levelFillTool => EditorTool.fill,
  StudioAction.levelPlaceTool => EditorTool.placeEntity,
  StudioAction.levelStampTool => EditorTool.stamp,
  _ => null,
};
