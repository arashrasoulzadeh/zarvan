import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../prefs/strings.dart';
import 'code_flow.dart';

/// A pannable, zoomable graph of project functions and their call relationships.
class CodeFlowPanel extends StatefulWidget {
  const CodeFlowPanel({
    super.key,
    required this.functions,
    required this.currentFile,
    required this.onOpenLocation,
    required this.onBack,
  });

  final List<CodeFlowFunction> functions;
  final String currentFile;
  final void Function(String filePath, int line) onOpenLocation;
  final VoidCallback onBack;

  @override
  State<CodeFlowPanel> createState() => _CodeFlowPanelState();
}

class _CodeFlowPanelState extends State<CodeFlowPanel> {
  final TextEditingController _search = TextEditingController();
  final TransformationController _transform = TransformationController();
  _FlowScope _scope = _FlowScope.all;
  bool _scripts = true;

  @override
  void dispose() {
    _search.dispose();
    _transform.dispose();
    super.dispose();
  }

  List<CodeFlowFunction> get _visibleFunctions {
    final query = _search.text.trim().toLowerCase();
    final currentFile = p.normalize(p.absolute(widget.currentFile));
    final visible = widget.functions.where((function) {
      final current = p.normalize(p.absolute(function.filePath)) == currentFile;
      final matchesScope = switch (_scope) {
        _FlowScope.all => true,
        _FlowScope.current => current,
        _FlowScope.project => function.scope == 'Project',
        _FlowScope.engine => function.scope.startsWith('Engine'),
      };
      final matchesText =
          query.isEmpty ||
          function.name.toLowerCase().contains(query) ||
          function.signature.toLowerCase().contains(query) ||
          function.filePath.toLowerCase().contains(query);
      return function.isFile == _scripts && matchesScope && matchesText;
    }).toList();
    int rank(CodeFlowFunction function) {
      if (p.normalize(p.absolute(function.filePath)) == currentFile) return 0;
      if (function.scope == 'Project') return 1;
      return 2;
    }

    visible.sort((a, b) {
      final byScope = rank(a).compareTo(rank(b));
      if (byScope != 0) return byScope;
      final byFile = a.filePath.compareTo(b.filePath);
      return byFile != 0 ? byFile : a.line.compareTo(b.line);
    });
    return visible;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final functions = _visibleFunctions;
    final currentFile = p.normalize(p.absolute(widget.currentFile));
    final columns = 4;
    const nodeWidth = 278.0;
    const nodeHeight = 280.0;
    const gapX = 64.0;
    const gapY = 58.0;
    const padding = 28.0;
    final rows = (functions.length / columns).ceil().clamp(1, 100000);
    final width = padding * 2 + columns * nodeWidth + (columns - 1) * gapX;
    final height = padding * 2 + rows * nodeHeight + (rows - 1) * gapY;
    final positions = <String, Rect>{};
    for (var i = 0; i < functions.length; i++) {
      final function = functions[i];
      final col = i % columns;
      final row = i ~/ columns;
      positions[function.id] = Rect.fromLTWH(
        padding + col * (nodeWidth + gapX),
        padding + row * (nodeHeight + gapY),
        nodeWidth,
        nodeHeight,
      );
    }
    final firstForName = <String, CodeFlowFunction>{};
    for (final function in functions) {
      firstForName.putIfAbsent(function.name, () => function);
      firstForName[function.id] = function;
      if (p.normalize(p.absolute(function.filePath)) == currentFile) {
        firstForName[function.name] = function;
      }
    }
    final knownEdges = <(String, String)>{};
    for (final caller in functions) {
      for (final node in caller.nodes) {
        for (final call in node.calls) {
          final target = firstForName[call.name];
          if (target != null && target.id != caller.id) {
            knownEdges.add((caller.id, target.id));
          }
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: StudioStrings.t('code.flowBackOverview'),
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back, size: 17),
              ),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: true,
                    label: Text(
                      StudioStrings.isRtl
                          ? 'وابستگی اسکریپت'
                          : 'Script dependencies',
                    ),
                  ),
                  ButtonSegment(
                    value: false,
                    label: Text(StudioStrings.isRtl ? 'توابع' : 'Functions'),
                  ),
                ],
                selected: {_scripts},
                onSelectionChanged: (value) =>
                    setState(() => _scripts = value.first),
              ),
              DropdownButton<_FlowScope>(
                value: _scope,
                underline: const SizedBox.shrink(),
                items: [
                  for (final scope in _FlowScope.values)
                    DropdownMenuItem(value: scope, child: Text(scope.label)),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _scope = value);
                },
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: StudioStrings.t('code.flowSearch'),
                    prefixIcon: const Icon(Icons.search, size: 17),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close, size: 15),
                            onPressed: () {
                              _search.clear();
                              setState(() {});
                            },
                          ),
                  ),
                ),
              ),
              Text(
                StudioStrings.t('code.flowGraphStats', {
                  'shown': functions.length,
                  'total': widget.functions.length,
                  'links': knownEdges.length,
                }),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                tooltip: StudioStrings.t('code.flowResetZoom'),
                onPressed: () => _transform.value = Matrix4.identity(),
                icon: const Icon(Icons.center_focus_weak, size: 17),
              ),
            ],
          ),
        ),
        Expanded(
          child: functions.isEmpty
              ? Center(child: Text(StudioStrings.t('code.flowNoFunctions')))
              : ClipRect(
                  child: InteractiveViewer(
                    transformationController: _transform,
                    minScale: 0.18,
                    maxScale: 1.8,
                    constrained: false,
                    boundaryMargin: const EdgeInsets.all(240),
                    child: SizedBox(
                      width: width,
                      height: height,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _CallGraphPainter(
                                edges: knownEdges.toList(),
                                positions: positions,
                                color: theme.colorScheme.primary.withValues(
                                  alpha: .44,
                                ),
                              ),
                            ),
                          ),
                          for (var i = 0; i < functions.length; i++)
                            _functionCard(
                              context,
                              functions[i],
                              positions[functions[i].id]!,
                              currentFile: currentFile,
                              firstForName: firstForName,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _functionCard(
    BuildContext context,
    CodeFlowFunction function,
    Rect rect, {
    required String currentFile,
    required Map<String, CodeFlowFunction> firstForName,
  }) {
    final theme = Theme.of(context);
    final isCurrent = p.normalize(p.absolute(function.filePath)) == currentFile;
    final statusColor = switch (function.status) {
      'error' => theme.colorScheme.error,
      'warning' => theme.colorScheme.tertiary,
      'ok' => theme.colorScheme.primary,
      _ => theme.colorScheme.outline,
    };
    final fileLabel = function.scope == 'Project'
        ? p.relative(function.filePath, from: p.dirname(currentFile))
        : '${function.scope} · ${p.basename(function.filePath)}';
    final branchCount = function.nodes
        .where((node) => node.kind == 'branch')
        .length;
    final loopCount = function.nodes
        .where((node) => node.kind == 'loop')
        .length;
    final exitCount = function.nodes
        .where((node) => node.kind == 'exit')
        .length;
    return Positioned.fromRect(
      rect: rect,
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        elevation: isCurrent ? 3 : 1,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => widget.onOpenLocation(function.filePath, function.line),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: isCurrent
                    ? theme.colorScheme.primary
                    : theme.dividerColor,
                width: isCurrent ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      function.isFile
                          ? Icons.description_outlined
                          : Icons.functions,
                      size: 15,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        function.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFamily: 'JetBrains Mono',
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(Icons.circle, size: 9, color: statusColor),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  function.signature,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'JetBrains Mono',
                  ),
                ),
                Text(
                  '$fileLabel:${function.line + 1}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 7),
                if (function.isFile)
                  Text(
                    '${function.nodes.first.calls.length} dependencies',
                    style: theme.textTheme.labelSmall,
                  )
                else
                  Wrap(
                    spacing: 5,
                    runSpacing: 2,
                    children: [
                      _metric(
                        theme,
                        'if $branchCount',
                        Icons.alt_route,
                        branchCount > 0,
                      ),
                      _metric(
                        theme,
                        'loop $loopCount',
                        Icons.loop,
                        loopCount > 0,
                      ),
                      _metric(
                        theme,
                        'exit $exitCount',
                        Icons.output,
                        exitCount > 0,
                      ),
                      _metric(
                        theme,
                        function.status,
                        Icons.circle,
                        true,
                        color: statusColor,
                      ),
                    ],
                  ),
                const SizedBox(height: 4),
                Text(
                  function.nodes
                      .take(2)
                      .map((node) => '${node.kind}: ${node.label}')
                      .join('  →  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 9,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  children: [
                    for (final call in _uniqueCalls(function).take(2))
                      if (firstForName[call.name] case final target?)
                        ActionChip(
                          avatar: const Icon(Icons.call_made, size: 12),
                          label: Text(
                            function.isFile ? p.basename(call.name) : call.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onPressed: () => widget.onOpenLocation(
                            target.filePath,
                            target.line,
                          ),
                        ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<CodeFlowCall> _uniqueCalls(CodeFlowFunction function) {
    final seen = <String>{};
    return [
      for (final node in function.nodes)
        for (final call in node.calls)
          if (seen.add(call.name)) call,
    ].take(3).toList();
  }

  Widget _metric(
    ThemeData theme,
    String label,
    IconData icon,
    bool active, {
    Color? color,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
    decoration: BoxDecoration(
      color: active
          ? (color ?? theme.colorScheme.primary).withValues(alpha: .12)
          : theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 10,
          color: active
              ? (color ?? theme.colorScheme.primary)
              : theme.colorScheme.outline,
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 9,
            color: active
                ? (color ?? theme.colorScheme.onSurface)
                : theme.colorScheme.outline,
          ),
        ),
      ],
    ),
  );
}

enum _FlowScope {
  all('code.flowScopeAll'),
  current('code.flowScopeCurrent'),
  project('code.flowScopeProject'),
  engine('code.flowScopeEngine');

  const _FlowScope(this.labelKey);
  final String labelKey;
  String get label => StudioStrings.t(labelKey);
}

class _CallGraphPainter extends CustomPainter {
  const _CallGraphPainter({
    required this.edges,
    required this.positions,
    required this.color,
  });
  final List<(String, String)> edges;
  final Map<String, Rect> positions;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final (sourceId, targetId) in edges) {
      final source = positions[sourceId];
      final target = positions[targetId];
      if (source == null || target == null) continue;
      final start = Offset(source.right, source.center.dy);
      final end = Offset(target.left, target.center.dy);
      final reach = math.max(28.0, (end.dx - start.dx).abs() * .42);
      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(
          start.dx + reach,
          start.dy,
          end.dx - reach,
          end.dy,
          end.dx,
          end.dy,
        );
      canvas.drawPath(path, paint);
      final tangent = (end - Offset(end.dx - 8, end.dy)).direction;
      final arrow = Path()
        ..moveTo(end.dx, end.dy)
        ..lineTo(
          end.dx - 8 * math.cos(tangent - .45),
          end.dy - 8 * math.sin(tangent - .45),
        )
        ..lineTo(
          end.dx - 8 * math.cos(tangent + .45),
          end.dy - 8 * math.sin(tangent + .45),
        )
        ..close();
      canvas.drawPath(arrow, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _CallGraphPainter oldDelegate) =>
      edges != oldDelegate.edges ||
      positions != oldDelegate.positions ||
      color != oldDelegate.color;
}

/// A fast package-level map shown before the user drills into function detail.
class CodeFlowOverviewPanel extends StatelessWidget {
  const CodeFlowOverviewPanel({
    super.key,
    required this.groups,
    required this.currentFile,
    required this.onOpenGroup,
  });

  final List<CodeFlowGroup> groups;
  final String currentFile;
  final ValueChanged<CodeFlowGroup> onOpenGroup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final project = groups
        .where((group) => group.scope == 'Project')
        .firstOrNull;
    final engines = groups
        .where((group) => group.scope.startsWith('Engine'))
        .toList();
    const nodeWidth = 250.0;
    const nodeHeight = 126.0;
    const left = 28.0;
    const projectX = 28.0;
    const projectY = 92.0;
    const engineX = 420.0;
    const engineColumns = 3;
    const horizontalGap = 54.0;
    const verticalGap = 56.0;
    final rows = (engines.length / engineColumns).ceil().clamp(1, 1000);
    final width =
        engineX +
        engineColumns * nodeWidth +
        (engineColumns - 1) * horizontalGap +
        left;
    final height = math.max(
      340.0,
      100 + rows * nodeHeight + (rows - 1) * verticalGap + 48,
    );
    final positions = <String, Rect>{};
    if (project != null) {
      positions['project'] = Rect.fromLTWH(
        projectX,
        projectY,
        nodeWidth,
        nodeHeight,
      );
    }
    for (var i = 0; i < engines.length; i++) {
      positions[engines[i].scope] = Rect.fromLTWH(
        engineX + (i % engineColumns) * (nodeWidth + horizontalGap),
        74 + (i ~/ engineColumns) * (nodeHeight + verticalGap),
        nodeWidth,
        nodeHeight,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Row(
            children: [
              Icon(
                Icons.hub_outlined,
                size: 17,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                StudioStrings.t('code.flowOverview'),
                style: theme.textTheme.titleSmall,
              ),
              const Spacer(),
              Text(
                StudioStrings.t('code.flowPackagesCount', {
                  'count': groups.length,
                }),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: InteractiveViewer(
            minScale: .4,
            maxScale: 1.8,
            constrained: false,
            boundaryMargin: const EdgeInsets.all(180),
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _OverviewLinksPainter(
                        project: positions['project'],
                        engines: [
                          for (final group in engines) positions[group.scope]!,
                        ],
                        color: theme.colorScheme.primary.withValues(alpha: .42),
                      ),
                    ),
                  ),
                  if (project != null)
                    _overviewCard(
                      context,
                      project,
                      positions['project']!,
                      title: StudioStrings.t('code.flowProjectCode'),
                      subtitle: p.basename(project.rootPath),
                      detail: p.relative(currentFile, from: project.rootPath),
                    ),
                  for (final group in engines)
                    _overviewCard(
                      context,
                      group,
                      positions[group.scope]!,
                      title: group.name,
                      subtitle: StudioStrings.t('code.flowResolvedEngine'),
                      detail: StudioStrings.t('code.flowClickToExplore'),
                    ),
                  if (engines.isEmpty && project != null)
                    Positioned(
                      left: engineX,
                      top: projectY + 36,
                      width: nodeWidth * 1.5,
                      child: Text(
                        StudioStrings.t('code.flowNoEnginePackages'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _overviewCard(
    BuildContext context,
    CodeFlowGroup group,
    Rect rect, {
    required String title,
    required String subtitle,
    required String detail,
  }) {
    final theme = Theme.of(context);
    final isProject = group.scope == 'Project';
    return Positioned.fromRect(
      rect: rect,
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        elevation: isProject ? 3 : 1,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onOpenGroup(group),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isProject
                    ? theme.colorScheme.primary
                    : theme.dividerColor,
                width: isProject ? 1.5 : 1,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Icon(
                        isProject
                            ? Icons.gamepad_outlined
                            : Icons.extension_outlined,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Icon(Icons.circle, size: 8, color: Colors.green),
                    ],
                  ),
                  if (constraints.maxHeight > 48) ...[
                    const SizedBox(height: 7),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                  if (constraints.maxHeight > 80) ...[
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      StudioStrings.t('code.flowClickToExplore'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OverviewLinksPainter extends CustomPainter {
  const _OverviewLinksPainter({
    required this.project,
    required this.engines,
    required this.color,
  });
  final Rect? project;
  final List<Rect> engines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final source = project;
    if (source == null) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final target in engines) {
      final start = Offset(source.right, source.center.dy);
      final end = Offset(target.left, target.center.dy);
      final mid = (start.dx + end.dx) / 2;
      canvas.drawPath(
        Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(mid, start.dy, mid, end.dy, end.dx, end.dy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OverviewLinksPainter oldDelegate) =>
      project != oldDelegate.project ||
      engines != oldDelegate.engines ||
      color != oldDelegate.color;
}
