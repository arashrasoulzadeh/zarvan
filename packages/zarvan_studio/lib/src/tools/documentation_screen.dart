import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import 'package:zarvan_studio/studio_ui.dart';

import '../prefs/strings.dart';
import '../prefs/shortcuts.dart';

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
  static const _navigationBreakpoint = 900.0;
  static const _maxNavigationWidth = 330.0;

  final _search = TextEditingController();
  final _searchFocus = FocusNode(debugLabel: 'documentation-search');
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
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() => _searchFocus.requestFocus();

  void _cancelSearch() {
    if (_query.isNotEmpty) {
      _search.clear();
      _searchPages('');
    }
    _searchFocus.unfocus();
  }

  Future<void> _loadPages() async {
    try {
      final entries =
          jsonDecode(await rootBundle.loadString(_documentationIndex))
              as List<dynamic>;
      final pages = await Future.wait(
        entries.map((entry) async {
          final item = Map<String, dynamic>.from(entry as Map);
          final markdown = await rootBundle.loadString(item['asset'] as String);
          return _DocumentationPage(
            path: item['path'] as String,
            title: item['title'] as String,
            group: item['group'] as String,
            markdown: markdown,
          );
        }),
      );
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
    'Core' => 5,
    'Gameplay' => 6,
    'Reference' => 7,
    'Packages' => 8,
    'فارسی' => 9,
    'Project' => 10,
    _ => 11,
  };

  List<_DocumentationPage> get _visiblePages {
    final needle = _query.toLowerCase();
    if (needle.isEmpty) return _pages;
    return _pages.where((page) => page.searchIndex.contains(needle)).toList();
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
          focusNode: _searchFocus,
          hintText: StudioStrings.t('documentation.search'),
          prefixIcon: Icons.search,
          onChanged: _searchPages,
        ),
      ),
      if (_query.isNotEmpty)
        context.zarvanUi.iconButton(
          tooltip: StudioStrings.t('documentation.clear_search'),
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
          _showLinkError(StudioStrings.t('documentation.open_link_failed'));
        }
      } catch (_) {
        if (mounted) {
          _showLinkError(StudioStrings.t('documentation.open_link_failed'));
        }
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
      _showLinkError(StudioStrings.t('documentation.bad_link'));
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
    if (mounted) {
      _showLinkError(
        StudioStrings.t('documentation.missing_page', {'path': target}),
      );
    }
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
      _showLinkError(
        StudioStrings.t('documentation.missing_section', {'id': id}),
      );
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
    return Directionality(
      textDirection: StudioStrings.isRtl
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          leading: context.zarvanUi.iconButton(
            icon: Icons.arrow_back,
            tooltip: StudioStrings.t('documentation.back'),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            StudioStrings.t('documentation.title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (_selected != null &&
                MediaQuery.sizeOf(context).width >= _navigationBreakpoint)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(
                  child: context.zarvanUi.badge(
                    label: StudioStrings.t('documentation.pages_bundled', {
                      'count': _pages.length,
                    }),
                    icon: Icons.menu_book_outlined,
                  ),
                ),
              ),
          ],
        ),
        body: CallbackShortcuts(
          bindings: ShortcutMap.current.bindings({
            StudioAction.find: _focusSearch,
            StudioAction.levelCancel: _cancelSearch,
          }),
          child: Focus(
            autofocus: true,
            child: FutureBuilder<void>(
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
                      title: StudioStrings.t('documentation.load_failed'),
                      description: _loadError!,
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.all(8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < _navigationBreakpoint) {
                        return Column(
                          children: [
                            _workspaceFrame(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _searchField(context),
                                    if (_visiblePages.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      context.zarvanUi.select<String>(
                                        value:
                                            _selected?.path ??
                                            _visiblePages.first.path,
                                        label: StudioStrings.t(
                                          'documentation.page',
                                        ),
                                        options: [
                                          for (final page in _visiblePages)
                                            ZarvanOption(
                                              value: page.path,
                                              label:
                                                  '${_groupLabel(page.group)} · ${page.title}',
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
                                    ] else
                                      SizedBox(
                                        height: 84,
                                        child: context.zarvanUi.emptyState(
                                          icon: Icons.search_off,
                                          title: StudioStrings.t(
                                            'documentation.no_matches',
                                          ),
                                          description: StudioStrings.t(
                                            'documentation.search_help',
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: _workspaceFrame(child: _article(context)),
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          SizedBox(
                            width: (constraints.maxWidth * .36)
                                .clamp(260.0, _maxNavigationWidth)
                                .toDouble(),
                            child: _workspaceFrame(child: _navigation(context)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _workspaceFrame(child: _article(context)),
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _workspaceFrame({required Widget child}) => ClipRRect(
    borderRadius: BorderRadius.circular(7),
    child: context.zarvanUi.surface(padding: EdgeInsets.zero, child: child),
  );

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
                  title: StudioStrings.t('documentation.no_matches'),
                  description: StudioStrings.t('documentation.search_help'),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                  children: [
                    for (final group in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
                        child: Text(
                          _groupLabel(group.key).toUpperCase(),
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
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              StudioStrings.t('documentation.offline'),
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

  String _groupLabel(String group) => StudioStrings.t(switch (group) {
    'Documentation' => 'documentation.group.documentation',
    'Guides' => 'documentation.group.guides',
    'Studio' => 'documentation.group.studio',
    'Tutorials' => 'documentation.group.tutorials',
    'Concepts' => 'documentation.group.concepts',
    'Reference' => 'documentation.group.reference',
    'Packages' => 'documentation.group.packages',
    'Core' => 'documentation.group.core',
    'Gameplay' => 'documentation.group.gameplay',
    'Adr' => 'documentation.group.adr',
    'Examples' => 'documentation.group.examples',
    'Proposals' => 'documentation.group.proposals',
    'Project' => 'documentation.group.project',
    'فارسی' => 'documentation.group.persian',
    _ => group,
  });

  Widget _article(BuildContext context) {
    final page = _selected;
    if (page == null) {
      return context.zarvanUi.emptyState(
        icon: Icons.menu_book_outlined,
        title: StudioStrings.t('documentation.choose_page'),
        description: StudioStrings.t('documentation.choose_page_help'),
      );
    }
    final theme = Theme.of(context);
    final headingBuilder = _HeadingAnchorBuilder(page.headingAnchors);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 620;
        final articleWidth = constraints.maxWidth.clamp(0.0, 1120.0).toDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(
                compact ? 16 : 28,
                18,
                compact ? 12 : 28,
                16,
              ),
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
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          page.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  context.zarvanUi.iconButton(
                    tooltip: StudioStrings.t('documentation.copyPath'),
                    icon: Icons.copy_outlined,
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: page.path)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Directionality(
                textDirection: page.path.startsWith('docs/fa/')
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(
                    width: articleWidth,
                    child: Markdown(
                      data: page.markdown,
                      selectable: true,
                      padding: EdgeInsets.fromLTRB(
                        compact ? 16 : 34,
                        compact ? 20 : 28,
                        compact ? 16 : 34,
                        56,
                      ),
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
                    styleSheet: MarkdownStyleSheet(
                      a: TextStyle(color: theme.colorScheme.primary),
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
                      h4: theme.textTheme.titleMedium,
                      h5: theme.textTheme.titleSmall,
                      h6: theme.textTheme.bodyLarge,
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
                        border: BorderDirectional(
                          start: BorderSide(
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
            ),
          ],
        );
      },
    );
  }
}

class _DocumentationPage {
  _DocumentationPage({
    required this.path,
    required this.title,
    required this.group,
    required this.markdown,
  }) : searchIndex = '$title $path $markdown'.toLowerCase();

  final String path;
  final String title;
  final String group;
  final String markdown;
  final String searchIndex;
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
