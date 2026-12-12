import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:zarvan_analytics/zarvan_analytics.dart';

class _Queue implements EyeQueueStore {
  bool fail = false;
  List<Map<String, Object?>> events = [];

  @override
  Future<List<Map<String, Object?>>> readEvents() async => events;

  @override
  Future<void> writeEvents(List<Map<String, Object?>> value) async {
    if (fail) throw StateError('disk unavailable');
    events = List.of(value);
  }
}

EyeOptions _options(
  http.Client transport, {
  int batch = 0,
  Duration interval = Duration.zero,
  EyeQueueStore? queue,
}) => EyeOptions(
  endpoint: 'https://eye.test',
  apiKey: 'fixture-key',
  tenantId: 'fixture',
  httpClient: transport,
  batchSize: batch,
  flushInterval: interval,
  queueStore: queue,
);

void main() {
  test('automatic batch failures stay observable and retryable', () async {
    var fail = true;
    final batches = <List<dynamic>>[];
    final transport = MockClient((request) async {
      if (request.url.path == '/sessions') {
        return http.Response('{"id":"session"}', 200);
      }
      batches.add(jsonDecode(request.body)['events'] as List);
      return http.Response('{}', fail ? 503 : 200);
    });
    final eye = await EyeClient.init(_options(transport, batch: 1));
    addTearDown(eye.close);
    eye.track('offline');
    await Future<void>.delayed(Duration.zero);
    expect(eye.lastBackgroundError, isA<EyeRequestException>());
    expect(eye.bufferedEvents.single.eventName, 'offline');
    final original = eye.bufferedEvents.single.eventId;
    await expectLater(eye.flush(), throwsA(isA<EyeRequestException>()));
    fail = false;
    await eye.flush();
    expect(eye.bufferedEvents, isEmpty);
    expect(batches, hasLength(3));
    expect(batches.map((batch) => batch.single['event_id']),
        everyElement(original));
  });

  test('timer failures are retained without escaping to the caller zone', () async {
    final attempted = Completer<void>();
    final transport = MockClient((request) async {
      if (request.url.path == '/sessions') {
        return http.Response('{"id":"session"}', 200);
      }
      if (!attempted.isCompleted) attempted.complete();
      return http.Response('{}', 503);
    });
    final eye = await EyeClient.init(
      _options(transport, interval: const Duration(milliseconds: 5)),
    );
    addTearDown(eye.close);
    eye.track('timer');
    await attempted.future.timeout(const Duration(seconds: 5));
    await Future<void>.delayed(Duration.zero);
    eye.close();
    expect(eye.lastBackgroundError, isA<EyeRequestException>());
    expect(eye.bufferedEvents.single.eventName, 'timer');
  });

  test('failed background queue writes retain in-memory events', () async {
    final queue = _Queue()..fail = true;
    final transport = MockClient((request) async => http.Response(
      request.url.path == '/sessions' ? '{"id":"session"}' : '{}',
      200,
    ));
    final eye = await EyeClient.init(_options(transport, queue: queue));
    addTearDown(eye.close);
    eye.track('unsaved');
    await Future<void>.delayed(Duration.zero);
    expect(eye.lastBackgroundError, isA<StateError>());
    expect(eye.bufferedEvents.single.eventName, 'unsaved');
    queue.fail = false;
    await eye.flush();
    expect(queue.events, isEmpty);
    expect(eye.bufferedEvents, isEmpty);
  });

  test('acknowledged events are not resent after a storage failure', () async {
    final queue = _Queue();
    var uploads = 0;
    final transport = MockClient((request) async {
      if (request.url.path == '/sessions') {
        return http.Response('{"id":"session"}', 200);
      }
      uploads++;
      queue.fail = true;
      return http.Response('{}', 200);
    });
    final eye = await EyeClient.init(_options(transport, queue: queue));
    addTearDown(eye.close);
    eye.track('acknowledged');
    expect(queue.events, hasLength(1));
    await expectLater(eye.flush(), throwsStateError);
    expect(eye.bufferedEvents, isEmpty);
    expect(queue.events, hasLength(1));
    queue.fail = false;
    await eye.flush();
    expect(queue.events, isEmpty);
    expect(uploads, 1);
  });

  test('transport error wins when retry persistence also fails', () async {
    final queue = _Queue();
    final transport = MockClient((request) async {
      if (request.url.path == '/sessions') {
        return http.Response('{"id":"session"}', 200);
      }
      queue.fail = true;
      return http.Response('{}', 503);
    });
    final eye = await EyeClient.init(_options(transport, queue: queue));
    addTearDown(eye.close);
    eye.track('retry');
    await expectLater(eye.flush(), throwsA(isA<EyeRequestException>()));
    expect(eye.lastBackgroundError, isA<StateError>());
    expect(eye.bufferedEvents.single.eventName, 'retry');
  });
}
