// Deterministic balance simulator.
// dart run tool/idle/simulate.dart <game.json> [--days N] [--prestige-at X] [--no-play-challenges]
import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_gameplay/idle_logic.dart';

void main(List<String> args) {
  exitCode = run(args);
}

int run(List<String> args) {
  String? path;
  var days = 3.0;
  double? prestigeAt;
  var playChallenges = true;
  final seen = <String>{};
  int usage(String message) {
    stderr.writeln(message);
    stderr.writeln(
      'usage: dart run tool/idle/simulate.dart <game.json> [--days N] [--prestige-at X] [--no-play-challenges]',
    );
    return 64;
  }

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg.startsWith('-')) {
      if (!seen.add(arg)) return usage('Duplicate option: $arg');
      if (arg == '--no-play-challenges') {
        playChallenges = false;
        continue;
      }
      if (arg != '--days' && arg != '--prestige-at') {
        return usage('Unknown option: $arg');
      }
      if (++i >= args.length) return usage('Missing value for $arg');
      final value = double.tryParse(args[i]);
      if (value == null || !value.isFinite || value < 0) {
        return usage('Invalid value for $arg: use a finite nonnegative number');
      }
      if (arg == '--days') {
        if (value * 24 >= 1000000000) return usage('Days value is too large');
        days = value;
      } else {
        prestigeAt = value;
      }
    } else {
      if (path != null || arg.isEmpty) return usage('Expected one game path');
      path = arg;
    }
  }
  if (path == null) return usage('Missing game path');
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln('No such file: $path');
    return 66;
  }
  try {
    final json = jsonDecode(file.readAsStringSync());
    if (json is! Map<String, dynamic>) {
      stderr.writeln('Expected a JSON object');
      return 65;
    }
    final problems = validateIdleDefinition(json);
    if (problems.isNotEmpty) {
      stderr.writeln('The definition has problems:');
      for (final p in problems) {
        stderr.writeln('  $p');
      }
      return 65;
    }
    final world = World(width: 10, height: 10);
    registerCoreComponents(world);
    final game = loadIdleDefinition(world, json);
    final report = simulateIdle(
      world,
      game.wallet,
      limit: Duration(hours: (days * 24).round()),
      prestigeAt: prestigeAt,
      playChallenges: playChallenges,
    );
    stdout.write(describeSimulation(report));
    return 0;
  } on Exception catch (error) {
    stderr.writeln('Cannot simulate $path: $error');
    return 65;
  }
}
