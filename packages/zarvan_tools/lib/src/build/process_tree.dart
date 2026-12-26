import 'dart:io';

/// Stops a build subprocess and its descendants before releasing its resources.
/// Unix uses a process-table snapshot. Processes that detach before the snapshot
/// cannot be discovered by this portable implementation.
Future<void> terminateBuildProcess(Process process) async {
  if (Platform.isWindows) {
    try {
      final result = await Process.run('taskkill', [
        '/PID',
        '${process.pid}',
        '/T',
        '/F',
      ]);
      if (result.exitCode == 0) return;
    } on ProcessException {
      // Fall back to the process handle.
    }
  } else {
    try {
      final table = await Process.run('ps', ['-eo', 'pid=,ppid=']);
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
    } on ProcessException {
      // Fall back to the process handle.
    }
  }
  process.kill(ProcessSignal.sigkill);
}
