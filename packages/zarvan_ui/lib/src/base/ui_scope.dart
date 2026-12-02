import 'package:flutter/widgets.dart';

import 'component_factory.dart';

/// Makes a component renderer available to descendants without theme coupling.
class ZarvanUiScope extends InheritedWidget {
  /// Provides [components] to the widget subtree.
  const ZarvanUiScope({
    super.key,
    required this.components,
    required super.child,
  });

  /// The renderer used by components in this subtree.
  final ZarvanUiComponents components;

  /// Returns the nearest renderer and subscribes to renderer changes.
  static ZarvanUiComponents of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ZarvanUiScope>();
    assert(scope != null, 'No ZarvanUiScope found above this context.');
    return scope!.components;
  }

  @override
  bool updateShouldNotify(ZarvanUiScope oldWidget) =>
      components != oldWidget.components;
}

/// Provides concise access to the active renderer from a build context.
extension ZarvanUiBuildContext on BuildContext {
  /// The renderer installed by the nearest [ZarvanUiScope].
  ZarvanUiComponents get zarvanUi => ZarvanUiScope.of(this);
}
