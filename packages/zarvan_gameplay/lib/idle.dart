/// Idle / incremental-game layer on top of `zarvan_core` and `zarvan_flutter`.
///
/// The genre-general pieces (big numbers, offline progress, cost curves, the modifier stack) live in
/// `zarvan_core` because they are not specific to idle games; this package holds the genre's components,
/// systems and widgets. Create-path status and polish backlog: Idle polish in `TODO.md`.
library;

export 'idle_logic.dart';
export 'src/idle/ui/idle_controller.dart';
export 'src/idle/ui/idle_screens.dart';
export 'src/idle/ui/idle_sfx.dart';
export 'src/idle/ui/idle_widgets.dart';
export 'src/idle/browser_save_store.dart';
export 'src/idle/http_cloud_save_store.dart';
export 'src/idle/session.dart';
export 'src/idle/ui/idle_lifecycle.dart';
export 'src/idle/platformer/platformer.dart';
export 'src/idle/menu/glossary_scene.dart';
export 'src/idle/menu/home_scene.dart';
export 'src/idle/menu/home_showcase.dart';
export 'src/idle/menu/level_select_scene.dart';
export 'src/idle/menu/menu_button.dart';
export 'src/idle/menu/menu_music.dart';
