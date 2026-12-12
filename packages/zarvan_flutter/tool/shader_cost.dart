// Static per-shader cost report: `dart run tool/shader_cost.dart`.
//
// A GPU cannot be timed from Dart (and `flutter test` cannot run fragment
// shaders), so this ranks shaders by what dominates their per-pixel cost —
// transcendental calls and texture reads, weighted by the loops around them —
// to say which ones are worth profiling on a device first.
import 'dart:io';

/// What [analyzeShader] found in one fragment shader.
class ShaderCost {
  ShaderCost({
    required this.lines,
    required this.loops,
    required this.maxLoopDepth,
    required this.worstCaseIterations,
    required this.transcendentals,
    required this.weightedTranscendentals,
    required this.textureReads,
    required this.weightedTextureReads,
    required this.hasMediump,
    this.unsupportedLoops = 0,
  });

  final int lines;
  final int loops;
  final int maxLoopDepth;

  /// Largest product of nested loop trip counts.
  final int worstCaseIterations;

  /// Calls to sin/cos/pow/exp/log/atan/sqrt etc. written in the source.
  final int transcendentals;

  /// The same calls, each multiplied by its enclosing loops' trip counts —
  /// the number a pixel actually pays when no branch skips the work.
  final int weightedTranscendentals;
  final int textureReads;
  final int weightedTextureReads;
  final bool hasMediump;
  final int unsupportedLoops;

  /// One sortable number: a texture read costs about four transcendentals.
  int get score => weightedTranscendentals + 4 * weightedTextureReads;
}

final _header = RegExp(
  r'^int\s+(\w+)\s*=\s*(-?\d+)\s*;\s*(\w+)\s*(<=|<)\s*(-?\d+)\s*;\s*(.*)$',
);
final _tokens = RegExp(
  r'\bfor\s*\([^)]*\)|\b(?:while|do)\b|\b(sin|cos|tan|atan|asin|acos|pow|exp|exp2|log|log2|sqrt|inversesqrt|texture|texture2D)\s*\(|[{};]',
);

int? _tripCount(String header) {
  final m = _header.firstMatch(header.trim());
  if (m == null || m.group(1) != m.group(3)) return null;
  final variable = m.group(1)!;
  final increment = m.group(6)!.replaceAll(RegExp(r'\s+'), '');
  int? step;
  if (increment == '$variable++' || increment == '++$variable') {
    step = 1;
  } else if (increment.startsWith('$variable+=')) {
    step = int.tryParse(increment.substring(variable.length + 2));
  }
  if (step == null || step <= 0) return null;
  final span = int.parse(m.group(5)!) - int.parse(m.group(2)!) +
      (m.group(4) == '<=' ? 1 : 0);
  return span <= 0 ? 0 : (span + step - 1) ~/ step;
}

/// Estimates static costs; unsupported loop constructs are explicitly flagged.
ShaderCost analyzeShader(String source) {
  final code = source.replaceAllMapped(
    RegExp(r'/\*[\s\S]*?\*/|//[^\n]*'),
    (m) => m.group(0)!.replaceAll(RegExp(r'[^\n]'), ' '),
  );
  final lines = code.split('\n');
  // Null denotes a plain block. Zero and one are still loop blocks.
  final stack = <int?>[];
  int? pending;
  var loops = 0, maxDepth = 0, worst = 1, unsupported = 0;
  var trans = 0, wTrans = 0, tex = 0, wTex = 0;
  for (final m in _tokens.allMatches(code)) {
    final token = m.group(0)!;
    if (token.startsWith('for')) {
      if (pending != null) unsupported++;
      loops++;
      final count = _tripCount(token.substring(token.indexOf('(') + 1, token.length - 1));
      if (count == null) unsupported++;
      pending = count ?? 1;
    } else if (token == 'while' || token == 'do') {
      unsupported++;
    } else if (token == '{') {
      stack.add(pending);
      pending = null;
      final counts = stack.whereType<int>();
      final depth = counts.length;
      final product = counts.fold<int>(1, (a, b) => a * b);
      if (depth > maxDepth) maxDepth = depth;
      if (product > worst) worst = product;
    } else if (token == '}') {
      if (stack.isNotEmpty) stack.removeLast();
    } else if (token == ';') {
      if (pending != null) {
        unsupported++;
        pending = null;
      }
    } else {
      final mult = stack.whereType<int>().fold<int>(pending ?? 1, (a, b) => a * b);
      if (token.startsWith('texture')) {
        tex++;
        wTex += mult;
      } else {
        trans++;
        wTrans += mult;
      }
    }
  }
  return ShaderCost(
    lines: lines.length,
    loops: loops,
    maxLoopDepth: maxDepth,
    worstCaseIterations: worst,
    transcendentals: trans,
    weightedTranscendentals: wTrans,
    textureReads: tex,
    weightedTextureReads: wTex,
    hasMediump: code.contains('mediump'),
    unsupportedLoops: unsupported,
  );
}

void main(List<String> args) {
  final dir = Directory(args.isEmpty ? 'shaders' : args.first);
  final rows = <(String, ShaderCost)>[
    for (final f in dir.listSync().whereType<File>())
      if (f.path.endsWith('.frag'))
        (f.uri.pathSegments.last, analyzeShader(f.readAsStringSync())),
  ]..sort((a, b) => b.$2.score.compareTo(a.$2.score));
  stdout.writeln(
    'shader                          score  lines loops depth worst  trans(w)  tex(w)',
  );
  for (final (name, c) in rows) {
    if (c.unsupportedLoops > 0) {
      stderr.writeln('$name: unsupported loop constructs; weighted cost is incomplete');
    }
    stdout.writeln(
      '${name.padRight(30)} ${'${c.score}'.padLeft(6)} ${'${c.lines}'.padLeft(6)} '
      '${'${c.loops}'.padLeft(5)} ${'${c.maxLoopDepth}'.padLeft(5)} '
      '${'${c.worstCaseIterations}'.padLeft(5)} '
      '${'${c.transcendentals}/${c.weightedTranscendentals}'.padLeft(9)} '
      '${'${c.textureReads}/${c.weightedTextureReads}'.padLeft(7)}',
    );
  }
}
