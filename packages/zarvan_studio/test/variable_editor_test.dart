import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_studio/src/level/variable_editor.dart';
import 'package:zarvan_studio/src/plugins/studio_plugins.dart';

void main() {
  test('plugin hook schemas are available to Studio and preview', () {
    StudioPlugins.register(
      StudioPlugin(
        name: 'test',
        variableHooks: (registry) => registry.registerAfter(
          const VariableHookSchema('observe', before: false),
          (store, parameters) => (change) {},
        ),
      ),
    );
    addTearDown(StudioPlugins.clear);
    expect(
      StudioPlugins.createVariableHookRegistry().schemas.map((s) => s.id),
      contains('observe'),
    );
  });

  testWidgets('definition edits are applied through undoable commands', (
    tester,
  ) async {
    final document = LevelDocument();
    final history = CommandHistory(document);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final program = await showDialog<VariableProgram>(
                  context: context,
                  builder: (_) => VariableEditorDialog(document: document),
                );
                if (program != null) {
                  history.execute(SetVariableProgramCommand(program));
                }
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add variable'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Coins');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(document.variableProgram.definitions.single.name, 'Coins');
    history.undo();
    expect(document.variableProgram.isEmpty, isTrue);
    history.redo();
    expect(document.variableProgram.definitions.single.name, 'Coins');
  });

  testWidgets('live edits affect preview values and history', (tester) async {
    final store = VariableStore([
      VariableDefinition(
        id: 'coins',
        name: 'Coins',
        scope: VariableScope.game,
        type: VariableType.integer,
        defaultValue: 0,
      ),
    ]);
    final world = World(width: 10, height: 10, variables: store);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 300, child: VariableLivePanel(world: world)),
        ),
      ),
    );
    await tester.tap(find.text('Coins = 0'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '5');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(store.read(const VariableAddress('coins')), 5);
    await tester.tap(find.text('Change history'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0 → 5'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    world.dispose();
  });
}
