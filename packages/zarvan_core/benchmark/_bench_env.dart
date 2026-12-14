import 'dart:io';

import 'package:zarvan_core/benchmark.dart';

/// Parses standard CLI options shared by ZARVAN benchmark runners.
class BenchCliArgs {
  final String mode;
  final String? jsonOut;
  final String? csvOut;
  final String? mdOut;
  final String? baselinePath;
  final double regressionThresholdPct;
  final int seed;

  const BenchCliArgs({
    required this.mode,
    this.jsonOut,
    this.csvOut,
    this.mdOut,
    this.baselinePath,
    this.regressionThresholdPct = 15.0,
    this.seed = 42,
  });

  bool get isSmoke => mode == 'smoke';

  factory BenchCliArgs.parse(List<String> args) {
    var mode = 'full';
    String? jsonOut;
    String? csvOut;
    String? mdOut;
    String? baselinePath;
    var threshold = 15.0;
    var seed = 42;

    for (final arg in args) {
      if (arg == '--smoke') {
        mode = 'smoke';
      } else if (arg == '--full') {
        mode = 'full';
      } else if (arg.startsWith('--mode=')) {
        mode = arg.substring('--mode='.length);
      } else if (arg.startsWith('--json=')) {
        jsonOut = arg.substring('--json='.length);
      } else if (arg.startsWith('--csv=')) {
        csvOut = arg.substring('--csv='.length);
      } else if (arg.startsWith('--md=')) {
        mdOut = arg.substring('--md='.length);
      } else if (arg.startsWith('--baseline=')) {
        baselinePath = arg.substring('--baseline='.length);
      } else if (arg.startsWith('--threshold=')) {
        threshold = double.parse(arg.substring('--threshold='.length));
      } else if (arg.startsWith('--seed=')) {
        seed = int.parse(arg.substring('--seed='.length));
      }
    }

    return BenchCliArgs(
      mode: mode,
      jsonOut: jsonOut,
      csvOut: csvOut,
      mdOut: mdOut,
      baselinePath: baselinePath,
      regressionThresholdPct: threshold,
      seed: seed,
    );
  }
}

/// Captures host hardware, OS, SDK, git commit, and compilation mode.
BenchmarkEnvironment captureDartEnvironment({
  String? compilationMode,
  String rendererBackend = 'headless',
}) {
  final isProduct = const bool.fromEnvironment('dart.vm.product');
  final inferredMode =
      compilationMode ??
      (isProduct || !Platform.resolvedExecutable.endsWith('dart')
          ? 'aot'
          : 'jit');

  String cpuModel = 'unknown';
  int memBytes = 0;
  String? gitCommit;

  if (Platform.isMacOS) {
    cpuModel = _runTrim('sysctl', ['-n', 'machdep.cpu.brand_string']) ?? cpuModel;
    memBytes =
        int.tryParse(_runTrim('sysctl', ['-n', 'hw.memsize']) ?? '') ?? 0;
  } else if (Platform.isLinux) {
    final cpuinfo = File('/proc/cpuinfo');
    if (cpuinfo.existsSync()) {
      for (final line in cpuinfo.readAsLinesSync()) {
        if (line.startsWith('model name')) {
          cpuModel = line.split(':').last.trim();
          break;
        }
      }
    }
    final meminfo = File('/proc/meminfo');
    if (meminfo.existsSync()) {
      for (final line in meminfo.readAsLinesSync()) {
        if (line.startsWith('MemTotal:')) {
          final kib = int.tryParse(line.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
          memBytes = kib * 1024;
          break;
        }
      }
    }
  }
  gitCommit = _runTrim('git', ['rev-parse', '--short', 'HEAD']);

  return BenchmarkEnvironment(
    platform: Platform.operatingSystem,
    osVersion: Platform.operatingSystemVersion,
    cpuModel: cpuModel,
    cpuCores: Platform.numberOfProcessors,
    memoryBytes: memBytes,
    dartVersion: Platform.version.split(' ').first,
    compilationMode: inferredMode,
    rendererBackend: rendererBackend,
    gitCommit: gitCommit,
    timestampUtc: DateTime.now().toUtc().toIso8601String(),
  );
}

int currentRssBytes() => ProcessInfo.currentRss;

/// Writes JSON, CSV, and/or Markdown files when requested, and prints a concise
/// Markdown summary to stdout.
void emitReport(BenchmarkReport report, BenchCliArgs cli) {
  if (cli.jsonOut != null) {
    final file = File(cli.jsonOut!);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('${report.toPrettyJson()}\n');
  }
  if (cli.csvOut != null) {
    final file = File(cli.csvOut!);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(report.toCsv());
  }
  if (cli.mdOut != null) {
    final file = File(cli.mdOut!);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(report.toMarkdown());
  }
  stdout.writeln(report.toMarkdown());
}

String? _runTrim(String exe, List<String> args) {
  try {
    final res = Process.runSync(exe, args);
    if (res.exitCode == 0) {
      final s = (res.stdout as String).trim();
      if (s.isNotEmpty) return s;
    }
  } catch (_) {}
  return null;
}
