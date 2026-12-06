/// Persistent cache implementations selected for the target platform.
export 'src/assets/directory_pack_cache_stub.dart'
    if (dart.library.io) 'src/assets/directory_pack_cache_io.dart';
