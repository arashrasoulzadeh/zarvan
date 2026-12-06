import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

/// Resolves Studio's active component renderer from the nearest UI scope.
ZarvanUiComponents studioUiComponents(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<ZarvanUiScope>()?.components ??
    const ZarvanDesktopComponents();

/// Supplies Studio's default component renderer to screens embedded outside
/// [ZarvanStudioApp], while preserving a host-provided renderer when present.
class StudioComponentScope extends StatelessWidget {
  const StudioComponentScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.dependOnInheritedWidgetOfExactType<ZarvanUiScope>() != null) {
      return child;
    }

    final inheritedTheme = Theme.of(context);
    final palette =
        inheritedTheme.extension<ZarvanDesktopPalette>() ??
        ZarvanDesktopThemeData.dark.palette;
    final extensions = [
      for (final extension in inheritedTheme.extensions.values)
        if (extension is! ZarvanDesktopPalette) extension,
      palette,
    ];
    return Theme(
      data: inheritedTheme.copyWith(extensions: extensions),
      child: ZarvanUiScope(
        components: const ZarvanDesktopComponents(),
        child: child,
      ),
    );
  }
}
