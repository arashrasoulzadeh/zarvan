import 'package:material_ui/material_ui.dart';
import 'package:zarvan_studio/studio_ui.dart';

import 'asset_index.dart';
import '../prefs/strings.dart';

/// The project's art, sound and data in one list: sprite sheets (with how many sprites
/// each holds), other images, audio, data files and prefabs. Tapping a sprite sheet
/// shows its sprites; tapping any other file opens it.
class AssetBrowserPanel extends StatelessWidget {
  final AssetIndex index;
  final ValueChanged<AtlasInfo> onOpenAtlas;
  final ValueChanged<String> onOpenFile;
  final VoidCallback onClose;

  const AssetBrowserPanel({
    super.key,
    required this.index,
    required this.onOpenAtlas,
    required this.onOpenFile,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final sections = <(String, List<Widget>)>[
      (
        'assets.section.spriteSheets',
        [
          for (final a in index.atlases)
            ListTile(
              key: Key('asset-atlas-${a.id}'),
              dense: true,
              leading: const Icon(Icons.grid_view, size: 18),
              title: Text(a.id),
              subtitle: Text(
                StudioStrings.t(
                  a.declared
                      ? 'assets.atlasSummary'
                      : 'assets.atlasUndeclaredSummary',
                  {'count': a.regions.length},
                ),
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => onOpenAtlas(a),
            ),
        ],
      ),
      ('assets.section.images', _files(index.images, Icons.image_outlined)),
      ('assets.section.audio', _files(index.audio, Icons.audiotrack_outlined)),
      ('assets.section.data', _files(index.data, Icons.data_object)),
      ('assets.section.prefabs', _files(index.prefabs, Icons.widgets_outlined)),
    ];
    final total = sections.fold<int>(0, (n, s) => n + s.$2.length);
    return Column(
      key: const Key('asset-browser'),
      children: [
        ListTile(
          dense: true,
          title: Text(
            total == 0
                ? StudioStrings.t('assets.empty')
                : StudioStrings.t('assets.total', {'count': total}),
            key: const Key('asset-summary'),
          ),
          trailing: KeyedSubtree(
            key: const Key('asset-browser-close'),
            child: context.zarvanUi.iconButton(
              icon: Icons.close,
              tooltip: StudioStrings.t('project.close'),
              onPressed: onClose,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final (title, tiles) in sections)
                if (tiles.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                    child: Text(
                      StudioStrings.t(title),
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  ...tiles,
                ],
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _files(List<String> paths, IconData icon) => [
    for (final path in paths)
      ListTile(
        key: Key('asset-file-$path'),
        dense: true,
        leading: Icon(icon, size: 18),
        title: Text(path, overflow: TextOverflow.ellipsis),
        onTap: () => onOpenFile(path),
      ),
  ];
}
