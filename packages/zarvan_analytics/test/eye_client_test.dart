import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:zarvan_analytics/zarvan_analytics.dart';

class _Client extends http.BaseClient {
  final requests = <http.Request>[];
  bool fail = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request as http.Request);
    if (fail)
      return http.StreamedResponse(Stream.value(utf8.encode('no')), 500);
    final body = request.url.path.endsWith('/sessions')
        ? '{"ID":"session-1"}'
        : '{"accepted":1}';
    return http.StreamedResponse(Stream.value(utf8.encode(body)), 200);
  }
}

class _Store implements EyeInstallationStore {
  String? id;

  @override
  Future<String?> readAnonymousUserId() async => id;

  @override
  Future<void> writeAnonymousUserId(String value) async => id = value;
}

class _FailingQueueStore implements EyeQueueStore {
  @override
  Future<List<Map<String, Object?>>> readEvents() async =>
      throw StateError('unreadable queue');

  @override
  Future<void> writeEvents(List<Map<String, Object?>> events) async {}
}

EyeOptions _options(
  http.Client transport, {
  EyeInstallationStore? installation,
  EyeQueueStore? queue,
  int maxBufferSize = 1000,
  int maxPayloadBytes = 65536,
  Set<String> redactKeys = const {},
  Map<String, Object?> metadata = const {},
}) => EyeOptions(
  endpoint: 'https://eye.test/',
  apiKey: 'key',
  tenantId: 'game',
  httpClient: transport,
  installationStore: installation,
  queueStore: queue,
  maxBufferSize: maxBufferSize,
  maxPayloadBytes: maxPayloadBytes,
  redactKeys: redactKeys,
  metadata: metadata,
  flushInterval: Duration.zero,
  batchSize: 0,
);

