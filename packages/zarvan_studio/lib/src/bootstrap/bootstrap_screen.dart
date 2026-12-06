import 'package:zarvan_core/zarvan_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

import 'bootstrapper.dart';
import '../prefs/strings.dart';

/// The bootstrap / updates window (design §2.13): what the release server offers, what
/// each item would change, and a choice per item. Nothing is downloaded until an item is
/// accepted and Install is pressed. A server that cannot be reached, or a manifest that fails
/// its signature check, is said plainly, and the studio keeps working with what is cached.
class BootstrapScreen extends StatefulWidget {
  const BootstrapScreen({super.key, required this.bootstrapper});

  final Bootstrapper bootstrapper;

  @override
  State<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends State<BootstrapScreen> {
  BootstrapPlan? _plan;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _plan = null;
    });
    final plan = await widget.bootstrapper.check();
    if (mounted) setState(() => _plan = plan);
  }

  Future<void> _install() async {
    final plan = _plan;
    if (plan == null || _busy) return;
    setState(() => _busy = true);
    await widget.bootstrapper.installAccepted(
      plan.items,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    if (mounted) setState(() => _busy = false);
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _why(ManifestRejection? r) => switch (r) {
    ManifestRejection.unsigned => StudioStrings.t(
      'bootstrap_screen.unsignedManifest',
    ),
    ManifestRejection.invalidSignature => StudioStrings.t(
      'bootstrap_screen.invalidSignature',
    ),
    ManifestRejection.checksumMismatch => StudioStrings.t(
      'bootstrap_screen.checksumMismatch',
    ),
    null => StudioStrings.t('bootstrap_screen.unverifiedManifest'),
  };

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(
        title: Text(StudioStrings.t('bootstrap_screen.updates_and_downloads')),
        actions: [
          KeyedSubtree(
            key: const Key('bootstrap-refresh'),
            child: context.zarvanUi.iconButton(
              icon: Icons.refresh,
              tooltip: StudioStrings.t('bootstrap_screen.check_again'),
              onPressed: _busy ? null : _refresh,
            ),
          ),
        ],
      ),
      body: plan == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (plan.problem == PlanProblem.offline)
                  MaterialBanner(
                    key: const Key('bootstrap-offline'),
                    content: Text(
                      StudioStrings.t('bootstrap_screen.offline', {
                        'detail': plan.detail,
                      }),
                    ),
                    actions: [
                      KeyedSubtree(
                        key: const Key('bootstrap-retry-check'),
                        child: context.zarvanUi.button(
                          variant: ZarvanActionVariant.secondary,
                          onPressed: _refresh,
                          child: Text(
                            StudioStrings.t('bootstrap_screen.try_again'),
                          ),
                        ),
                      ),
                    ],
                  ),
                if (plan.problem == PlanProblem.rejected)
                  MaterialBanner(
                    key: const Key('bootstrap-rejected'),
                    content: Text(
                      StudioStrings.t('bootstrap_screen.rejected', {
                        'reason': _why(plan.rejection),
                      }),
                    ),
                    actions: const [SizedBox.shrink()],
                  ),
                if (plan.problem == PlanProblem.none && plan.items.isEmpty)
                  Expanded(
                    child: Center(
                      child: Text(
                        StudioStrings.t('bootstrap_screen.empty'),
                        key: const Key('bootstrap-empty'),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView(
                      children: [for (final item in plan.items) _row(item)],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: KeyedSubtree(
                      key: const Key('bootstrap-install'),
                      child: context.zarvanUi.button(
                        variant: ZarvanActionVariant.primary,
                        onPressed:
                            _busy ||
                                !plan.items.any(
                                  (i) =>
                                      i.decision == Decision.accept &&
                                      i.status != InstallStatus.installed,
                                )
                            ? null
                            : _install,
                        child: Text(
                          StudioStrings.t('bootstrap_screen.install_accepted'),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _row(BootstrapItem bi) {
    final name = bi.item.name;
    final stateLabel = switch (bi.state) {
      ItemState.missing => StudioStrings.t('bootstrap_screen.new'),
      ItemState.updateAvailable => StudioStrings.t('bootstrap_screen.update'),
      ItemState.current => StudioStrings.t('bootstrap_screen.upToDate'),
    };
    final status = switch (bi.status) {
      InstallStatus.installed => StudioStrings.t(
        'bootstrap_screen.installedVerified',
      ),
      InstallStatus.downloading => StudioStrings.t(
        'bootstrap_screen.downloading',
        {'percent': (bi.progress * 100).round()},
      ),
      InstallStatus.failed => StudioStrings.t('bootstrap_screen.failed', {
        'error': bi.error,
      }),
      InstallStatus.notStarted => null,
    };
    return ListTile(
      key: Key('bootstrap-item-$name'),
      title: Text(name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$stateLabel · ${_size(bi.item.size)}'),
          if (status != null) Text(status, key: Key('bootstrap-status-$name')),
          if (bi.status == InstallStatus.downloading)
            LinearProgressIndicator(value: bi.progress),
        ],
      ),
      trailing: bi.state == ItemState.current
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (bi.status == InstallStatus.failed)
                  KeyedSubtree(
                    key: Key('bootstrap-retry-$name'),
                    child: context.zarvanUi.button(
                      variant: ZarvanActionVariant.quiet,
                      onPressed: _busy ? null : _install,
                      child: Text(StudioStrings.t('bootstrap_screen.retry')),
                    ),
                  ),
                context.zarvanUi.segmented<Decision>(
                  key: Key('bootstrap-decision-$name'),
                  emptySelectionAllowed: true,
                  enabled: !_busy && bi.status != InstallStatus.installed,
                  options: [
                    ZarvanOption(
                      value: Decision.accept,
                      label: StudioStrings.t('bootstrap_screen.accept'),
                    ),
                    ZarvanOption(
                      value: Decision.defer,
                      label: StudioStrings.t('bootstrap_screen.later'),
                    ),
                    ZarvanOption(
                      value: Decision.skip,
                      label: StudioStrings.t('bootstrap_screen.skip'),
                    ),
                  ],
                  value: bi.decision == Decision.pending ? null : bi.decision,
                  onChanged: (choice) {
                    if (choice == null) return;
                    if (choice == Decision.skip) {
                      widget.bootstrapper.skip(bi);
                    } else {
                      bi.decision = choice;
                    }
                    setState(() {});
                  },
                ),
              ],
            ),
    );
  }
}
