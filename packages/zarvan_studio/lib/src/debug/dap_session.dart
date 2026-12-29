import 'dart:async';

import 'dap_codec.dart';

/// Manages a DAP connection over an adapter's input and output streams.
class DapSession {
  final void Function(List<int>) send;
  final DapDecoder _decoder;
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  late final StreamSubscription<List<int>> _subscription;
  Future<void>? _inputCancellation;
  int _sequence = 0;
  bool _closed = false;

  DapSession({
    required Stream<List<int>> input,
    required this.send,
    DapDecoder? decoder,
  }) : _decoder = decoder ?? DapDecoder() {
    _subscription = input.listen(
      _receive,
      onError: (Object error) => _fail(error),
      cancelOnError: true,
      onDone: () => _fail(StateError('Debug adapter disconnected')),
    );
  }

  /// Unsolicited adapter events.
  Stream<Map<String, dynamic>> get events => _events.stream;

  /// Sends a request and waits for its matching response.
  Future<Map<String, dynamic>> request(
    String command,
    Map<String, dynamic> arguments, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (_closed) throw StateError('Debug session is closed');
    final seq = ++_sequence;
    final result = Completer<Map<String, dynamic>>();
    _pending[seq] = result;
    try {
      try {
        send(
          encodeDapMessage({
            'seq': seq,
            'type': 'request',
            'command': command,
            'arguments': arguments,
          }),
        );
      } on Object catch (error) {
        _fail(error);
      }
      return await result.future.timeout(
        timeout,
        onTimeout: () => throw TimeoutException(
          'Debug adapter request "$command" timed out',
          timeout,
        ),
      );
    } finally {
      _pending.remove(seq);
    }
  }

  void _receive(List<int> bytes) {
    if (_closed) return;
    try {
      for (final message in _decoder.add(bytes)) {
        if (message['type'] == 'response') {
          final seq = message['request_seq'];
          final result = _pending.remove(seq);
          if (result == null) continue;
          if (message['success'] == true) {
            result.complete(message);
          } else {
            result.completeError(
              StateError('${message['message'] ?? 'Debug request failed'}'),
            );
          }
        } else if (message['type'] == 'event') {
          _events.add(message);
        }
      }
    } on Object catch (error) {
      _fail(error);
    }
  }

  void _fail(Object error) {
    if (_closed) return;
    _closed = true;
    for (final result in _pending.values) {
      result.completeError(error);
    }
    _pending.clear();
    unawaited(_cancelInput());
    unawaited(_events.close());
  }

  Future<void> _cancelInput() =>
      _inputCancellation ??= _subscription.cancel();

  /// Closes the connection and rejects outstanding requests.
  Future<void> close() async {
    _fail(StateError('Debug session closed'));
    await _cancelInput();
  }
}