void main() {
  test('validates options, event names, payload size and lifecycle', () async {
    final transport = _Client();
    for (final options in [
      EyeOptions(endpoint: 'https://eye.test', apiKey: 'key',
          tenantId: 'game', httpClient: transport, maxBufferSize: 0),
      EyeOptions(endpoint: 'https://eye.test', apiKey: 'key',
          tenantId: 'game', httpClient: transport, batchSize: -1),
      EyeOptions(endpoint: 'https://eye.test', apiKey: 'key',
          tenantId: 'game', httpClient: transport,
          flushInterval: const Duration(milliseconds: -1)),
    ]) {
      expect(() => EyeClient(options), throwsArgumentError);
    }
    final client = EyeClient(_options(transport, maxPayloadBytes: 16));
    addTearDown(client.close);
    expect(() => client.track('before-session'), throwsStateError);
    await client.ensureSession();
    for (final invalid in ['', 'has spaces', 'invalid/character']) {
      expect(() => client.track(invalid), throwsArgumentError);
    }
    expect(() => client.track('large', payload: {'data': '1234567890123456'}),
        throwsArgumentError);
    expect(client.bufferedEvents, isEmpty);
    await client.flush();
    expect(transport.requests, hasLength(1));
    client.close();
    client.close();
    expect(() => client.track('closed'), throwsStateError);
    expect(() => client.identify('closed'), throwsStateError);
    await expectLater(client.ensureSession(), throwsStateError);
    await expectLater(client.flush(), throwsStateError);
    await expectLater(client.clearIdentity(), throwsStateError);
  });

  test('init rejects collector errors with a useful exception', () async {
    final transport = _Client()..fail = true;
    await expectLater(
      EyeClient.init(_options(transport)),
      throwsA(isA<EyeRequestException>().having(
        (e) => e.toString(), 'message', contains('create session failed: 500'),
      )),
    );
  });

  test('event wire format round-trips and accepts missing optional fields', () {
    const event = EyeEvent(eventId: 'event-1', sessionId: 'session-1',
        eventName: 'launch', clientTimestamp: 123,
        payload: {'score': 4}, dims: {'level': 1});
    final restored = EyeEvent.fromJson(event.toJson());
    expect(restored.toJson(), event.toJson());
    final optional = EyeEvent.fromJson({
      'event_id': 'event-2', 'session_id': 'session-1',
      'event_name': 'launch', 'client_ts': 123,
    });
    expect(optional.payload, isNull);
    expect(optional.dims, isEmpty);
  });

  test('restores valid offline events, deduplicates and caps queue', () async {
    final queue = MemoryEyeQueueStore();
    final installation = MemoryEyeInstallationStore();
    Map<String, Object?> event(String id) => EyeEvent(
      eventId: id, sessionId: 'previous', eventName: 'offline',
      clientTimestamp: 1, payload: null, dims: const {},
    ).toJson();
    await queue.writeEvents([
      event('old'), {'invalid': true}, event('keep'), event('keep'),
      event('new'),
    ]);
    final client = await EyeClient.init(_options(_Client(),
        queue: queue, installation: installation, maxBufferSize: 2));
    addTearDown(client.close);
    expect(client.bufferedEvents.map((e) => e.eventId), ['keep', 'new']);
    expect(client.anonymousUserId, await installation.readAnonymousUserId());
    expect(client.anonymousUserId, matches(RegExp(r'^[0-9a-f]{32}
  test(
    'creates a session, enriches events, and flushes Eye wire format',
    () async {
      final transport = _Client();
      final client = EyeClient(
        EyeOptions(
          endpoint: 'https://eye.test/',
          apiKey: 'key',
          tenantId: 'game',
          httpClient: transport,
          flushInterval: Duration.zero,
          batchSize: 0,
        ),
      );
      expect(await client.ensureSession(), 'session-1');
      client.identify('player', {'plan': 'pro'});
      client.track('start', dims: {'level': 2});
      await client.flush();
      final data =
          jsonDecode(transport.requests.last.body) as Map<String, dynamic>;
      expect(data['events'][0]['session_id'], 'session-1');
      expect(data['events'][0]['dims'], {
        'level': 2,
        'plan': 'pro',
        'user_id': 'player',
      });
      client.close();
    },
  );

  test('requeues events after a failed flush', () async {
    final transport = _Client();
    final client = EyeClient(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    await client.ensureSession();
    client.track('start');
    transport.fail = true;
    await expectLater(client.flush(), throwsA(isA<EyeRequestException>()));
    expect(client.bufferedEvents, hasLength(1));
    client.close();
  });

  test('keeps the newest events within the configured buffer cap', () async {
    final transport = _Client();
    final client = EyeClient(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        maxBufferSize: 2,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    await client.ensureSession();
    client.track('first');
    client.track('second');
    client.track('third');

    expect(client.bufferedEvents.map((event) => event.eventName), [
      'second',
      'third',
    ]);
    client.close();
  });

  test('forceNew creates a replacement session', () async {
    final transport = _Client();
    final client = EyeClient(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(await client.ensureSession(), 'session-1');
    expect(await client.ensureSession(), 'session-1');
    expect(await client.ensureSession(forceNew: true), 'session-1');
    expect(
      transport.requests.where(
        (request) => request.url.path.endsWith('/sessions'),
      ),
      hasLength(2),
    );
    client.close();
  });

  test('init creates the default session before returning', () async {
    final transport = _Client();
    final client = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(client.sessionId, 'session-1');
    expect(transport.requests, hasLength(1));
    client.close();
  });

  test('init creates and restores an installation-wide anonymous id', () async {
    final store = _Store();
    final firstTransport = _Client();
    final first = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: firstTransport,
        installationStore: store,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(store.id, isNotEmpty);
    first.track('launch');
    expect(first.bufferedEvents.single.dims['anonymous_user_id'], store.id);
    first.close();

    final second = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: _Client(),
        installationStore: store,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(second.anonymousUserId, store.id);
    second.close();
  });

  test('activity records focus, idle and game time events', () async {
    final transport = _Client();
    final client = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    final activity = GameActivity(
      client,
      idleAfter: const Duration(milliseconds: 1),
      heartbeat: const Duration(milliseconds: 10),
    );
    activity.setFocused(false);
    activity.setFocused(true);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    activity.close();
    expect(
      client.bufferedEvents.map((event) => event.eventName),
      containsAll(<String>['game_blurred', 'game_focused', 'game_time']),
    );
    client.close();
  });
}
)));
    await client.flush();
    expect(await queue.readEvents(), isEmpty);
    client.track('saved');
    expect((await queue.readEvents()).single['event_name'], 'saved');
    await client.clearIdentity();
    expect(client.bufferedEvents, isEmpty);
    expect(await queue.readEvents(), isEmpty);
  });

  test('unreadable saved queue does not prevent a new session', () async {
    final client = await EyeClient.init(_options(_Client(),
        queue: _FailingQueueStore()));
    addTearDown(client.close);
    expect(client.sessionId, 'session-1');
    expect(client.bufferedEvents, isEmpty);
  });

  test('redacts configured keys case-insensitively and clears identity', () async {
    final client = await EyeClient.init(_options(_Client(),
        redactKeys: {'secret'}, metadata: {'version': 1}));
    addTearDown(client.close);
    client.login('player', {'rank': 2});
    client.track('custom', payload: {'SECRET': 'private', 'score': 5},
        dims: {'Secret': 'private', 'level': 3});
    final event = client.bufferedEvents.last;
    expect(event.payload, {'SECRET': '[REDACTED]', 'score': 5});
    expect(event.dims['Secret'], '[REDACTED]');
    expect(event.dims['version'], 1);
    expect(event.dims['rank'], 2);
    expect(event.dims['user_id'], 'player');
    client.logout();
    expect(client.bufferedEvents.last.eventName, 'logout');
    expect(client.bufferedEvents.last.dims, isNot(contains('user_id')));
    expect(client.bufferedEvents.last.dims, isNot(contains('rank')));
    expect(client.bufferedEvents.last.dims['anonymous_user_id'],
        client.anonymousUserId);
  });

  test('standard lifecycle helpers emit documented wire fields', () async {
    final client = await EyeClient.init(_options(_Client()));
    addTearDown(client.close);
    client.levelStarted('one', payload: {'seed': 5});
    client.levelCompleted('one', duration: const Duration(seconds: 2));
    client.levelFailed('two', reason: 'timeout');
    client.purchase('item', price: 4, currency: 'USD');
    client.adWatched('reward', rewarded: true);
    client.trackError(StateError('sample'), stackTrace: StackTrace.current,
        fatal: true);
    client.achievementUnlocked('win');
    client.quest('q', completed: false);
    client.quest('q', completed: true);
    client.checkpointReached('c');
    client.currencyChanged('coins', 2, spent: false);
    client.currencyChanged('coins', 1, spent: true);
    client.itemAcquired('key', quantity: 3);
    client.tutorialStep('start');
    final events = client.bufferedEvents;
    expect(events.map((e) => e.eventName), [
      'level_started', 'level_completed', 'level_failed', 'purchase',
      'ad_watched', 'error', 'achievement_unlocked', 'quest_started',
      'quest_completed', 'checkpoint_reached', 'currency_earned',
      'currency_spent', 'item_acquired', 'tutorial_step',
    ]);
    expect(events[0].payload, {'seed': 5});
    expect(events[1].dims['duration_ms'], 2000);
    expect(events[2].dims['reason'], 'timeout');
    expect(events[3].dims['price'], 4);
    expect(events[3].dims['currency'], 'USD');
    expect(events[4].dims['rewarded'], isTrue);
    expect(events[5].payload!['fatal'], isTrue);
    expect(events[5].payload!['stack_trace'], isNotEmpty);
    expect(events[12].dims['quantity'], 3);
  });

  test('concurrent flushes share one request and preserve newly queued events', () async {
    final transport = _Client();
    final client = await EyeClient.init(_options(transport));
    addTearDown(client.close);
    client.track('first');
    final first = client.flush();
    final second = client.flush();
    client.track('during');
    await Future.wait([first, second]);
    expect(transport.requests.where((r) => r.url.path == '/ingest'), hasLength(1));
    expect(client.bufferedEvents.single.eventName, 'during');
    await client.flush();
    expect(client.bufferedEvents, isEmpty);
  });

  test('activity validates intervals and handles closed state', () async {
    final client = await EyeClient.init(_options(_Client()));
    addTearDown(client.close);
    expect(() => GameActivity(client, idleAfter: Duration.zero),
        throwsArgumentError);
    expect(() => GameActivity(client, heartbeat: Duration.zero),
        throwsArgumentError);
    final activity = GameActivity(client, heartbeat: const Duration(days: 1));
    addTearDown(activity.close);
    expect(activity.isFocused, isTrue);
    expect(activity.isIdle, isFalse);
    activity.setFocused(false);
    final active = activity.activeTime;
    activity.setFocused(false);
    expect(activity.activeTime, active);
    activity.track('paused_action', payload: {'score': 1});
    expect(client.bufferedEvents.last.eventName, 'paused_action');
    activity.close();
    activity.close();
    expect(() => activity.activity(), throwsStateError);
    expect(() => activity.setFocused(true), throwsStateError);
    expect(() => activity.track('closed'), throwsStateError);
  });

  test(
    'creates a session, enriches events, and flushes Eye wire format',
    () async {
      final transport = _Client();
      final client = EyeClient(
        EyeOptions(
          endpoint: 'https://eye.test/',
          apiKey: 'key',
          tenantId: 'game',
          httpClient: transport,
          flushInterval: Duration.zero,
          batchSize: 0,
        ),
      );
      expect(await client.ensureSession(), 'session-1');
      client.identify('player', {'plan': 'pro'});
      client.track('start', dims: {'level': 2});
      await client.flush();
      final data =
          jsonDecode(transport.requests.last.body) as Map<String, dynamic>;
      expect(data['events'][0]['session_id'], 'session-1');
      expect(data['events'][0]['dims'], {
        'level': 2,
        'plan': 'pro',
        'user_id': 'player',
      });
      client.close();
    },
  );

  test('requeues events after a failed flush', () async {
    final transport = _Client();
    final client = EyeClient(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    await client.ensureSession();
    client.track('start');
    transport.fail = true;
    await expectLater(client.flush(), throwsA(isA<EyeRequestException>()));
    expect(client.bufferedEvents, hasLength(1));
    client.close();
  });

  test('keeps the newest events within the configured buffer cap', () async {
    final transport = _Client();
    final client = EyeClient(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        maxBufferSize: 2,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    await client.ensureSession();
    client.track('first');
    client.track('second');
    client.track('third');

    expect(client.bufferedEvents.map((event) => event.eventName), [
      'second',
      'third',
    ]);
    client.close();
  });

  test('forceNew creates a replacement session', () async {
    final transport = _Client();
    final client = EyeClient(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(await client.ensureSession(), 'session-1');
    expect(await client.ensureSession(), 'session-1');
    expect(await client.ensureSession(forceNew: true), 'session-1');
    expect(
      transport.requests.where(
        (request) => request.url.path.endsWith('/sessions'),
      ),
      hasLength(2),
    );
    client.close();
  });

  test('init creates the default session before returning', () async {
    final transport = _Client();
    final client = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(client.sessionId, 'session-1');
    expect(transport.requests, hasLength(1));
    client.close();
  });

  test('init creates and restores an installation-wide anonymous id', () async {
    final store = _Store();
    final firstTransport = _Client();
    final first = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: firstTransport,
        installationStore: store,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(store.id, isNotEmpty);
    first.track('launch');
    expect(first.bufferedEvents.single.dims['anonymous_user_id'], store.id);
    first.close();

    final second = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: _Client(),
        installationStore: store,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    expect(second.anonymousUserId, store.id);
    second.close();
  });

  test('activity records focus, idle and game time events', () async {
    final transport = _Client();
    final client = await EyeClient.init(
      EyeOptions(
        endpoint: 'https://eye.test',
        apiKey: 'key',
        tenantId: 'game',
        httpClient: transport,
        flushInterval: Duration.zero,
        batchSize: 0,
      ),
    );
    final activity = GameActivity(
      client,
      idleAfter: const Duration(milliseconds: 1),
      heartbeat: const Duration(milliseconds: 10),
    );
    activity.setFocused(false);
    activity.setFocused(true);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    activity.close();
    expect(
      client.bufferedEvents.map((event) => event.eventName),
      containsAll(<String>['game_blurred', 'game_focused', 'game_time']),
    );
    client.close();
  });
}
