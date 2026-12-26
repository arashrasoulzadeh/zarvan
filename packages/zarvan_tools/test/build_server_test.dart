import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/cli/build_server.dart';

void main() {
  test(
    'authenticated runs isolate files, stream events and verify artifacts',
    () async {
      final temp = await Directory.systemTemp.createTemp('zarvan-server-test-');
      addTearDown(() => temp.delete(recursive: true));
      final project = Directory('${temp.path}/source')..createSync();
      final state = Directory('${temp.path}/state');
      File('${project.path}/generate.dart').writeAsStringSync(
        "import 'dart:io'; void main() { stdout.writeln('building'); File('out.txt').writeAsStringSync('result'); }",
      );
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'version': 1,
          'pipeline': {
            'steps': {
              'generate': {
                'uses': 'command',
                'outputs': ['out.txt'],
                'with': {
                  'command': Platform.resolvedExecutable,
                  'args': ['generate.dart'],
                },
              },
            },
          },
        }),
      );
      final server = await BuildServer.start(
        project: project.path,
        state: state.path,
        token: 'a' * 32,
        port: 0,
      );
      addTearDown(server.close);
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      Future<(int, List<int>)> request(
        String path, {
        bool post = false,
        bool auth = true,
      }) async {
        final req = await client.openUrl(
          post ? 'POST' : 'GET',
          Uri.parse('http://127.0.0.1:${server.port}$path'),
        );
        if (auth) req.headers.set('Authorization', 'Bearer ${'a' * 32}');
        final response = await req.close();
        final bytes = <int>[];
        await for (final chunk in response) {
          bytes.addAll(chunk);
        }
        return (response.statusCode, bytes);
      }

      expect((await request('/runs', auth: false)).$1, 401);
      expect((await request('/runs/not-a-run/events')).$1, 404);
      final started = await request('/runs', post: true);
      expect(started.$1, 202);
      final id =
          (jsonDecode(utf8.decode(started.$2)) as Map)['runId'] as String;
      Map run = {};
      for (var i = 0; i < 100; i++) {
        final response = await request('/runs');
        final runs =
            (jsonDecode(utf8.decode(response.$2)) as Map)['runs'] as List;
        run = runs.single as Map;
        if (run['status'] != 'running') break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(run['status'], 'succeeded');
      final events = await request('/runs/$id/events');
      expect((jsonDecode(utf8.decode(events.$2)) as Map)['events'], isNotEmpty);
      final stream = await request('/runs/$id/stream');
      final lines = utf8.decode(stream.$2).trim().split('\n');
      expect((jsonDecode(lines.last) as Map)['kind'], 'pipelineSucceeded');
      final artifacts = run['artifacts'] as List;
      expect(artifacts, hasLength(1));
      expect(
        utf8.decode((await request('/runs/$id/artifacts/0')).$2),
        'result',
      );
      expect(File('${project.path}/out.txt').existsSync(), isFalse);
      expect((await request('/runs/$id/artifacts/1')).$1, 404);
    },
  );

  test('cancellation stops an active server run', () async {
    final temp = await Directory.systemTemp.createTemp('zarvan-cancel-test-');
    addTearDown(() => temp.delete(recursive: true));
    final project = Directory('${temp.path}/source')..createSync();
    File('${project.path}/wait.dart').writeAsStringSync(
      "import 'dart:async'; Future<void> main() async { await Future<void>.delayed(const Duration(seconds: 30)); }",
    );
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'steps': {
            'wait': {
              'uses': 'command',
              'with': {
                'command': Platform.resolvedExecutable,
                'args': ['wait.dart'],
              },
            },
          },
        },
      }),
    );
    final server = await BuildServer.start(
      project: project.path,
      state: '${temp.path}/state',
      token: 'b' * 32,
      port: 0,
    );
    addTearDown(server.close);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    Future<(int, Map)> request(String path, {bool post = false}) async {
      final req = await client.openUrl(
        post ? 'POST' : 'GET',
        Uri.parse('http://127.0.0.1:${server.port}$path'),
      );
      req.headers.set('Authorization', 'Bearer ${'b' * 32}');
      final response = await req.close();
      final body = await response.transform(utf8.decoder).join();
      return (response.statusCode, jsonDecode(body) as Map);
    }

    final start = await request('/runs', post: true);
    final id = start.$2['runId'] as String;
    expect((await request('/runs', post: true)).$1, 409);
    final streamRequest = await client.getUrl(
      Uri.parse('http://127.0.0.1:${server.port}/runs/$id/stream'),
    );
    streamRequest.headers.set('Authorization', 'Bearer ${'b' * 32}');
    final streamResponse = await streamRequest.close();
    final streamEvents = streamResponse.transform(utf8.decoder).join();
    expect((await request('/runs/$id/cancel', post: true)).$1, 202);
    expect(await streamEvents, contains('pipelineFailed'));
    String? status;
    for (var i = 0; i < 100; i++) {
      final runs = (await request('/runs')).$2['runs'] as List;
      status = (runs.single as Map)['status'] as String;
      if (status != 'running') break;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(status, 'cancelled');
  });

  test('diagnostics classify failures without exposing log contents', () {
    final error = ProcessException('flutter', [], 'Flutter command failed.', 1);
    final diagnostic = PipelineDiagnostic.fromOutput(error, [
      'Insufficient permissions to the resource at https://pub.dev token=secret',
    ]);
    expect(diagnostic.code, 'PACKAGE_AUTH_FAILED');
    expect(jsonEncode(diagnostic.toJson()), isNot(contains('secret')));
    expect(
      PipelineDiagnostic.fromOutput(error, ['No space left on device']).code,
      'DISK_FULL',
    );
  });
}
