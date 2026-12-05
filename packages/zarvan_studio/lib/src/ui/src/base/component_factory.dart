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

  /// Renders a sized icon action with a tooltip, selection, and optional badge.
  Widget iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    String? badgeLabel,
    ZarvanActionVariant variant = ZarvanActionVariant.quiet,
    ZarvanActionSize size = ZarvanActionSize.compact,
    bool selected = false,
  });

  /// Renders a text input with an optional leading icon.
  ///
  /// Provide either [controller] for a long-lived value or [initialValue] for
  /// a form field; do not provide both.
  Widget textField({
    Key? key,
    TextEditingController? controller,
    FocusNode? focusNode,
    String? initialValue,
    required String hintText,
    String? labelText,
    String? helperText,
    String? errorText,
    IconData? prefixIcon,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    bool autofocus = false,
    bool enabled = true,
  });

  /// Renders a labelled selection control with optional disabled state.
  ///
  /// [key] identifies the underlying control; [enabled] disables the whole
  /// selector while a containing form is unavailable.
  Widget select<T>({
    Key? key,
    required T value,
    required List<ZarvanOption<T>> options,
    required ValueChanged<T?> onChanged,
    String? label,
    bool enabled = true,
  });

  /// Renders a labelled boolean control.
  Widget toggle({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  });

  /// Renders a compact switch with an accessible label supplied by the host.
  Widget switchControl({
    Key? key,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  });

  /// Renders mutually exclusive options as a segmented control.
  ///
  /// [value] may be null only when [emptySelectionAllowed] is true. Set
  /// [enabled] to false while the containing action is unavailable.
  Widget segmented<T>({
    Key? key,
    required List<ZarvanOption<T>> options,
    required T? value,
    required ValueChanged<T?> onChanged,
    bool emptySelectionAllowed = false,
    bool enabled = true,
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

  /// Renders a compact catalog entry with an icon, description, and category.
  /// A null [onPressed] disables its tap action; [selected] marks the active
  /// destination with the renderer's accent treatment.
  /// [statusLabel] adds a secondary badge, warning-toned by default.
  Widget catalogCard({
    Key? key,
    required IconData icon,
    required String title,
    required String description,
    String? category,
    String? statusLabel,
    ZarvanStatusTone statusTone = ZarvanStatusTone.warning,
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
