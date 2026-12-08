import 'package:zarvan_core/zarvan_core.dart';
import 'package:material_ui/material_ui.dart';

import '../level/level_editor.dart';
import '../prefs/strings.dart';

/// Lists the level's problems as the validator reports them, live as the level is
/// edited. Clicking a problem selects the entity it belongs to, so the inspector
/// opens on the broken component. Collapsed by default so it does not crowd the
/// canvas when a level is clean.
class ValidationPanel extends StatelessWidget {
  final LevelEditor editor;

  /// Called after a problem's entity is selected, so the screen can redraw.
  final VoidCallback onSelect;

  /// Optional callback invoked with the clicked [LevelIssue] so the host
  /// screen can also focus the affected component and field in the inspector.
  final ValueChanged<LevelIssue>? onSelectIssue;

  const ValidationPanel({
    super.key,
    required this.editor,
    required this.onSelect,
    this.onSelectIssue,
  });

  @override
  Widget build(BuildContext context) {
    final issues = editor.issues;
    final errors = issues
        .where((i) => i.severity == IssueSeverity.error)
        .length;
    final warnings = issues.length - errors;
    final theme = Theme.of(context);

    return ExpansionTile(
      key: const Key('validation-panel'),
      title: Text(
        issues.isEmpty
            ? StudioStrings.t('validation_panel.no_problems')
            : StudioStrings.t('validation_panel.problems_count', {
                'errors': errors,
                'warnings': warnings,
              }),
        style: TextStyle(color: errors > 0 ? theme.colorScheme.error : null),
      ),
      initiallyExpanded: false,
      children: [
        if (issues.isEmpty)
          ListTile(
            dense: true,
            title: Text(
              StudioStrings.t('validation_panel.this_level_has_no_problems'),
            ),
          ),
        for (var i = 0; i < issues.length; i++)
          ListTile(
            key: Key('problem-$i'),
            dense: true,
            leading: Icon(
              issues[i].severity == IssueSeverity.error
                  ? Icons.error_outline
                  : Icons.warning_amber_outlined,
              color: issues[i].severity == IssueSeverity.error
                  ? theme.colorScheme.error
                  : theme.colorScheme.tertiary,
            ),
            title: Text(issues[i].toString()),
            onTap: issues[i].entityIndex < 0
                ? null
                : () {
                    editor.selectIndex(issues[i].entityIndex);
                    onSelectIssue?.call(issues[i]);
                    onSelect();
                  },
          ),
      ],
    );
  }
}
