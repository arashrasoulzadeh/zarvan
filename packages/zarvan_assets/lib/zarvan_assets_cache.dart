/// Persistent cache implementations selected for the target platform.
export 'src/directory_pack_cache_stub.dart'
    if (dart.library.io) 'src/directory_pack_cache_io.dart';
