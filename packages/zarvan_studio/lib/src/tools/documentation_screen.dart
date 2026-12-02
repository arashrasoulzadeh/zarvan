import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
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
        pages.add(
          _DocumentationPage(
            path: item['path'] as String,
            title: item['title'] as String,
            group: item['group'] as String,
            markdown: await rootBundle.loadString(asset),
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

  Future<void> _followLink(String? href) async {
    if (href == null || href.isEmpty) return;
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    if (uri.hasScheme || uri.host.isNotEmpty) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    if (uri.path.isEmpty) return; // Heading links stay in the current article.
    final currentDirectory = p.posix.dirname(
      _selected?.path ?? 'docs/README.md',
    );
    var target = p.posix.normalize(p.posix.join(currentDirectory, uri.path));
    target = Uri.decodeComponent(target);
    if (!target.endsWith('.md') && !target.contains('.')) target = '$target.md';
    final page = _findPage(target);
    if (page != null) {
      setState(() {
        _selected = page;
        _query = '';
        _search.clear();
      });
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('This page is not bundled: $target')),
      );
    }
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
        leading: IconButton(
          tooltip: 'Back to Studio',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('ZARVAN Documentation'),
        actions: [
          if (_selected != null)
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
          return Row(
            children: [
              SizedBox(width: 330, child: _navigation(context)),
              VerticalDivider(width: 1, color: palette.border),
              Expanded(child: _article(context)),
            ],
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
          child: context.zarvanUi.textField(
            controller: _search,
            hintText: 'Search all documentation',
            prefixIcon: Icons.search,
            onChanged: (value) => setState(() => _query = value.trim()),
          ),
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
          child: Markdown(
            data: page.markdown,
            selectable: true,
            padding: const EdgeInsets.fromLTRB(34, 28, 34, 56),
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
      ],
    );
  }
}

class _DocumentationPage {
  const _DocumentationPage({
    required this.path,
    required this.title,
    required this.group,
    required this.markdown,
  });

  final String path;
  final String title;
  final String group;
  final String markdown;
}
