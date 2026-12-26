import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:zarvan_studio/src/lsp/sdk_locator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('prefers the SDK named by the environment over installed copies', () {
    final found = findDartBinary(
      environment: {'DART_SDK': '/sdk', 'HOME': '/Users/me'},
      home: '/Users/me',
      exists: (path) =>
          path == '/sdk/bin/dart' || path.endsWith('dart-sdk/bin/dart'),
    );
    expect(found, '/sdk/bin/dart');
  });

  test('finds the usual Flutter install even when PATH does not have it', () {
    final found = findDartBinary(
      environment: {'PATH': '/usr/bin:/bin', 'HOME': '/Users/me'},
      home: '/Users/me',
      exists: (path) =>
          path == '/Users/me/develop/flutter/bin/cache/dart-sdk/bin/dart' ||
          path == '/Users/me/develop/flutter/bin/flutter',
    );
    expect(found, '/Users/me/develop/flutter/bin/cache/dart-sdk/bin/dart');
  });

  test('falls back to PATH when no known location exists', () {
    final found = findDartBinary(
      environment: {'PATH': '/odd/bin:/other', 'HOME': '/Users/me'},
      home: '/Users/me',
      exists: (path) => path == '/other/dart',
    );
    expect(found, '/other/dart');
  });

  test('returns null when no Dart is found anywhere', () {
    expect(
      findDartBinary(
        environment: {'PATH': ''},
        home: '/Users/me',
        exists: (_) => false,
      ),
      isNull,
    );
  });

  test('uses the configured Flutter SDK before other installations', () {
    final executable = Platform.isWindows ? 'dart.exe' : 'dart';
    final expected = p.join(
      '/configured',
      'bin',
      'cache',
      'dart-sdk',
      'bin',
      executable,
    );
    expect(
      findDartBinary(
        environment: {'FLUTTER_ROOT': '/other'},
        flutterSdk: '/configured',
        exists: (path) => path == expected,
      ),
      expected,
    );
  });

  test('uses the project FVM SDK when no SDK is configured', () {
    final executable = Platform.isWindows ? 'dart.exe' : 'dart';
    final sdk = p.normalize(p.absolute('project', '.fvm', 'flutter_sdk'));
    final flutter = p.join(
      sdk,
      'bin',
      Platform.isWindows ? 'flutter.bat' : 'flutter',
    );
    final dart = p.join(sdk, 'bin', 'cache', 'dart-sdk', 'bin', executable);
    expect(
      findDartBinary(
        projectRoot: 'project',
        environment: {},
        exists: (path) => path == flutter || path == dart,
      ),
      dart,
    );
  });

  test('accepts case-insensitive environment keys', () {
    final executable = Platform.isWindows ? 'dart.exe' : 'dart';
    final expected = p.join('/sdk', 'bin', executable);
    expect(
      findDartBinary(
        environment: {'dart_sdk': '/sdk'},
        exists: (path) => path == expected,
      ),
      expected,
    );
  });
}
