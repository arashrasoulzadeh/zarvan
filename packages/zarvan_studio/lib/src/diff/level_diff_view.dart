import 'dart:convert';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

import '../prefs/strings.dart';

/// The differences between two levels as a list a designer can read: entities added (green), removed (red) and
/// per-field changes to components, with the old and new value side by side. The data comes from the engine's
/// own [diffLevels], the same comparison `zarvan studio diff` prints.
class LevelDiffView extends StatelessWidget {
  const LevelDiffView({super.key, required this.diff});

  final LevelDiff diff;

  static String _name(BuildContext context, LevelEntity e) =>
      e.name ??
      StudioStrings.t('diff.unnamedEntity', {
        'components': e.components.keys.join(', '),
      });

  @override
  Widget build(BuildContext context) {
    if (diff.isEmpty) {
      return Center(
        child: Text(
          StudioStrings.t('diff.noDifferences'),
          key: const Key('diff-empty'),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    Widget line(Key key, IconData icon, Color color, String text) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color, semanticLabel: text),
          const SizedBox(width: 6),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return ListView(
      key: const Key('diff-list'),
      padding: const EdgeInsets.all(12),
      children: [
        for (final e in diff.added)
          line(
            Key('diff-added-${_name(context, e)}'),
            Icons.add_circle_outline,
            Colors.green,
            StudioStrings.t('diff.addedEntity', {'name': _name(context, e)}),
          ),
        for (final e in diff.removed)
          line(
            Key('diff-removed-${_name(context, e)}'),
            Icons.remove_circle_outline,
            scheme.error,
            StudioStrings.t('diff.removedEntity', {'name': _name(context, e)}),
          ),
        for (final c in diff.changed)
          for (final comp in c.components)
            if (comp.isAdded)
              line(
                Key('diff-comp-added-${c.name}.${comp.component}'),
                Icons.add_circle_outline,
                Colors.green,
                StudioStrings.t('diff.addedComponent', {
                  'entity': c.name,
                  'component': comp.component,
                  'value': jsonEncode(comp.after),
                }),
              )
            else if (comp.isRemoved)
              line(
                Key('diff-comp-removed-${c.name}.${comp.component}'),
                Icons.remove_circle_outline,
                scheme.error,
                StudioStrings.t('diff.removedComponent', {
                  'entity': c.name,
                  'component': comp.component,
                }),
              )
            else
              for (final f in comp.fields)
                line(
                  Key('diff-field-${c.name}.${comp.component}.$f'),
                  Icons.edit_outlined,
                  scheme.primary,
                  StudioStrings.t('diff.changedField', {
                    'entity': c.name,
                    'component': comp.component,
                    'field': f,
                    'before': jsonEncode(comp.before![f]),
                    'after': jsonEncode(comp.after![f]),
                  }),
                ),
      ],
    );
  }
}

/// Shows what changed in [after] compared with [before] (usually the saved file against the open editor).
Future<void> showLevelChanges(
  BuildContext context, {
  required LevelDocument before,
  required LevelDocument after,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('changes-dialog'),
    title: Text(StudioStrings.t('diff.unsavedChanges')),
    content: SizedBox(
      width: 520,
      height: 320,
      child: LevelDiffView(diff: diffLevels(before, after)),
    ),
    actions: [
      context.zarvanUi.button(
        variant: ZarvanActionVariant.quiet,
        onPressed: () => Navigator.of(context).pop(),
        child: Text(StudioStrings.t('common.close')),
      ),
    ],
  ),
);
