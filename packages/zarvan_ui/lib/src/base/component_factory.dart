import 'package:flutter/widgets.dart';

import 'components.dart';

/// Renders semantic components without exposing theme or platform details.
///
/// Applications depend on this contract; a desktop, mobile, or custom renderer
/// can provide its own implementation while preserving the same component API.
abstract interface class ZarvanUiComponents {
  /// Renders a text action with a semantic variant and optional leading icon.
  Widget button({
    required Widget child,
    required ZarvanActionVariant variant,
    required VoidCallback? onPressed,
    IconData? icon,
    ZarvanActionSize size = ZarvanActionSize.regular,
  });

  /// Renders a compact icon action with an accessible tooltip.
  Widget iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    ZarvanActionVariant variant = ZarvanActionVariant.quiet,
  });

  /// Renders a text input with an optional leading icon.
  Widget textField({
    TextEditingController? controller,
    required String hintText,
    IconData? prefixIcon,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    bool autofocus = false,
  });

  /// Renders a labelled selection control.
  Widget select<T>({
    required T value,
    required List<ZarvanOption<T>> options,
    required ValueChanged<T?> onChanged,
    String? label,
  });

  /// Renders a labelled boolean control.
  Widget toggle({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  });

  /// Renders mutually exclusive options as a segmented control.
  Widget segmented<T>({
    required List<ZarvanOption<T>> options,
    required T value,
    required ValueChanged<T> onChanged,
  });

  /// Renders a semantic status label.
  Widget badge({
    required String label,
    ZarvanStatusTone tone = ZarvanStatusTone.neutral,
    IconData? icon,
  });

  /// Renders a bordered content surface.
  Widget surface({required Widget child, EdgeInsetsGeometry? padding});

  /// Renders a selectable destination in desktop navigation.
  Widget navigationItem(ZarvanNavigationItem item);

  /// Renders one property name and value pair.
  Widget metadataRow(ZarvanMetadataItem item);

  /// Renders a selectable row with a leading graphic and optional detail.
  Widget listRow({
    required Widget leading,
    required String title,
    String? subtitle,
    Widget? trailing,
    bool selected = false,
    VoidCallback? onPressed,
  });

  /// Renders a reusable preview card.
  Widget previewCard({
    required Widget preview,
    required String title,
    String? subtitle,
    bool selected = false,
    VoidCallback? onPressed,
  });

  /// Renders a helpful empty state with an optional action.
  Widget emptyState({
    required IconData icon,
    required String title,
    required String description,
    String? actionLabel,
    VoidCallback? onAction,
  });

  /// Renders a section heading with optional trailing controls.
  Widget sectionHeader({required String title, Widget? trailing});

  /// Renders a breadcrumb path.
  Widget breadcrumbs(List<ZarvanBreadcrumbItem> items);

  /// Renders a progress indicator.
  Widget progressIndicator({double? value});

  /// Renders a divider using the active renderer's conventions.
  Widget divider({bool vertical = false});
}
