/// Extension points for applications that embed or assemble ZARVAN Studio.
///
/// Register plugins before the first editor screen is built. Component schemas,
/// graph node kinds and inspector controls then become available to the editors;
/// [PreviewSetup] can register runtime components, ordered systems, and
/// [PreviewRuntimeSettings] for game-specific camera, viewport and tick behavior.
library;

export 'src/plugins/studio_plugins.dart';
