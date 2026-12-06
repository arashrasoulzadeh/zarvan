/// Platform-neutral APIs used by game runtimes, including Flutter Web.
export 'src/assets/archive.dart';
export 'src/assets/directory_pack_cache_stub.dart'
    if (dart.library.io) 'src/assets/directory_pack_cache_io.dart';
export 'src/assets/remote_manifest.dart';
export 'src/assets/remote_pack_client.dart';
export 'src/assets/worker.dart';
