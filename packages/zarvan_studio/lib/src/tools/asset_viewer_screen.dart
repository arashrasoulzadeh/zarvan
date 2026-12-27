import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zarvan_core/assets.dart';
import 'package:zarvan_studio/studio_ui.dart';

import '../prefs/strings.dart';

/// Visual viewer screen for inspecting `.zarvanasset` archives and bundled assets in Studio.
class AssetViewerScreen extends StatefulWidget {
  const AssetViewerScreen({super.key, this.initialPath, this.embedded = false});
  final String? initialPath;

  /// Hides the standalone app bar when this viewer is embedded in a project tab.
  final bool embedded;

  @override
  State<AssetViewerScreen> createState() => _AssetViewerScreenState();
}

class _AssetViewerScreenState extends State<AssetViewerScreen> {
  final _filter = TextEditingController();
  ZarvanAssetArchive? _archive;
  String? _archivePath;
  String? _selectedName;
  String? _selectedRegionName;
  Uint8List? _selectedBytes;
  String? _readError;
  String? _openError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final path = widget.initialPath;
    if (path != null && path.isNotEmpty) openPath(path);
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> pickArchive() async {
    final selected = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: StudioStrings.t('assetViewer.fileType'),
          extensions: const ['zarvanasset'],
        ),
      ],
    );
    if (selected != null) await openPath(selected.path);
  }

  Future<void> openPath(String path) async {
    setState(() {
      _busy = true;
      _openError = null;
    });
    try {
      final archive = await ZarvanAssetArchiveFile.open(path);
      if (!mounted) return;
      final names = archive.entries.keys.toList()..sort();
      setState(() {
        _archive = archive;
        _archivePath = path;
        _selectedName = null;
        _selectedRegionName = null;
        _selectedBytes = null;
        _readError = null;
        _busy = false;
      });
      final initialEntry = _initialEntryName(names);
      if (initialEntry != null) await selectEntry(initialEntry);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _archive = null;
        _archivePath = path;
        _selectedName = null;
        _selectedRegionName = null;
        _selectedBytes = null;
        _openError = '$error';
        _busy = false;
      });
    }
  }

  Future<void> selectEntry(String name) async {
    final archive = _archive;
    if (archive == null) return;
    setState(() {
      _selectedName = name;
      _selectedRegionName = null;
      _selectedBytes = null;
      _readError = null;
    });
    try {
      final bytes = archive.read(name);
      if (!mounted || _selectedName != name) return;
      setState(() => _selectedBytes = bytes);
    } catch (error) {
      if (!mounted || _selectedName != name) return;
      setState(() => _readError = '$error');
    }
  }

  List<String> get _visibleNames {
    final needle = _filter.text.trim().toLowerCase();
    final names = _archive?.entries.keys.toList() ?? <String>[];
    names.sort();
    return names.where((name) => name.toLowerCase().contains(needle)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final archive = _archive;
    return Directionality(
      textDirection: StudioStrings.isRtl
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Scaffold(
        appBar: widget.embedded
            ? null
            : AppBar(
                title: Text(StudioStrings.t('assetViewer.title')),
                actions: [
                  if (_archivePath != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        _archivePath!.split(Platform.pathSeparator).last,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                  const SizedBox(width: 12),
                  context.zarvanUi.button(
                    onPressed: _busy ? null : pickArchive,
                    icon: Icons.folder_open,
                    variant: ZarvanActionVariant.primary,
                    child: Text(StudioStrings.t('assetViewer.openArchive')),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
        body: _busy
            ? Center(
                child: SizedBox(
                  width: 220,
                  child: context.zarvanUi.progressIndicator(),
                ),
              )
            : archive == null
            ? _welcome()
            : Padding(
                padding: const EdgeInsets.all(8),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 760) {
                      return Column(
                        children: [
                          Expanded(
                            flex: 6,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: (constraints.maxWidth * .36)
                                      .clamp(140.0, 230.0)
                                      .toDouble(),
                                  child: _workspaceFrame(
                                    child: _assetList(_visibleNames),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _workspaceFrame(child: _preview()),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            flex: 4,
                            child: _workspaceFrame(child: _details()),
                          ),
                        ],
                      );
                    }
                    final listWidth = (constraints.maxWidth * .23)
                        .clamp(240.0, 330.0)
                        .toDouble();
                    final detailWidth = (constraints.maxWidth * .22)
                        .clamp(240.0, 310.0)
                        .toDouble();
                    return Row(
                      children: [
                        SizedBox(
                          width: listWidth,
                          child: _workspaceFrame(
                            child: _assetList(_visibleNames),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: _workspaceFrame(child: _preview())),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: detailWidth,
                          child: _workspaceFrame(child: _details()),
                        ),
                      ],
                    );
                  },
                ),
              ),
      ),
    );
  }

  Widget _workspaceFrame({required Widget child}) => ClipRRect(
    borderRadius: BorderRadius.circular(7),
    child: context.zarvanUi.surface(padding: EdgeInsets.zero, child: child),
  );

  Widget _welcome() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      context.zarvanUi.emptyState(
        icon: Icons.inventory_2_outlined,
        title: StudioStrings.t('assetViewer.welcomeTitle'),
        description: StudioStrings.t('assetViewer.welcomeBody'),
        actionLabel: StudioStrings.t('assetViewer.chooseFile'),
        onAction: pickArchive,
      ),
      if (_openError != null) ...[
        const SizedBox(height: 16),
        SelectableText(
          _openError!,
          style: TextStyle(color: ZarvanDesktopPalette.of(context).danger),
        ),
      ],
    ],
  );

  Widget _assetList(List<String> names) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: context.zarvanUi.textField(
          controller: _filter,
          prefixIcon: Icons.search,
          hintText: StudioStrings.t('assetViewer.filterEntries'),
          onChanged: (_) => setState(() {}),
        ),
      ),
      Expanded(
        child: names.isEmpty
            ? context.zarvanUi.emptyState(
                icon: Icons.search_off,
                title: StudioStrings.t('assetViewer.noMatches'),
                description: StudioStrings.t('assetViewer.noMatchesHelp'),
              )
            : ListView.builder(
                itemCount: names.length,
                itemBuilder: (context, index) {
                  final name = names[index];
                  final entry = _archive!.entries[name]!;
                  return context.zarvanUi.listRow(
                    selected: name == _selectedName,
                    leading: Icon(_iconFor(name), size: 19),
                    title: name,
                    subtitle: _formatBytes(entry.uncompressedSize),
                    onPressed: () => selectEntry(name),
                  );
                },
              ),
      ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            StudioStrings.t('assetViewer.entryCount', {
              'count': _archive?.entries.length ?? 0,
            }),
          ),
        ),
      ),
    ],
  );

  Widget _preview() {
    final name = _selectedName;
    final bytes = _selectedBytes;
    if (name == null) {
      return context.zarvanUi.emptyState(
        icon: Icons.inventory_2_outlined,
        title: StudioStrings.t('assetViewer.emptyTitle'),
        description: StudioStrings.t('assetViewer.emptyBody'),
      );
    }
    if (_readError != null) {
      return Center(
        child: SelectableText(
          StudioStrings.t('assetViewer.readEntryFailed', {'error': _readError}),
          style: TextStyle(color: ZarvanDesktopPalette.of(context).danger),
        ),
      );
    }
    if (bytes == null) {
      return Center(
        child: SizedBox(
          width: 220,
          child: context.zarvanUi.progressIndicator(),
        ),
      );
    }
    if (_isImage(name)) {
      final regions = _regionsFor(name, _archive!);
      return Container(
        color: ZarvanDesktopPalette.of(context).canvas,
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                minScale: .1,
                maxScale: 8,
                child: _AtlasPreview(
                  imageBytes: bytes,
                  regions: regions,
                  selectedRegion: _selectedRegionName,
                  onRegionTap: (regionName, rect) {
                    setState(() => _selectedRegionName = regionName);
                    _showCropPreview(regionName, bytes, rect);
                  },
                ),
              ),
            ),
            if (regions.isNotEmpty)
              SizedBox(
                height: 190,
                child: _RegionStrip(
                  imageBytes: bytes,
                  regions: regions,
                  selectedRegion: _selectedRegionName,
                  onSelected: (regionName) =>
                      setState(() => _selectedRegionName = regionName),
                  onOpen: (regionName, rect) =>
                      _showCropPreview(regionName, bytes, rect),
                ),
              ),
          ],
        ),
      );
    }
    final text = _decodeText(bytes);
    if (text != null) {
      final display = name.toLowerCase().endsWith('.json')
          ? _prettyJson(text)
          : text;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SelectableText(
          display,
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      );
    }
    return _hexPreview(bytes);
  }

  Widget _hexPreview(Uint8List bytes) {
    final shown = bytes.take(256).toList();
    final rows = <String>[];
    for (var start = 0; start < shown.length; start += 16) {
      final row = shown.skip(start).take(16).toList();
      final hex = row.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
      final ascii = row
          .map((b) => b >= 32 && b < 127 ? String.fromCharCode(b) : '.')
          .join();
      rows.add(
        '${start.toRadixString(16).padLeft(8, '0')}  ${hex.padRight(47)}  $ascii',
      );
    }
    final remaining = bytes.length - shown.length;
    final omittedBytes = remaining > 0
        ? StudioStrings.t('assetViewer.moreBytes', {'count': remaining})
        : '';
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: SelectableText(
        '${rows.join('\n')}${omittedBytes.isEmpty ? '' : '\n$omittedBytes'}',
        style: const TextStyle(fontFamily: 'monospace'),
      ),
    );
  }

  Widget _details() {
    final archive = _archive;
    final name = _selectedName;
    if (archive == null) return const SizedBox.shrink();
    final entry = name == null ? null : archive.entries[name];
    int? archiveSize;
    try {
      if (_archivePath != null) archiveSize = File(_archivePath!).lengthSync();
    } on FileSystemException {
      archiveSize = null;
    }
    final verified = _readError == null && _selectedBytes != null;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        context.zarvanUi.sectionHeader(
          title: StudioStrings.t('assetViewer.archive'),
        ),
        const SizedBox(height: 12),
        _detail(
          StudioStrings.t('assetViewer.format'),
          'ZARVANAS v${ZarvanAssetArchive.formatVersion}',
        ),
        if (archiveSize != null)
          _detail(
            StudioStrings.t('assetViewer.archiveSize'),
            _formatBytes(archiveSize),
          ),
        _detail(
          StudioStrings.t('assetViewer.entries'),
          '${archive.entries.length}',
        ),
        const SizedBox(height: 10),
        context.zarvanUi.divider(),
        const SizedBox(height: 18),
        context.zarvanUi.sectionHeader(
          title: StudioStrings.t('assetViewer.selectedEntry'),
        ),
        const SizedBox(height: 12),
        if (entry == null)
          Text(StudioStrings.t('assetViewer.selectAssetHelp'))
        else ...[
          SelectableText(
            entry.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          _detail(
            StudioStrings.t('assetViewer.storedSize'),
            _formatBytes(entry.size),
          ),
          _detail(
            StudioStrings.t('assetViewer.originalSize'),
            _formatBytes(entry.uncompressedSize),
          ),
          _detail(
            StudioStrings.t('assetViewer.compression'),
            entry.compression,
          ),
          _detail(
            StudioStrings.t('assetViewer.payloadOffset'),
            entry.offset.toString(),
          ),
          _detail('SHA-256', entry.sha256, selectable: true),
          if (_isImage(entry.name))
            _detail(
              StudioStrings.t('assetViewer.croppedRegions'),
              '${_regionsFor(entry.name, archive).length}',
            ),
          const SizedBox(height: 12),
          context.zarvanUi.badge(
            icon: verified ? Icons.verified : Icons.hourglass_empty,
            tone: verified
                ? ZarvanStatusTone.success
                : ZarvanStatusTone.warning,
            label: StudioStrings.t(
              verified
                  ? 'assetViewer.integrityVerified'
                  : 'assetViewer.verificationPending',
            ),
          ),
          if (_readError != null)
            SelectableText(
              _readError!,
              style: TextStyle(color: ZarvanDesktopPalette.of(context).danger),
            ),
        ],
      ],
    );
  }

  Widget _detail(String label, String value, {bool selectable = false}) =>
      context.zarvanUi.metadataRow(
        ZarvanMetadataItem(label: label, value: value, selectable: selectable),
      );

  Future<void> _showCropPreview(
    String name,
    Uint8List imageBytes,
    Rect region,
  ) => showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: StudioStrings.t('assetViewer.closeCropPreview'),
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (context, animation, secondaryAnimation) =>
        _CropLightbox(name: name, imageBytes: imageBytes, region: region),
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

