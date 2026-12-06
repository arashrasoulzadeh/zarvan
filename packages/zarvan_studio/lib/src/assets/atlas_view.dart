import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:zarvan_flutter/zarvan_flutter.dart' show SpriteAtlas;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/studio_ui.dart';

import 'asset_index.dart';
import '../prefs/strings.dart';

/// A sprite sheet's contents: one tile per packed sprite, drawn from the sheet and
/// labelled with the name a level refers to it by. Tapping a tile reports it, which is
/// what turns this into a picker.
class AtlasView extends StatefulWidget {
  final String projectRoot;
  final AtlasInfo atlas;

  /// Called with the sprite name when a tile is tapped. Null makes the view read-only.
  final ValueChanged<String>? onSelect;

  /// The sprite to highlight.
  final String? selected;

  const AtlasView({
    super.key,
    required this.projectRoot,
    required this.atlas,
    this.onSelect,
    this.selected,
  });

  @override
  State<AtlasView> createState() => _AtlasViewState();
}

class _AtlasViewState extends State<AtlasView> {
  SpriteAtlas? _sheet;
  String? _error;
  int _loadRequest = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AtlasView old) {
    super.didUpdateWidget(old);
    if (old.projectRoot != widget.projectRoot ||
        old.atlas.image != widget.atlas.image ||
        old.atlas.manifest != widget.atlas.manifest) {
      _loadRequest++;
      _sheet?.image.dispose();
      _sheet = null;
      _error = null;
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_loadRequest;
    ui.Image? decodedImage;
    try {
      final imagePath = p.join(widget.projectRoot, widget.atlas.image);
      final manifestPath = p.join(widget.projectRoot, widget.atlas.manifest);
      final bytes = await File(imagePath).readAsBytes();
      final manifest =
          jsonDecode(await File(manifestPath).readAsString())
              as Map<String, dynamic>;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await (() async {
        try {
          return await codec.getNextFrame();
        } finally {
          codec.dispose();
        }
      })();
      final image = frame.image;
      decodedImage = image;
      final sheet = SpriteAtlas.fromManifest(image, manifest);
      if (!mounted || request != _loadRequest) {
        sheet.image.dispose();
        return;
      }
      setState(() => _sheet = sheet);
      decodedImage = null;
    } on Object catch (e) {
      decodedImage?.dispose();
      if (mounted && request == _loadRequest) {
        setState(
          () => _error = StudioStrings.t('atlas_view.readFailed', {
            'path': widget.atlas.image,
            'error': e,
          }),
        );
      }
    }
  }

  @override
  void dispose() {
    _loadRequest++;
    _sheet?.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheet;
    if (_error != null) {
      return Center(
        key: const Key('atlas-error'),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    if (sheet == null) return const Center(child: CircularProgressIndicator());
    final theme = Theme.of(context);
    final names = widget.atlas.regions
        .where(sheet.regions.containsKey)
        .toList();
    if (names.isEmpty) {
      return Center(
        key: const Key('atlas-empty'),
        child: Text(
          StudioStrings.t('atlas_view.noSprites'),
          textAlign: TextAlign.center,
        ),
      );
    }
    return SingleChildScrollView(
      key: const Key('atlas-grid'),
      padding: const EdgeInsets.all(8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final name in names)
            InkWell(
              key: Key('sprite-$name'),
              onTap: widget.onSelect == null
                  ? null
                  : () => widget.onSelect!(name),
              child: Container(
                width: 88,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: widget.selected == name
                        ? theme.colorScheme.primary
                        : theme.dividerColor,
                    width: widget.selected == name ? 2 : 1,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 80,
                      height: 64,
                      child: CustomPaint(
                        painter: _SpritePainter(
                          sheet.image,
                          sheet.regions[name]!,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      style: theme.textTheme.labelSmall,
                      overflow: TextOverflow.ellipsis,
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

/// A compact crop of one declared atlas region for asset-aware inspector rows.
class AtlasRegionThumbnail extends StatefulWidget {
  const AtlasRegionThumbnail({
    super.key,
    required this.projectRoot,
    required this.atlas,
    required this.region,
    this.size = 56,
  });

  final String projectRoot;
  final AtlasInfo atlas;
  final String region;
  final double size;

  @override
  State<AtlasRegionThumbnail> createState() => _AtlasRegionThumbnailState();
}

class _AtlasRegionThumbnailState extends State<AtlasRegionThumbnail> {
  SpriteAtlas? _sheet;
  Rect? _region;
  int _loadRequest = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AtlasRegionThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final atlasChanged =
        oldWidget.projectRoot != widget.projectRoot ||
        oldWidget.atlas.image != widget.atlas.image ||
        oldWidget.atlas.manifest != widget.atlas.manifest;
    if (atlasChanged) {
      _sheet?.image.dispose();
      _sheet = null;
      _region = null;
      _load();
    } else if (oldWidget.region != widget.region) {
      setState(() => _region = _sheet?.regions[widget.region]);
    }
  }

  Future<void> _load() async {
    final request = ++_loadRequest;
    try {
      final imagePath = p.join(widget.projectRoot, widget.atlas.image);
      final manifestPath = p.join(widget.projectRoot, widget.atlas.manifest);
      final bytes = await File(imagePath).readAsBytes();
      final manifest =
          jsonDecode(await File(manifestPath).readAsString())
              as Map<String, dynamic>;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await (() async {
        try {
          return await codec.getNextFrame();
        } finally {
          codec.dispose();
        }
      })();
      final image = frame.image;
      late final SpriteAtlas sheet;
      try {
        sheet = SpriteAtlas.fromManifest(image, manifest);
      } on Object {
        image.dispose();
        rethrow;
      }
      if (!mounted || request != _loadRequest) {
        sheet.image.dispose();
        return;
      }
      setState(() {
        _sheet = sheet;
        _region = sheet.regions[widget.region];
      });
    } on Object {
      if (mounted && request == _loadRequest) {
        setState(() {
          _sheet = null;
          _region = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _loadRequest++;
    _sheet?.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = _sheet;
    final region = _region;
    final size = widget.size;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: sheet == null || region == null
              ? const Center(child: Icon(Icons.image_outlined, size: 22))
              : CustomPaint(
                  painter: _SpritePainter(sheet.image, region),
                  child: const SizedBox.expand(),
                ),
        ),
      ),
    );
  }
}

/// Draws one region of the sheet, scaled to fit and centered, with pixels left crisp -
/// pixel art blurred by smoothing is not what the game will show.
class _SpritePainter extends CustomPainter {
  _SpritePainter(this.image, this.region);

  final ui.Image image;
  final Rect region;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / region.width < size.height / region.height)
        ? size.width / region.width
        : size.height / region.height;
    final w = region.width * scale, h = region.height * scale;
    canvas.drawImageRect(
      image,
      region,
      Rect.fromLTWH((size.width - w) / 2, (size.height - h) / 2, w, h),
      Paint()..filterQuality = FilterQuality.none,
    );
  }

  @override
  bool shouldRepaint(_SpritePainter old) =>
      old.image != image || old.region != region;
}

/// Opens a dialog to choose a sprite from the project's declared atlases and returns
/// `(atlasId, spriteName)`, or null if cancelled. Undeclared atlases are not offered:
/// a level can only refer to an atlas the project declares.
Future<(String, String)?> showSpritePicker(
  BuildContext context, {
  required String projectRoot,
  required AssetIndex index,
  String? currentAtlas,
  String? currentRegion,
}) {
  final declared = index.atlases.where((a) => a.declared).toList();
  return showDialog<(String, String)>(
    context: context,
    builder: (context) => _SpritePickerDialog(
      projectRoot: projectRoot,
      atlases: declared,
      initialAtlas: currentAtlas,
      currentRegion: currentRegion,
    ),
  );
}

class _SpritePickerDialog extends StatefulWidget {
  final String projectRoot;
  final List<AtlasInfo> atlases;
  final String? initialAtlas;
  final String? currentRegion;

  const _SpritePickerDialog({
    required this.projectRoot,
    required this.atlases,
    required this.initialAtlas,
    required this.currentRegion,
  });

  @override
  State<_SpritePickerDialog> createState() => _SpritePickerDialogState();
}

class _SpritePickerDialogState extends State<_SpritePickerDialog> {
  AtlasInfo? _atlas;

  @override
  void initState() {
    super.initState();
    for (final a in widget.atlases) {
      if (a.id == widget.initialAtlas) _atlas = a;
    }
    _atlas ??= widget.atlases.isEmpty ? null : widget.atlases.first;
  }

  @override
  Widget build(BuildContext context) {
    final atlas = _atlas;
    return AlertDialog(
      title: Text(StudioStrings.t('atlas_view.pick_a_sprite')),
      content: SizedBox(
        width: 520,
        height: 420,
        child: atlas == null
            ? Center(
                key: Key('picker-empty'),
                child: Text(
                  StudioStrings.t('atlas_view.noAtlases'),
                  textAlign: TextAlign.center,
                ),
              )
            : Column(
                children: [
                  context.zarvanUi.select<AtlasInfo>(
                    key: const Key('picker-atlas'),
                    value: atlas,
                    options: [
                      for (final a in widget.atlases)
                        ZarvanOption(
                          value: a,
                          label: StudioStrings.t('atlas_view.sprites', {
                            'id': a.id,
                            'count': a.regions.length,
                          }),
                        ),
                    ],
                    onChanged: (a) {
                      if (a != null) setState(() => _atlas = a);
                    },
                  ),
                  Expanded(
                    child: AtlasView(
                      projectRoot: widget.projectRoot,
                      atlas: atlas,
                      selected: atlas.id == widget.initialAtlas
                          ? widget.currentRegion
                          : null,
                      onSelect: (name) =>
                          Navigator.pop(context, (atlas.id, name)),
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        context.zarvanUi.button(
          variant: ZarvanActionVariant.quiet,
          onPressed: () => Navigator.pop(context),
          child: KeyedSubtree(
            key: const Key('picker-cancel'),
            child: Text(StudioStrings.t('common.cancel')),
          ),
        ),
      ],
    );
  }
}
