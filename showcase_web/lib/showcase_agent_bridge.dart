import 'dart:convert';
import 'dart:html' as html;
import 'dart:js_util' as js_util;

import 'showcase_catalog.dart';

/// Callbacks supplied by `_FeatureShowcaseAppState` so external agents and
/// automated browser scripts can inspect and drive every showcase scene
/// deterministically through `window.zarvanShowcase` or the DOM state node.
class ShowcaseAgentCallbacks {
  const ShowcaseAgentCallbacks({
    required this.getState,
    required this.getLogs,
    required this.getWorldSnapshot,
    required this.selectScene,
    required this.setSearch,
    required this.setCategory,
    required this.setPaused,
    required this.setDebuggerTab,
    required this.setShowDebugger,
    required this.setControl,
    required this.stepTicks,
    required this.resetScene,
  });

  final Map<String, dynamic> Function() getState;
  final List<String> Function(int limit) getLogs;
  final Map<String, dynamic> Function() getWorldSnapshot;
  final bool Function(String sceneId) selectScene;
  final void Function(String query) setSearch;
  final bool Function(String category) setCategory;
  final void Function(bool paused) setPaused;
  final void Function(int tab) setDebuggerTab;
  final void Function(bool visible) setShowDebugger;
  final bool Function(String key, dynamic value) setControl;
  final void Function(int ticks) stepTicks;
  final void Function() resetScene;
}

/// Installs `window.zarvanShowcase` and keeps `<script id="zarvan-showcase-state"
/// type="application/json">` synchronized for DOM-based and JS-based agents.
class ShowcaseAgentBridge {
  static const String stateElementId = 'zarvan-showcase-state';

  static void install(ShowcaseAgentCallbacks cb) {
    final api = js_util.jsify({
      'describe': js_util.allowInterop(() => jsonEncode(_schema())),
      'listScenes': js_util.allowInterop(
        () => jsonEncode([
          for (final s in ShowcaseSceneId.values)
            {
              'id': s.name,
              'title': s.title,
              'description': s.subtitle,
              'category': s.category.name,
              'package': s.packageName,
              'keywords': s.keywords,
            },
        ]),
      ),
      'getState': js_util.allowInterop(() => jsonEncode(cb.getState())),
      'getLogs': js_util.allowInterop(
        ([int limit = 30]) => jsonEncode(cb.getLogs(limit)),
      ),
      'getSnapshot': js_util.allowInterop(
        () => jsonEncode(cb.getWorldSnapshot()),
      ),
      'selectScene': js_util.allowInterop(
        (String id) => jsonEncode({
          'ok': cb.selectScene(id),
          'scene': cb.getState()['scene'],
        }),
      ),
      'setSearch': js_util.allowInterop((String query) {
        cb.setSearch(query);
        return jsonEncode({'ok': true, 'searchQuery': query});
      }),
      'setCategory': js_util.allowInterop(
        (String cat) => jsonEncode({'ok': cb.setCategory(cat)}),
      ),
      'setPaused': js_util.allowInterop((bool paused) {
        cb.setPaused(paused);
        return jsonEncode({'ok': true, 'paused': paused});
      }),
      'setTab': js_util.allowInterop((int tab) {
        cb.setDebuggerTab(tab);
        return jsonEncode({'ok': true, 'debuggerTab': tab});
      }),
      'setShowDebugger': js_util.allowInterop((bool show) {
        cb.setShowDebugger(show);
        return jsonEncode({'ok': true, 'showDebugger': show});
      }),
      'setControl': js_util.allowInterop(
        (String key, dynamic value) =>
            jsonEncode({'ok': cb.setControl(key, value), 'key': key}),
      ),
      'step': js_util.allowInterop(([int ticks = 1]) {
        cb.stepTicks(ticks);
        return jsonEncode({'ok': true, 'tick': cb.getState()['tick']});
      }),
      'resetScene': js_util.allowInterop(() {
        cb.resetScene();
        return jsonEncode({'ok': true, 'scene': cb.getState()['scene']});
      }),
    });

    js_util.setProperty(html.window, 'zarvanShowcase', api);
    publishDomState(cb.getState());
  }

  /// Writes the latest state JSON to `<script id="zarvan-showcase-state">`
  /// and mirrors key attributes onto `document.body.dataset`.
  static void publishDomState(Map<String, dynamic> state) {
    final doc = html.document;
    var el = doc.getElementById(stateElementId);
    if (el == null) {
      el = html.ScriptElement()
        ..id = stateElementId
        ..type = 'application/json';
      doc.head?.append(el);
    }
    el.text = jsonEncode(state);

    final body = doc.body;
    if (body != null) {
      body.dataset['zarvanScene'] = '${state['scene'] ?? ''}';
      body.dataset['zarvanCategory'] = '${state['category'] ?? ''}';
      body.dataset['zarvanPaused'] = '${state['paused'] ?? false}';
      body.dataset['zarvanTick'] = '${state['tick'] ?? 0}';
      body.dataset['zarvanEntities'] = '${state['entityCount'] ?? 0}';
    }
  }

  static void uninstall() {
    js_util.setProperty(html.window, 'zarvanShowcase', null);
  }

  static Map<String, dynamic> _schema() => {
    'version': 1,
    'object': 'window.zarvanShowcase',
    'domStateElement': '#$stateElementId',
    'urlParams': [
      'demo=features',
      'scene=<sceneId>',
      'category=<categoryName>',
      'search=<query>',
      'paused=<0|1>',
      'tab=<0|1|2>',
      'debug=<0|1>',
    ],
    'methods': [
      'describe()',
      'listScenes()',
      'getState()',
      'getLogs(limit?)',
      'getSnapshot()',
      'selectScene(sceneId)',
      'setSearch(query)',
      'setCategory(categoryName)',
      'setPaused(bool)',
      'setTab(0|1|2)',
      'setShowDebugger(bool)',
      'setControl(key, value)',
      'step(ticks?)',
      'resetScene()',
    ],
    'controls': [
      'ySort',
      'cameraRotationDeg',
      'cameraShakeMag',
      'rayAngleDeg',
      'dayHour',
      'postFxPreset',
      'colorblindMode',
      'shaderEffectIdx',
      'shaderSize',
      'procMode',
      'seed',
      'particlePreset',
      'particleRate',
      'audioDistance',
      'audioDopplerVel',
      'ropeWind',
      'ecsSpeed',
      'shapeStroke',
      'vortexEnabled',
      'vortexStrength',
      'bufferWindow',
      'rtlPreview',
      'netLatencyMs',
      'netDropPct',
      'parallaxLayers',
      'showTileBitmask',
      'logPaused',
      'logFilter',
      'entityFilter',
    ],
  };
}
