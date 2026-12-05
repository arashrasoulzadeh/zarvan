import 'package:flutter/widgets.dart';

/// Selects the semantic intent of an action without prescribing its appearance.
enum ZarvanActionVariant { primary, secondary, quiet, destructive }

/// Selects a compactness level without prescribing dimensions.
enum ZarvanActionSize { compact, regular, large }

/// Selects the semantic meaning of a status without prescribing its color.
enum ZarvanStatusTone { neutral, success, warning, danger, info }

/// Describes one option in a selectable control.
class ZarvanOption<T> {
  /// Creates an option with a stable value, label, and optional icon or tooltip.
  const ZarvanOption({
    required this.value,
    required this.label,
    this.icon,
    this.tooltip,
    this.enabled = true,
  });

  /// The value reported when this option is selected.
  final T value;

  /// The text shown for this option.
  final String label;

  /// An optional symbolic icon for the option.
  final IconData? icon;

  /// Additional guidance shown when the option is disabled or hovered.
  final String? tooltip;

  /// Whether the option can be selected.
  final bool enabled;
}

/// Describes a navigation item independently of any platform styling.
class ZarvanNavigationItem {
  /// Creates a navigation item.
  const ZarvanNavigationItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  /// The item's accessible name.
  final String label;

  /// The item's symbolic icon.
  final IconData icon;

  /// Whether the item represents the current destination.
  final bool selected;

  /// Called when the item is activated.
  final VoidCallback? onPressed;
}

/// Describes a label/value pair for inspectors and property panels.
class ZarvanMetadataItem {
  /// Creates one metadata row.
  const ZarvanMetadataItem({
    required this.label,
    required this.value,
    this.selectable = false,
  });

  /// The property name.
  final String label;

  /// The property value.
  final String value;

  /// Whether users can select and copy the value.
  final bool selectable;
}

/// Describes a breadcrumb in a navigation path.
class ZarvanBreadcrumbItem {
  /// Creates one breadcrumb.
  const ZarvanBreadcrumbItem({required this.label, this.onPressed});

  /// The breadcrumb text.
  final String label;

  /// Called when the breadcrumb is activated.
  final VoidCallback? onPressed;
}
