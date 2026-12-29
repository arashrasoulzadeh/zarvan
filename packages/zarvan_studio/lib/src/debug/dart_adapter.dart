import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dap_session.dart';

/// Owns the Dart SDK debug adapter process and its DAP connection.
class DartDebugAdapter {
  final Process process;
  final DapSession session;
  final StreamSubscription<String> _errors;
  bool _closed = false;

  DartDebugAdapter._(this.process, this.session, this._errors);

  /// Starts the SDK adapter. Call only after the user approves debugging.
  static Future<DartDebugAdapter> start({
    String dartExecutable = 'dart',
    required String workingDirectory,
    void Function(String)? onDiagnostic,
  }) async {
    final process = await Process.start(
      dartExecutable,
      ['debug_adapter'],
      workingDirectory: workingDirectory,
      runInShell: false,
    );
    final session = DapSession(input: process.stdout, send: process.stdin.add);
    final errors = process.stderr
        .transform(utf8.decoder)
        .listen(
          onDiagnostic,
          onError: (Object error) => onDiagnostic?.call('$error'),
        );
    return DartDebugAdapter._(process, session, errors);
  }

  /// Launches a Dart program after the caller has initialized the adapter.
  Future<Map<String, dynamic>> launch(String program, {String? cwd}) => session
      .request('launch', {'program': program, 'cwd': ?cwd});

  /// Attaches to an explicitly selected Dart VM service URI.
  Future<Map<String, dynamic>> attach(Uri vmServiceUri) {
    if (!vmServiceUri.hasScheme) {
      throw ArgumentError.value(vmServiceUri, 'vmServiceUri');
    }
    // An attach may need to start DDS, connect to the VM and enumerate an
    // existing project's isolates. Keep the operation bounded but give it more
    // time than ordinary debugger requests.
    return session.request(
      'attach',
      {'vmServiceUri': vmServiceUri.toString()},
      timeout: const Duration(seconds: 30),
    );
  }

  /// Disconnects the session and terminates the owned adapter process.
  Future<void> close({bool terminateDebuggee = false}) async {
    if (_closed) return;
    _closed = true;
    try {
      await session.request('disconnect', {
        'terminateDebuggee': terminateDebuggee,
      }, timeout: const Duration(seconds: 2));
    } on Object {
      // The adapter may already have exited.
    } finally {
      await session.close();
      process.kill();
      await _errors.cancel();
    }
  }
}
