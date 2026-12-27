import 'dart:io';

/// Stops a Studio-owned process and its descendants.
///
/// Unix process tables are snapshots, so processes that detached beforehand
/// cannot be discovered. The process handle is always used as a fallback.
Future<void> terminateStudioProcess(Process process) async {
  // Never send a system-wide signal to PID 1 or an invalid PID. Injected
  // process handles can also use these values.
  if (process.pid <= 1) {
    process.kill();
    return;
  }
  if (Platform.isWindows) {
    try {
      final result = await Process.run('taskkill', [
        '/PID',
        '${process.pid}',
        '/T',
        '/F',
      ]).timeout(const Duration(seconds: 5));
      if (result.exitCode == 0) return;
    } on Object {
      // Fall back to the owned process handle.
    }
  } else {
    try {
      final table = await Process.run('ps', [
        '-eo',
        'pid=,ppid=',
      ]).timeout(const Duration(seconds: 5));
      if (table.exitCode == 0) {
        final children = <int, List<int>>{};
        for (final line in (table.stdout as String).split('\n')) {
          final fields = line.trim().split(RegExp(r'\s+'));
          if (fields.length != 2) continue;
          final pid = int.tryParse(fields[0]);
          final parent = int.tryParse(fields[1]);
          if (pid != null && parent != null && pid > 1) {
            (children[parent] ??= []).add(pid);
          }
        }
        final visited = <int>{};
        void stop(int pid) {
          if (!visited.add(pid)) return;
          for (final child in children[pid] ?? const <int>[]) {
            stop(child);
          }
          if (pid != process.pid) Process.killPid(pid, ProcessSignal.sigkill);
        }

        stop(process.pid);
      }
    } on Object {
      // Fall back to the owned process handle.
    }
    process.kill(ProcessSignal.sigkill);
    return;
  }
  process.kill();
}
