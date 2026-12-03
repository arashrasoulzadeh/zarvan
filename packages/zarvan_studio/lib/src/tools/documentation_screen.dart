import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'package:zarvan_ui/zarvan_ui.dart';

const _documentationIndex = 'assets/studio_docs/index.json';

/// Browses the Markdown manuals bundled with ZARVAN Studio.
class DocumentationScreen extends StatefulWidget {
  const DocumentationScreen({super.key, this.initialPage});

  /// Optional repository-relative Markdown path to show first.
  final String? initialPage;

  @override
  State<DocumentationScreen> createState() => _DocumentationScreenState();
}

class _DocumentationScreenState extends State<DocumentationScreen> {
  final _search = TextEditingController();
  late final Future<void> _load;
  List<_DocumentationPage> _pages = const [];
  _DocumentationPage? _selected;
  String _query = '';
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load = _loadPages();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadPages() async {
    try {
      final entries =
          jsonDecode(await rootBundle.loadString(_documentationIndex))
              as List<dynamic>;
      final pages = <_DocumentationPage>[];
      for (final entry in entries) {
        final item = Map<String, dynamic>.from(entry as Map);
        final asset = item['asset'] as String;
        final markdown = await rootBundle.loadString(asset);
        pages.add(
          _DocumentationPage(
            path: item['path'] as String,
            title: item['title'] as String,
            group: item['group'] as String,
            markdown: markdown,
          ),
        );
      }
      pages.sort((a, b) {
        final group = _groupOrder(a.group).compareTo(_groupOrder(b.group));
        if (group != 0) return group;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
      if (!mounted) return;
      final preferredPath = widget.initialPage ?? 'docs/README.md';
      final selected = pages.isEmpty
          ? null
          : pages.firstWhere(
              (page) => page.path == preferredPath,
              orElse: () => pages.firstWhere(
                (page) => page.path == 'docs/README.md',
                orElse: () => pages.first,
              ),
            );
      setState(() {
        _pages = pages;
        _selected = selected;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = '$error');
    }
  }

  int _groupOrder(String group) => switch (group) {
    'Documentation' => 0,
    'Guides' => 1,
    'Studio' => 2,
    'Tutorials' => 3,
    'Concepts' => 4,
    'Reference' => 5,
    'Packages' => 6,
    'فارسی' => 7,
    'Project' => 8,
    _ => 9,
  };

  List<_DocumentationPage> get _visiblePages {
    final needle = _query.toLowerCase();
    if (needle.isEmpty) return _pages;
    return _pages
        .where(
          (page) =>
              page.title.toLowerCase().contains(needle) ||
              page.path.toLowerCase().contains(needle) ||
              page.markdown.toLowerCase().contains(needle),
        )
        .toList();
  }

  void _searchPages(String value) {
    setState(() {
      _query = value.trim();
      final visible = _visiblePages;
      if (visible.isNotEmpty &&
          !visible.any((page) => page.path == _selected?.path)) {
        _selected = visible.first;
      }
    });
  }

  Widget _searchField(BuildContext context) => Row(
    children: [
      Expanded(
        child: context.zarvanUi.textField(
          controller: _search,
          hintText: 'Search all documentation',
          prefixIcon: Icons.search,
          onChanged: _searchPages,
        ),
      ),
      if (_query.isNotEmpty)
        context.zarvanUi.iconButton(
          tooltip: 'Clear search',
          icon: Icons.close,
          onPressed: () {
            _search.clear();
            _searchPages('');
          },
        ),
    ],
  );

  Future<void> _followLink(String? href) async {
    if (href == null || href.isEmpty) return;
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    if (uri.hasScheme || uri.host.isNotEmpty) {
      try {
        final launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (!launched && mounted) {
          _showLinkError('Could not open this link.');
        }
      } catch (_) {
        if (mounted) _showLinkError('Could not open this link.');
      }
      return;
    }
    if (uri.path.isEmpty) {
      if (uri.fragment.isNotEmpty && _selected != null) {
        _scrollToHeading(_selected!, uri.fragment);
      }
      return;
    }
    final currentDirectory = p.posix.dirname(
      _selected?.path ?? 'docs/README.md',
    );
    String decodedPath;
    try {
      decodedPath = Uri.decodeComponent(uri.path);
    } on FormatException {
      _showLinkError('This documentation link is malformed.');
      return;
    }
    var target = p.posix.normalize(p.posix.join(currentDirectory, decodedPath));
    if (p.posix.extension(target).isEmpty) target = '$target.md';
    final page = _findPage(target);
    if (page != null) {
      setState(() {
        _selected = page;
        _query = '';
        _search.clear();
      });
      if (uri.fragment.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollToHeading(page, uri.fragment);
        });
      }
      return;
    }
    if (mounted) _showLinkError('This page is not bundled: $target');
  }

  void _showLinkError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _scrollToHeading(_DocumentationPage page, String fragment) {
    String id;
    try {
      id = Uri.decodeComponent(fragment);
    } on FormatException {
      id = fragment;
    }
    final key = page.headingAnchors[id];
    final target = key?.currentContext;
    if (target == null) {
      _showLinkError('Section not found: #$id');
      return;
    }
    Scrollable.ensureVisible(
      target,
      alignment: 0.04,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  _DocumentationPage? _findPage(String path) {
    for (final page in _pages) {
      if (page.path == path) return page;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: context.zarvanUi.iconButton(
          icon: Icons.arrow_back,
          tooltip: 'Back to Studio',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'ZARVAN Documentation',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_selected != null && MediaQuery.sizeOf(context).width >= 760)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                child: context.zarvanUi.badge(
                  label: '${_pages.length} pages bundled',
                  icon: Icons.menu_book_outlined,
                ),
              ),
            ),
        ],
      ),
      body: FutureBuilder<void>(
        future: _load,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: SizedBox(
                width: 240,
                child: context.zarvanUi.progressIndicator(),
              ),
            );
          }
          if (_loadError != null) {
            return Center(
              child: context.zarvanUi.emptyState(
                icon: Icons.menu_book_outlined,
                title: 'Could not load documentation',
                description: _loadError!,
              ),
            );
          }
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 760) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: _searchField(context),
                    ),
                    if (_visiblePages.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                        child: context.zarvanUi.select<String>(
                          value: _selected?.path ?? _visiblePages.first.path,
                          label: 'Documentation page',
                          options: [
                            for (final page in _visiblePages)
                              ZarvanOption(
                                value: page.path,
                                label: '${page.group} · ${page.title}',
                              ),
                          ],
                          onChanged: (path) {
                            if (path == null) return;
                            final page = _findPage(path);
                            if (page != null) {
                              setState(() => _selected = page);
                            }
                          },
                        ),
                      )
                    else
                      SizedBox(
                        height: 84,
                        child: context.zarvanUi.emptyState(
                          icon: Icons.search_off,
                          title: 'No matching pages',
                          description:
                              'Try a different word or a package name.',
                        ),
                      ),
                    Expanded(child: _article(context)),
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(width: 330, child: _navigation(context)),
                  VerticalDivider(width: 1, color: palette.border),
                  Expanded(child: _article(context)),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _navigation(BuildContext context) {
    final pages = _visiblePages;
    final groups = <String, List<_DocumentationPage>>{};
    for (final page in pages) {
      groups.putIfAbsent(page.group, () => []).add(page);
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: _searchField(context),
        ),
        Expanded(
          child: pages.isEmpty
              ? context.zarvanUi.emptyState(
                  icon: Icons.search_off,
                  title: 'No matching pages',
                  description: 'Try a different word or a package name.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                  children: [
                    for (final group in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
                        child: Text(
                          group.key.toUpperCase(),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                letterSpacing: 1.1,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      for (final page in group.value)
                        context.zarvanUi.navigationItem(
                          ZarvanNavigationItem(
                            label: page.title,
                            icon: _iconForGroup(group.key),
                            selected: page.path == _selected?.path,
                            onPressed: () => setState(() => _selected = page),
                          ),
                        ),
                    ],
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Offline documentation · Markdown',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ],
    );
  }

  IconData _iconForGroup(String group) => switch (group) {
    'Guides' => Icons.explore_outlined,
    'Studio' => Icons.dashboard_customize_outlined,
    'Tutorials' => Icons.school_outlined,
    'Concepts' => Icons.lightbulb_outline,
    'Reference' => Icons.list_alt_outlined,
    'Packages' => Icons.widgets_outlined,
    'فارسی' => Icons.translate,
    'Project' => Icons.article_outlined,
    _ => Icons.description_outlined,
  };

  Widget _article(BuildContext context) {
    final page = _selected;
    if (page == null) {
      return context.zarvanUi.emptyState(
        icon: Icons.menu_book_outlined,
        title: 'Choose a page',
        description: 'Select a document from the navigation list.',
      );
    }
    final theme = Theme.of(context);
    final headingBuilder = _HeadingAnchorBuilder(page.headingAnchors);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(28, 18, 28, 16),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      page.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      page.path,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              context.zarvanUi.iconButton(
                tooltip: 'Copy page path',
                icon: Icons.copy_outlined,
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: page.path)),
              ),
            ],
          ),
        ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Markdown(
                data: page.markdown,
                selectable: true,
                padding: const EdgeInsets.fromLTRB(34, 28, 34, 56),
                builders: {
                  for (var level = 1; level <= 6; level++)
                    'h$level': headingBuilder,
                },
                onTapLink: (text, href, title) => _followLink(href),
                imageBuilder: (uri, title, alt) {
                  if (uri.scheme == 'http' || uri.scheme == 'https') {
                    return Image.network(
                      uri.toString(),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    );
                  }
                  final imagePath = uri.scheme == 'resource'
                      ? uri.path
                      : p.posix.join(p.posix.dirname(page.path), uri.path);
                  final asset = p.posix.normalize(
                    'assets/studio_docs/${Uri.decodeComponent(imagePath)}',
                  );
                  return ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 900,
                      maxHeight: 620,
                    ),
                    child: Image.asset(
                      asset,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
                  );
                },
                styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                  p: theme.textTheme.bodyLarge?.copyWith(height: 1.65),
                  h1: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  h2: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  h3: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  code: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: 'monospace',
                  ),
                  tableColumnWidth: const IntrinsicColumnWidth(),
                  tableScrollbarThumbVisibility: true,
                  codeblockDecoration: BoxDecoration(
                    color: ZarvanDesktopPalette.of(context).canvas,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: ZarvanDesktopPalette.of(context).border,
                    ),
                  ),
                  blockquoteDecoration: BoxDecoration(
                    color: ZarvanDesktopPalette.of(
                      context,
                    ).elevated.withValues(alpha: .55),
                    border: Border(
                      left: BorderSide(
                        color: ZarvanDesktopPalette.of(context).accent,
                        width: 3,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DocumentationPage {
  _DocumentationPage({
    required this.path,
    required this.title,
    required this.group,
    required this.markdown,
  });

  final String path;
  final String title;
  final String group;
  final String markdown;
  Map<String, GlobalKey>? _headingAnchorCache;

  Map<String, GlobalKey> get headingAnchors =>
      _headingAnchorCache ??= _headingAnchors(markdown);
}

Map<String, GlobalKey> _headingAnchors(String source) {
  final document = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored);
  final nodes = document.parseLines(source.split('\n'));
  final anchors = <String, GlobalKey>{};
  final occurrences = <String, int>{};

  void visit(md.Node node) {
    if (node is! md.Element) return;
    if (RegExp(r'^h[1-6]$').hasMatch(node.tag)) {
      final base = _slugHeading(node.textContent);
      if (base.isNotEmpty) {
        final occurrence = occurrences.update(
          base,
          (count) => count + 1,
          ifAbsent: () => 0,
        );
        final id = occurrence == 0 ? base : '$base-$occurrence';
        anchors[id] = GlobalKey(debugLabel: 'markdown-heading-$id');
      }
    }
    for (final child in node.children ?? const <md.Node>[]) {
      visit(child);
    }
  }

  for (final node in nodes) {
    visit(node);
  }
  return anchors;
}

String _slugHeading(String title) => title
    .toLowerCase()
    .replaceAll('+', '-')
    .replaceAll(RegExp(r"[^a-z0-9_\- \u0080-\uFFFF]"), '')
    .replaceAll(RegExp(r'\s+'), '-')
    .replaceAll(RegExp(r'-{2,}'), '-');

class _HeadingAnchorBuilder extends MarkdownElementBuilder {
  _HeadingAnchorBuilder(this.anchors);

  final Map<String, GlobalKey> anchors;
  final Map<String, int> _occurrences = {};

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final base = _slugHeading(element.textContent);
    if (base.isEmpty) return null;
    final occurrence = _occurrences.update(
      base,
      (count) => count + 1,
      ifAbsent: () => 0,
    );
    final id = occurrence == 0 ? base : '$base-$occurrence';
    return Semantics(
      header: true,
      child: Text.rich(
        _headingSpan(element, Theme.of(context)),
        key: anchors[id],
        style: preferredStyle,
      ),
    );
  }
}

TextSpan _headingSpan(md.Node node, ThemeData theme) {
  if (node is md.Text) return TextSpan(text: node.text);
  if (node is! md.Element) return TextSpan(text: node.textContent);
  final style = switch (node.tag) {
    'strong' || 'b' => const TextStyle(fontWeight: FontWeight.bold),
    'em' || 'i' => const TextStyle(fontStyle: FontStyle.italic),
    'del' => const TextStyle(decoration: TextDecoration.lineThrough),
    'code' => TextStyle(
      fontFamily: 'monospace',
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
    ),
    'a' => TextStyle(
      color: theme.colorScheme.primary,
      decoration: TextDecoration.underline,
    ),
    _ => null,
  };
  return TextSpan(
    style: style,
    children: [
      for (final child in node.children ?? const <md.Node>[])
        _headingSpan(child, theme),
    ],
  );
}
