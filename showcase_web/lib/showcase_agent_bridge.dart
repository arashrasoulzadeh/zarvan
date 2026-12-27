import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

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
///
/// Uses `package:web` + `dart:js_interop` for WebAssembly compatibility.
class ShowcaseAgentBridge {
  static const String stateElementId = 'zarvan-showcase-state';

  static void install(ShowcaseAgentCallbacks cb) {
    final obj = JSObject();
    obj.setProperty('describe'.toJS, (() => jsonEncode(_schema())).toJS);
    obj.setProperty(
      'listScenes'.toJS,
      (() => jsonEncode([
            for (final s in ShowcaseSceneId.values)
              {
                'id': s.name,
                'title': s.title,
                'description': s.subtitle,
                'category': s.category.name,
                'package': s.packageName,
                'keywords': s.keywords,
              },
          ]))
          .toJS,
    );
    obj.setProperty('getState'.toJS, (() => jsonEncode(cb.getState())).toJS);
    obj.setProperty(
      'getLogs'.toJS,
      ((JSNumber? limit) => jsonEncode(cb.getLogs(limit?.toDartInt ?? 30))).toJS,
    );
    obj.setProperty(
      'getSnapshot'.toJS,
      (() => jsonEncode(cb.getWorldSnapshot())).toJS,
    );
    obj.setProperty(
      'selectScene'.toJS,
      ((String id) => jsonEncode({
            'ok': cb.selectScene(id),
            'scene': cb.getState()['scene'],
          }))
          .toJS,
    );
    obj.setProperty(
      'setSearch'.toJS,
      ((String query) {
        cb.setSearch(query);
        return jsonEncode({'ok': true, 'searchQuery': query});
      }).toJS,
    );
    obj.setProperty(
      'setCategory'.toJS,
      ((String cat) => jsonEncode({'ok': cb.setCategory(cat)})).toJS,
    );
    obj.setProperty(
      'setPaused'.toJS,
      ((bool paused) {
        cb.setPaused(paused);
        return jsonEncode({'ok': true, 'paused': paused});
      }).toJS,
    );
    obj.setProperty(
      'setTab'.toJS,
      ((int tab) {
        cb.setDebuggerTab(tab);
        return jsonEncode({'ok': true, 'debuggerTab': tab});
      }).toJS,
    );
    obj.setProperty(
      'setShowDebugger'.toJS,
      ((bool show) {
        cb.setShowDebugger(show);
        return jsonEncode({'ok': true, 'showDebugger': show});
      }).toJS,
    );
    obj.setProperty(
      'setControl'.toJS,
      ((String key, JSAny? value) => jsonEncode({
            'ok': cb.setControl(key, value?.dartify()),
            'key': key,
          }))
          .toJS,
    );
    obj.setProperty(
      'step'.toJS,
      ((JSNumber? ticks) {
        cb.stepTicks(ticks?.toDartInt ?? 1);
        return jsonEncode({'ok': true, 'tick': cb.getState()['tick']});
      }).toJS,
    );
    obj.setProperty(
      'resetScene'.toJS,
      (() {
        cb.resetScene();
        return jsonEncode({'ok': true, 'scene': cb.getState()['scene']});
      }).toJS,
    );
    obj.setProperty(
      'getShareUrl'.toJS,
      (() {
        final s = cb.getState();
        final uri = Uri(
          queryParameters: {
            'demo': 'features',
            'scene': '${s['scene'] ?? 'ecs'}',
            'category': '${s['category'] ?? 'all'}',
            if (s['paused'] == true) 'paused': '1',
            if (s['debuggerTab'] != null && s['debuggerTab'] != 0)
              'tab': '${s['debuggerTab']}',
          },
        );
        return '?${uri.query}';
      }).toJS,
    );

    web.window.setProperty('zarvanShowcase'.toJS, obj);
    publishDomState(cb.getState());
  }

  /// Writes the latest state JSON to `<script id="zarvan-showcase-state">`
  /// and mirrors key attributes onto `document.body.dataset`.
  static void publishDomState(Map<String, dynamic> state) {
    final doc = web.document;
    var el = doc.getElementById(stateElementId);
    if (el == null) {
      final script = web.HTMLScriptElement()
        ..id = stateElementId
        ..type = 'application/json';
      doc.head?.appendChild(script);
      el = script;
    }
    el.textContent = jsonEncode(state);

    final body = doc.body;
    if (body != null) {
      body.dataset.setProperty('zarvanScene'.toJS, '${state['scene'] ?? ''}'.toJS);
      body.dataset.setProperty(
        'zarvanCategory'.toJS,
        '${state['category'] ?? ''}'.toJS,
      );
      body.dataset.setProperty(
        'zarvanPaused'.toJS,
        '${state['paused'] ?? false}'.toJS,
      );
      body.dataset.setProperty('zarvanTick'.toJS, '${state['tick'] ?? 0}'.toJS);
      body.dataset.setProperty(
        'zarvanEntities'.toJS,
        '${state['entityCount'] ?? 0}'.toJS,
      );
    }
  }

  static void uninstall() {
    web.window.setProperty('zarvanShowcase'.toJS, null);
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
      'getShareUrl()',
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
      'genreIndex',
      'studioPkgIdx',
      'varScore',
      'dialogueNode',
      'logPaused',
      'logFilter',
      'entityFilter',
    ],
  };
}
