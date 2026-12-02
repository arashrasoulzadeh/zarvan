import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('getClient returns a package:http-compatible client', () async {
    final network = GameNetwork(
      client: MockClient((request) async => http.Response('ok', 200)),
    );

    final http.Client sdkClient = network.getClient();
    expect(
      await sdkClient.get(Uri.https('example.test', '/')),
      isA<http.Response>(),
    );
    sdkClient.close();
    network.dispose();
  });

  test(
    'requests are background work unless a loading label is provided',
    () async {
      final loading = LoadingController(
        showAfter: const Duration(milliseconds: 10),
      );
      final network = GameNetwork(
        client: MockClient((request) async {
          await Future<void>.delayed(const Duration(milliseconds: 35));
          return http.Response('ok', 200);
        }),
      )..bindLoadingController(loading);

      await network.getClient().get(Uri.https('example.test', '/background'));
      expect(loading.isVisible, isFalse);

      final response = network
          .getClient(loadingLabel: 'Connecting')
          .get(Uri.https('example.test', '/blocking'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loading.isVisible, isTrue);
      expect(loading.label, 'Connecting');
      await response;
      expect(loading.isVisible, isFalse);

      network.dispose();
      loading.dispose();
    },
  );

  test(
    'withLoading tracks work that continues after an HTTP response',
    () async {
      final loading = LoadingController(
        showAfter: const Duration(milliseconds: 10),
      );
      final network = GameNetwork()..bindLoadingController(loading);
      final gate = Completer<int>();
      final operation = network.withLoading('Signing in', () => gate.future);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loading.isVisible, isTrue);
      expect(loading.label, 'Signing in');
      gate.complete(7);
      expect(await operation, 7);
      expect(loading.isVisible, isFalse);

      network.dispose();
      loading.dispose();
    },
  );
}
