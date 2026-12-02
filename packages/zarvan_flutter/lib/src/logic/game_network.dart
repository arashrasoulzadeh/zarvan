import 'dart:async';

import 'package:http/http.dart' as http;

import 'loading_controller.dart';

/// A game-scoped HTTP transport shared by every scene and SDK in that game.
///
/// [getClient] returns a normal `package:http` client, so SDKs that accept an
/// `http.Client` can use the same transport. Add [loadingLabel] when requests
/// made through that client should hold the game's delayed loading overlay.
class GameNetwork {
  GameNetwork({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  LoadingController? _loadingController;
  bool _disposed = false;

  /// Runner-managed controller shared by game and scene loading work.
  /// Null until a [GameRunner] attaches this network to a game.
  LoadingController? get loadingController => _loadingController;

  /// Returns a standard HTTP client view over this game's shared transport.
  ///
  /// Requests are background work by default. Pass [loadingLabel] for an
  /// operation whose wait should be visible after the normal loading delay.
  /// Closing the returned view does not close the shared transport.
  http.Client getClient({String? loadingLabel}) {
    if (_disposed) throw StateError('GameNetwork is disposed.');
    return _GameNetworkClient(this, loadingLabel);
  }

  /// Tracks a larger SDK operation, including work beyond its HTTP response.
  Future<T> withLoading<T>(String label, Future<T> Function() work) {
    if (_disposed) throw StateError('GameNetwork is disposed.');
    final controller = _loadingController;
    return controller == null ? work() : controller.track(label, work);
  }

  /// Installed by `GameRunner`; scenes and SDKs share this loading state.
  void bindLoadingController(LoadingController controller) {
    if (_disposed) throw StateError('GameNetwork is disposed.');
    _loadingController = controller;
  }

  /// Releases the shared client only when this service created it.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_ownsClient) _client.close();
  }
}

class _GameNetworkClient extends http.BaseClient {
  _GameNetworkClient(this._network, this._loadingLabel);

  final GameNetwork _network;
  final String? _loadingLabel;
  bool _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (_closed) throw StateError('HTTP client view is closed.');
    if (_network._disposed) throw StateError('GameNetwork is disposed.');

    final label = _loadingLabel;
    final controller = _network._loadingController;
    final task = label == null || controller == null
        ? null
        : controller.begin(label);
    try {
      final response = await _network._client.send(request);
      if (task == null) return response;
      return _trackResponse(response, task);
    } catch (_) {
      task?.finish();
      rethrow;
    }
  }

  http.StreamedResponse _trackResponse(
    http.StreamedResponse response,
    LoadingTask task,
  ) {
    var received = 0;
    StreamSubscription<List<int>>? subscription;
    late final StreamController<List<int>> stream;
    stream = StreamController<List<int>>(
      sync: true,
      onListen: () {
        subscription = response.stream.listen(
          (chunk) {
            received += chunk.length;
            final length = response.contentLength;
            if (length != null && length > 0) {
              task.report(progress: received / length);
            }
            stream.add(chunk);
          },
          onError: (Object error, StackTrace stackTrace) {
            stream.addError(error, stackTrace);
            task.finish();
            unawaited(stream.close());
          },
          onDone: () {
            task.report(progress: 1);
            task.finish();
            unawaited(stream.close());
          },
          cancelOnError: true,
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () async {
        await subscription?.cancel();
        task.finish();
      },
    );
    return http.StreamedResponse(
      stream.stream,
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() => _closed = true;
}
