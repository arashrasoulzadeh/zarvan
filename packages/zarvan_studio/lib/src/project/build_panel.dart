import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../prefs/strings.dart';

/// Client for the authenticated build service. Tokens are held only in memory.
class StudioBuildClient {
  /// Creates a client for a loopback HTTP or HTTPS service.
  StudioBuildClient(String address, this.token) : base = Uri.parse(address) {
    final local = const {'localhost', '127.0.0.1', '::1'}.contains(base.host);
    if ((base.scheme != 'https' && !(base.scheme == 'http' && local)) ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        base.host.isEmpty ||
        (base.path.isNotEmpty && base.path != '/')) {
      throw const FormatException(
        'Use an HTTPS origin or a loopback HTTP origin.',
      );
    }
  }

  /// Service origin.
  final Uri base;

  /// Bearer credential for this session.
  final String token;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  Future<List<int>> _request(
    String path, {
    bool post = false,
    int limit = 16777216,
  }) async {
    final request = await _client.openUrl(
      post ? 'POST' : 'GET',
      base.resolve(path),
    );
    request.followRedirects = false;
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    final response = await request.close().timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.drain<void>();
      throw HttpException(
        'Build service returned HTTP ${response.statusCode}.',
      );
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 30))) {
      if (bytes.length + chunk.length > limit) {
        throw const FormatException(
          'Build service response exceeds the download limit.',
        );
      }
      bytes.addAll(chunk);
    }
    return bytes;
  }

  /// Reads a versioned JSON response or starts/cancels a run.
  Future<Map<String, dynamic>> json(String path, {bool post = false}) async =>
      jsonDecode(utf8.decode(await _request(path, post: post)))
          as Map<String, dynamic>;

  /// Downloads a file and verifies it against the published digest.
  Future<List<int>> artifact(String run, int index, String digest) async {
    final bytes = await _request(
      '/runs/${Uri.encodeComponent(run)}/artifacts/$index',
      limit: 256 * 1024 * 1024,
    );
    if (sha256.convert(bytes).toString() != digest) {
      throw const FormatException('Artifact checksum does not match.');
    }
    return bytes;
  }

  /// Releases network resources and credentials held by the client.
  void close() => _client.close(force: true);
}

/// Displays the trusted build service's history, live events and artifacts.
class StudioBuildPanel extends StatefulWidget {
  /// Creates a build service dialog.
  const StudioBuildPanel({super.key});

  @override
  State<StudioBuildPanel> createState() => _StudioBuildPanelState();
}

class _StudioBuildPanelState extends State<StudioBuildPanel> {
  final _address = TextEditingController(text: 'http://127.0.0.1:7422');
  final _token = TextEditingController();
  StudioBuildClient? _client;
  Timer? _timer;
  List<Map<String, dynamic>> _runs = [];
  final _events = <Map<String, dynamic>>[];
  String? _selected;
  String? _error;
  int _offset = 0;
  bool _busy = false;
  bool _polling = false;
  int _generation = 0;

  String t(String key) => switch (key) {
    'title' => StudioStrings.t('buildPanel.title'),
    'address' => StudioStrings.t('buildPanel.address'),
    'token' => StudioStrings.t('buildPanel.token'),
    'connect' => StudioStrings.t('buildPanel.connect'),
    'start' => StudioStrings.t('buildPanel.start'),
    'cancel' => StudioStrings.t('buildPanel.cancel'),
    'close' => StudioStrings.t('buildPanel.close'),
    _ => key,
  };

  Future<void> _connect() async {
    try {
      final client = StudioBuildClient(_address.text.trim(), _token.text);
      _timer?.cancel();
      _client?.close();
      _client = client;
      _selected = null;
      _events.clear();
      _offset = 0;
      _generation++;
      setState(() => _error = null);
      await _poll();
      if (mounted) {
        _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _poll() async {
    final client = _client;
    if (client == null || _polling) return;
    _polling = true;
    final generation = _generation;
    try {
      final response = await client.json('/runs');
      final runs = (response['runs'] as List).cast<Map<String, dynamic>>();
      final selected =
          _selected ?? (runs.isEmpty ? null : runs.first['runId'] as String);
      Map<String, dynamic>? events;
      if (selected != null) {
        events = await client.json(
          '/runs/${Uri.encodeComponent(selected)}/events?offset=$_offset',
        );
      }
      if (!mounted || generation != _generation || client != _client) return;
      setState(() {
        _runs = runs;
        _selected = selected;
        if (events != null) {
          _events.addAll(
            (events['events'] as List).cast<Map<String, dynamic>>(),
          );
          _offset = events['nextOffset'] as int;
          if (_events.length > 2000) {
            _events.removeRange(0, _events.length - 2000);
          }
        }
        _error = null;
      });
    } on Object catch (e) {
      if (mounted && generation == _generation) setState(() => _error = '$e');
    } finally {
      _polling = false;
    }
  }

  void _select(String id) {
    setState(() {
      _generation++;
      _selected = id;
      _offset = 0;
      _events.clear();
    });
    unawaited(_poll());
  }

  Future<void> _action(String path, {bool select = false}) async {
    final client = _client;
    if (client == null || _busy) return;
    setState(() => _busy = true);
    try {
      final result = await client.json(path, post: true);
      if (!mounted) return;
      if (select) _select(result['runId'] as String);
      await _poll();
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download(int index, Map<String, dynamic> ref) async {
    try {
      final location = await getSaveLocation(
        suggestedName: ref['path'].toString().split(RegExp(r'[/\\]')).last,
      );
      if (location == null) return;
      final data = await _client!.artifact(
        _selected!,
        index,
        ref['sha256'] as String,
      );
      await File(location.path).writeAsBytes(data);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _client?.close();
    _address.dispose();
    _token.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = _runs.where((r) => r['runId'] == _selected).firstOrNull;
    final artifacts = (run?['artifacts'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    return AlertDialog(
      title: Text(t('title')),
      content: SizedBox(
        width: 800,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _address,
                    decoration: InputDecoration(labelText: t('address')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _token,
                    obscureText: true,
                    decoration: InputDecoration(labelText: t('token')),
                  ),
                ),
                TextButton(onPressed: _connect, child: Text(t('connect'))),
              ],
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Row(
              children: [
                TextButton(
                  onPressed: _client == null || _busy
                      ? null
                      : () => _action('/runs', select: true),
                  child: Text(t('start')),
                ),
                TextButton(
                  onPressed: run?['status'] != 'running' || _busy
                      ? null
                      : () => _action('/runs/${_selected!}/cancel'),
                  child: Text(t('cancel')),
                ),
              ],
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 200,
                    child: ListView(
                      children: [
                        for (final r in _runs)
                          ListTile(
                            selected: r['runId'] == _selected,
                            title: Text(
                              r['runId'].toString(),
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(r['status'].toString()),
                            onTap: () => _select(r['runId'] as String),
                          ),
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final event in _events)
                          SelectableText(
                            '${event['kind']} ${event['stepId'] ?? ''} ${event['message'] ?? ''}',
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                        for (var i = 0; i < artifacts.length; i++)
                          if (artifacts[i]['kind'] == 'file')
                            TextButton(
                              onPressed: () => _download(i, artifacts[i]),
                              child: Text(artifacts[i]['path'].toString()),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('close')),
        ),
      ],
    );
  }
}