class _AtlasPreview extends StatefulWidget {
  const _AtlasPreview({
    required this.imageBytes,
    required this.regions,
    required this.selectedRegion,
    required this.onRegionTap,
  });

  final Uint8List imageBytes;
  final Map<String, Rect> regions;
  final String? selectedRegion;
  final void Function(String name, Rect region) onRegionTap;

  @override
  State<_AtlasPreview> createState() => _AtlasPreviewState();
}

class _AtlasPreviewState extends State<_AtlasPreview> {
  ui.Image? _image;
  String? _error;
  var _decodeGeneration = 0;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(_AtlasPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.imageBytes, widget.imageBytes)) {
      _image?.dispose();
      _image = null;
      _decode();
    }
  }

  Future<void> _decode() async {
    final generation = ++_decodeGeneration;
    _error = null;
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted || generation != _decodeGeneration) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } catch (error) {
      if (mounted && generation == _decodeGeneration) {
        setState(() => _error = '$error');
      }
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (_error != null) {
      return Center(
        child: Text(
          StudioStrings.t('assetViewer.imagePreviewFailed', {'error': _error}),
        ),
      );
    }
    if (image == null) {
      return Center(
        child: SizedBox(
          width: 220,
          child: context.zarvanUi.progressIndicator(),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = math
            .min(
              constraints.maxWidth / image.width,
              constraints.maxHeight / image.height,
            )
            .toDouble();
        final width = image.width.toDouble() * scale;
        final height = image.height.toDouble() * scale;
        return Center(
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RawImage(image: image, filterQuality: FilterQuality.none),
                CustomPaint(
                  painter: _AtlasRegionsPainter(
                    imageSize: Size(
                      image.width.toDouble(),
                      image.height.toDouble(),
                    ),
                    regions: widget.regions,
                    selectedRegion: widget.selectedRegion,
                    color: ZarvanDesktopPalette.of(context).success,
                    displayScale: scale,
                  ),
                ),
                for (final region in widget.regions.entries)
                  Positioned.fromRect(
                    rect: Rect.fromLTWH(
                      region.value.left * scale,
                      region.value.top * scale,
                      region.value.width * scale,
                      region.value.height * scale,
                    ),
                    child: Semantics(
                      button: true,
                      label: StudioStrings.t('assetViewer.openCrop', {
                        'name': region.key,
                      }),
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () =>
                            widget.onRegionTap(region.key, region.value),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AtlasRegionsPainter extends CustomPainter {
  const _AtlasRegionsPainter({
    required this.imageSize,
    required this.regions,
    required this.selectedRegion,
    required this.color,
    required this.displayScale,
  });

  final Size imageSize;
  final Map<String, Rect> regions;
  final String? selectedRegion;
  final Color color;
  final double displayScale;

  @override
  void paint(Canvas canvas, Size size) {
    if (imageSize.isEmpty || displayScale <= 0) return;
    for (final region in regions.entries) {
      final rect = Rect.fromLTWH(
        region.value.left * displayScale,
        region.value.top * displayScale,
        region.value.width * displayScale,
        region.value.height * displayScale,
      );
      final selected = region.key == selectedRegion;
      if (selected) {
        canvas.drawRect(rect, Paint()..color = color.withValues(alpha: .18));
      }
      canvas.drawRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 3 : 2,
      );
    }
  }

  @override
  bool shouldRepaint(_AtlasRegionsPainter oldDelegate) =>
      oldDelegate.imageSize != imageSize ||
      oldDelegate.regions != regions ||
      oldDelegate.selectedRegion != selectedRegion ||
      oldDelegate.color != color ||
      oldDelegate.displayScale != displayScale;
}

class _CropLightbox extends StatefulWidget {
  const _CropLightbox({
    required this.name,
    required this.imageBytes,
    required this.region,
  });

  final String name;
  final Uint8List imageBytes;
  final Rect region;

  @override
  State<_CropLightbox> createState() => _CropLightboxState();
}

class _CropLightboxState extends State<_CropLightbox> {
  ui.Image? _image;
  String? _error;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ZarvanDesktopPalette.of(context);
    final screen = MediaQuery.sizeOf(context);
    return Material(
      color: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 11, sigmaY: 11),
                child: ColoredBox(color: Colors.black.withValues(alpha: .55)),
              ),
            ),
          ),
          Center(
            child: Container(
              width: math.min(1000.0, screen.width - 48).toDouble(),
              height: math.min(760.0, screen.height - 48).toDouble(),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: palette.panel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: .4),
                    blurRadius: 32,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      context.zarvanUi.iconButton(
                        icon: Icons.close,
                        tooltip: StudioStrings.t('assetViewer.closePreview'),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette.canvas,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: _error != null
                          ? Center(
                              child: Text(
                                StudioStrings.t(
                                  'assetViewer.imageDecodeFailed',
                                  {'error': _error},
                                ),
                              ),
                            )
                          : _image == null
                          ? Center(
                              child: SizedBox(
                                width: 220,
                                child: context.zarvanUi.progressIndicator(),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) => CustomPaint(
                                size: constraints.biggest,
                                painter: _CropPainter(_image!, widget.region),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegionStrip extends StatefulWidget {
  const _RegionStrip({
    required this.imageBytes,
    required this.regions,
    required this.selectedRegion,
    required this.onSelected,
    required this.onOpen,
  });

  final Uint8List imageBytes;
  final Map<String, Rect> regions;
  final String? selectedRegion;
  final ValueChanged<String> onSelected;
  final void Function(String name, Rect region) onOpen;

  @override
  State<_RegionStrip> createState() => _RegionStripState();
}

class _RegionStripState extends State<_RegionStrip> {
  ui.Image? _image;
  String? _error;
  var _decodeGeneration = 0;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(_RegionStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.imageBytes, widget.imageBytes)) {
      _image?.dispose();
      _image = null;
      _decode();
    }
  }

  Future<void> _decode() async {
    final generation = ++_decodeGeneration;
    _error = null;
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted || generation != _decodeGeneration) {
        frame.image.dispose();
        return;
      }
      final oldImage = _image;
      setState(() => _image = frame.image);
      oldImage?.dispose();
    } catch (error) {
      if (mounted && generation == _decodeGeneration) {
        setState(() => _error = '$error');
      }
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: ZarvanDesktopPalette.of(context).border),
        ),
        color: ZarvanDesktopPalette.of(context).panel,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 4),
            child: context.zarvanUi.sectionHeader(
              title: StudioStrings.t('assetViewer.croppedRegionsCount', {
                'count': widget.regions.length,
              }),
            ),
          ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Text(
                      StudioStrings.t('assetViewer.atlasDecodeFailed', {
                        'error': _error,
                      }),
                      style: TextStyle(
                        color: ZarvanDesktopPalette.of(context).danger,
                      ),
                    ),
                  )
                : image == null
                ? Center(
                    child: SizedBox(
                      width: 180,
                      child: context.zarvanUi.progressIndicator(),
                    ),
                  )
                : ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      for (final region in widget.regions.entries)
                        SizedBox(
                          width: 112,
                          child: context.zarvanUi.previewCard(
                            title: region.key,
                            subtitle:
                                '${region.value.width.toInt()} × ${region.value.height.toInt()}',
                            selected: region.key == widget.selectedRegion,
                            onPressed: () {
                              widget.onSelected(region.key);
                              widget.onOpen(region.key, region.value);
                            },
                            preview: LayoutBuilder(
                              builder: (context, constraints) => ColoredBox(
                                color: ZarvanDesktopPalette.of(
                                  context,
                                ).elevated,
                                child: CustomPaint(
                                  size: Size(
                                    constraints.maxWidth,
                                    constraints.maxHeight,
                                  ),
                                  painter: _CropPainter(image, region.value),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.image, this.region);
  final ui.Image image;
  final Rect region;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || region.width <= 0 || region.height <= 0) return;
    final scale = (size.width / region.width < size.height / region.height)
        ? size.width / region.width
        : size.height / region.height;
    final width = region.width * scale;
    final height = region.height * scale;
    canvas.drawImageRect(
      image,
      region,
      Rect.fromLTWH(
        (size.width - width) / 2,
        (size.height - height) / 2,
        width,
        height,
      ),
      Paint()..filterQuality = FilterQuality.none,
    );
  }

  @override
  bool shouldRepaint(_CropPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.region != region;
}

IconData _iconFor(String name) {
  if (_isImage(name)) return Icons.image_outlined;
  if (name.toLowerCase().endsWith('.json')) return Icons.data_object;
  if (name.toLowerCase().endsWith('.wav') ||
      name.toLowerCase().endsWith('.mp3')) {
    return Icons.audiotrack;
  }
  return Icons.insert_drive_file_outlined;
}

String? _initialEntryName(List<String> names) {
  if (names.isEmpty) return null;
  for (final name in names) {
    if (!name.toLowerCase().endsWith('.json')) return name;
  }
  return names.first;
}

bool _isImage(String name) => const [
  'png',
  'jpg',
  'jpeg',
  'gif',
  'webp',
  'bmp',
].contains(name.split('.').last.toLowerCase());

Map<String, Rect> _regionsFor(String imageName, ZarvanAssetArchive archive) {
  final separator = imageName.lastIndexOf('.');
  if (separator < 0) return const {};
  final manifestName = '${imageName.substring(0, separator)}.json';
  if (!archive.entries.containsKey(manifestName)) return const {};
  try {
    final manifest = jsonDecode(utf8.decode(archive.read(manifestName)));
    if (manifest is! Map || manifest['regions'] is! Map) return const {};
    final regions = <String, Rect>{};
    for (final item in (manifest['regions'] as Map).entries) {
      if (item.key is! String || item.value is! Map) continue;
      final value = item.value as Map;
      final x = value['x'];
      final y = value['y'];
      final width = value['w'];
      final height = value['h'];
      if ([x, y, width, height].every((v) => v is num) &&
          (width as num) > 0 &&
          (height as num) > 0) {
        regions[item.key as String] = Rect.fromLTWH(
          (x as num).toDouble(),
          (y as num).toDouble(),
          width.toDouble(),
          height.toDouble(),
        );
      }
    }
    return regions;
  } on Object {
    return const {};
  }
}

String? _decodeText(Uint8List bytes) {
  if (bytes.length > 2 * 1024 * 1024) return null;
  try {
    final text = utf8.decode(bytes, allowMalformed: false);
    return text.contains('\u0000') ? null : text;
  } on FormatException {
    return null;
  }
}

String _prettyJson(String text) {
  try {
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(text));
  } on FormatException {
    return text;
  }
}

String _formatBytes(int count) {
  if (count < 1024) return '$count B';
  if (count < 1024 * 1024) return '${(count / 1024).toStringAsFixed(1)} KB';
  return '${(count / (1024 * 1024)).toStringAsFixed(2)} MB';
}
