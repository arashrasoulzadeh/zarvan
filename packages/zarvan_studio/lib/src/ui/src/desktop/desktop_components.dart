import 'package:material_ui/material_ui.dart';

import '../base/component_factory.dart';
import '../base/components.dart';
import 'desktop_theme.dart';

/// The Studio wordmark used on the launcher and in project headers.
class ZarvanStudioBrand extends StatelessWidget {
  const ZarvanStudioBrand({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = ZarvanDesktopPalette.of(context).accent;
    return Semantics(
      label: 'ZARVAN Studio',
      child: ExcludeSemantics(
        child: SizedBox(
          width: compact ? 105 : 150,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CustomPaint(
                  size: Size.square(compact ? 24 : 34),
                  painter: _StudioMarkPainter(accent),
                ),
                SizedBox(width: compact ? 7 : 12),
                Text(
                  compact ? 'ZARVAN' : 'ZARVAN Studio',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StudioMarkPainter extends CustomPainter {
  const _StudioMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 32;
    final path = Path()
      ..moveTo(6 * unit, 3 * unit)
      ..lineTo(32 * unit, 3 * unit)
      ..lineTo(27 * unit, 10 * unit)
      ..lineTo(12 * unit, 22 * unit)
      ..lineTo(29 * unit, 22 * unit)
      ..lineTo(24 * unit, 29 * unit)
      ..lineTo(0, 29 * unit)
      ..lineTo(5 * unit, 22 * unit)
      ..lineTo(20 * unit, 10 * unit)
      ..lineTo(1 * unit, 10 * unit)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_StudioMarkPainter oldDelegate) =>
      color != oldDelegate.color;
}

/// Renders the theme-neutral ZARVAN component contract with desktop patterns.
class ZarvanDesktopComponents implements ZarvanUiComponents {
  static const double _surfaceRadius = 8;

  /// Creates the default desktop component renderer.
  const ZarvanDesktopComponents();

  @override
  Widget button({
    required Widget child,
    required ZarvanActionVariant variant,
    required VoidCallback? onPressed,
    IconData? icon,
    ZarvanActionSize size = ZarvanActionSize.regular,
  }) => Builder(
    builder: (context) {
      final palette = ZarvanDesktopPalette.of(context);
      final padding = switch (size) {
        ZarvanActionSize.compact => const EdgeInsets.symmetric(
          horizontal: 9,
          vertical: 6,
        ),
        ZarvanActionSize.regular => const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 9,
        ),
        ZarvanActionSize.large => const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 13,
        ),
      };
      final label = icon == null
          ? child
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17),
                const SizedBox(width: 8),
                Flexible(child: child),
              ],
            );
      switch (variant) {
        case ZarvanActionVariant.primary:
          return FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              overlayColor: palette.accentHover.withValues(alpha: .24),
              padding: padding,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: label,
          );
        case ZarvanActionVariant.secondary:
          return OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              padding: padding,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: label,
          );
        case ZarvanActionVariant.quiet:
          return TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              padding: padding,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: label,
          );
        case ZarvanActionVariant.destructive:
          return FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: palette.danger,
              foregroundColor: Colors.white,
              overlayColor: palette.danger.withValues(alpha: .24),
              padding: padding,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: label,
          );
      }
    },
  );

  @override
  Widget iconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    String? badgeLabel,
    ZarvanActionVariant variant = ZarvanActionVariant.quiet,
    ZarvanActionSize size = ZarvanActionSize.compact,
    bool selected = false,
  }) => Builder(
    builder: (context) {
      final palette = ZarvanDesktopPalette.of(context);
      final dimension = switch (size) {
        ZarvanActionSize.compact => 48.0,
        ZarvanActionSize.regular => 48.0,
        ZarvanActionSize.large => 56.0,
      };
      return IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: badgeLabel == null
            ? Icon(icon)
            : Badge(label: Text(badgeLabel), child: Icon(icon)),
        isSelected: selected,
        visualDensity: VisualDensity.standard,
        constraints: BoxConstraints.tightFor(
          width: dimension,
          height: dimension,
        ),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          foregroundColor: variant == ZarvanActionVariant.destructive
              ? palette.danger
              : selected
              ? palette.accent
              : null,
          backgroundColor: selected
              ? palette.accent.withValues(alpha: .16)
              : variant == ZarvanActionVariant.secondary
              ? palette.elevated
              : null,
        ),
      );
    },
  );

  @override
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
  }) {
    final decoration = InputDecoration(
      isDense: true,
      hintText: hintText,
      labelText: labelText,
      helperText: helperText,
      errorText: errorText,
      prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 19),
    );
    if (initialValue != null) {
      return TextFormField(
        key: key,
        initialValue: initialValue,
        focusNode: focusNode,
        autofocus: autofocus,
        enabled: enabled,
        keyboardType: keyboardType,
        onChanged: onChanged,
        onFieldSubmitted: onSubmitted,
        decoration: decoration,
      );
    }
    return TextField(
      key: key,
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      enabled: enabled,
      keyboardType: keyboardType,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: decoration,
    );
  }

  @override
  Widget select<T>({
    Key? key,
    required T value,
    required List<ZarvanOption<T>> options,
    required ValueChanged<T?> onChanged,
    String? label,
    bool enabled = true,
  }) => DropdownButtonFormField<T>(
    key: key,
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label, isDense: true),
    items: [
      for (final option in options)
        DropdownMenuItem<T>(
          value: option.value,
          enabled: option.enabled,
          child: Row(
            children: [
              if (option.icon != null) ...[
                Icon(option.icon, size: 17),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(option.label, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ),
    ],
    onChanged: enabled ? onChanged : null,
  );

  @override
  Widget toggle({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => CheckboxListTile(
    value: value,
    dense: true,
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(label),
    onChanged: (next) => onChanged(next ?? false),
  );

  @override
  Widget switchControl({
    Key? key,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => Semantics(
    label: label,
    child: Switch(key: key, value: value, onChanged: onChanged),
  );

  @override
  Widget segmented<T>({
    Key? key,
    required List<ZarvanOption<T>> options,
    required T? value,
    required ValueChanged<T?> onChanged,
    bool emptySelectionAllowed = false,
    bool enabled = true,
  }) => SegmentedButton<T>(
    key: key,
    showSelectedIcon: false,
    emptySelectionAllowed: emptySelectionAllowed,
    segments: [
      for (final option in options)
        ButtonSegment<T>(
          value: option.value,
          label: Text(option.label),
          icon: option.icon == null ? null : Icon(option.icon, size: 16),
          tooltip: option.tooltip,
          enabled: option.enabled,
        ),
    ],
    selected: value == null ? <T>{} : {value},
    onSelectionChanged: enabled
        ? (selected) => onChanged(selected.isEmpty ? null : selected.first)
        : null,
  );

  @override
  Widget badge({
    required String label,
    ZarvanStatusTone tone = ZarvanStatusTone.neutral,
    IconData? icon,
  }) => Builder(
    builder: (context) {
      final palette = ZarvanDesktopPalette.of(context);
      final color = switch (tone) {
        ZarvanStatusTone.neutral => Theme.of(
          context,
        ).colorScheme.onSurfaceVariant,
        ZarvanStatusTone.success => palette.success,
        ZarvanStatusTone.warning => palette.warning,
        ZarvanStatusTone.danger => palette.danger,
        ZarvanStatusTone.info => palette.info,
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: color.withValues(alpha: .36)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
    },
  );

  @override
  Widget surface({required Widget child, EdgeInsetsGeometry? padding}) =>
      Builder(
        builder: (context) {
          final palette = ZarvanDesktopPalette.of(context);
          return Material(
            color: palette.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_surfaceRadius),
              side: BorderSide(color: palette.border),
            ),
            child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
          );
        },
      );

  @override
  Widget navigationItem(ZarvanNavigationItem item) => Builder(
    builder: (context) {
      final palette = ZarvanDesktopPalette.of(context);
      final colorScheme = Theme.of(context).colorScheme;
      return Material(
        color: item.selected
            ? palette.accent.withValues(alpha: .13)
            : Colors.transparent,
        child: InkWell(
          onTap: item.onPressed,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  color: item.selected ? palette.accent : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  item.icon,
                  size: 19,
                  color: item.selected
                      ? palette.accent
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: item.selected
                          ? colorScheme.onSurface
                          : colorScheme.onSurfaceVariant,
                      fontWeight: item.selected
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget metadataRow(ZarvanMetadataItem item) => Builder(
    builder: (context) {
      final textTheme = Theme.of(context).textTheme;
      final secondary = Theme.of(context).colorScheme.onSurfaceVariant;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.label,
              style: textTheme.labelMedium?.copyWith(color: secondary),
            ),
            const SizedBox(height: 3),
            if (item.selectable)
              SelectableText(item.value, style: textTheme.bodyMedium)
            else
              Text(item.value, style: textTheme.bodyMedium),
          ],
        ),
      );
    },
  );

  @override
  Widget listRow({
    required Widget leading,
    required String title,
    String? subtitle,
    Widget? trailing,
    bool selected = false,
    VoidCallback? onPressed,
  }) => Builder(
    builder: (context) {
      final palette = ZarvanDesktopPalette.of(context);
      final scheme = Theme.of(context).colorScheme;
      return Material(
        color: selected
            ? palette.accent.withValues(alpha: .13)
            : Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  color: selected ? palette.accent : Colors.transparent,
                  width: 2,
                ),
                bottom: BorderSide(color: palette.border.withValues(alpha: .5)),
              ),
            ),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing],
              ],
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget previewCard({
    required Widget preview,
    required String title,
    String? subtitle,
    bool selected = false,
    VoidCallback? onPressed,
  }) => Builder(
    builder: (context) {
      final palette = ZarvanDesktopPalette.of(context);
      return Material(
        color: selected ? palette.accent.withValues(alpha: .12) : palette.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(
            color: selected ? palette.accent : palette.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: preview),
                const SizedBox(height: 7),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (subtitle != null)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  @override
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
  }) => Builder(
    builder: (context) {
      final palette = ZarvanDesktopPalette.of(context);
      final theme = Theme.of(context);
      return Material(
        key: key,
        color: selected ? palette.accent.withValues(alpha: .12) : palette.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(
            color: selected ? palette.accent : palette.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.accent.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: SizedBox(
                        width: 30,
                        height: 30,
                        child: Icon(icon, size: 17, color: palette.accent),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.arrow_back
                          : Icons.arrow_forward,
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.2,
                    ),
                  ),
                ),
                if (category != null || statusLabel != null) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (category != null) badge(label: category),
                      if (statusLabel != null)
                        badge(label: statusLabel, tone: statusTone),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget emptyState({
    required IconData icon,
    required String title,
    required String description,
    String? actionLabel,
    VoidCallback? onAction,
  }) => Builder(
    builder: (context) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 56,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              FilledButton(onPressed: onAction, child: Text(actionLabel)),
            ],
          ],
        ),
      ),
    ),
  );

  @override
  Widget sectionHeader({required String title, Widget? trailing}) => Row(
    children: [
      Expanded(
        child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      ?trailing,
    ],
  );

  @override
  Widget breadcrumbs(List<ZarvanBreadcrumbItem> items) => Builder(
    builder: (context) => Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0)
            Icon(
              Icons.chevron_right,
              size: 16,
              color: ZarvanDesktopPalette.of(context).border,
            ),
          if (items[index].onPressed case final onPressed?)
            TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(items[index].label),
            )
          else
            Text(
              items[index].label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: index == items.length - 1
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: index == items.length - 1
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
        ],
      ],
    ),
  );

  @override
  Widget progressIndicator({double? value}) =>
      LinearProgressIndicator(value: value, minHeight: 2);

  @override
  Widget divider({bool vertical = false}) =>
      vertical ? const VerticalDivider(width: 1) : const Divider(height: 1);
}
