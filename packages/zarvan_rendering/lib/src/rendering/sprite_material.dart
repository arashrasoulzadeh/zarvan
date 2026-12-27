import 'dart:ui' as ui;

/// Per-entity/per-sprite custom shader material component allowing individual
/// sprites to bind a [ui.FragmentShader], ordered float uniforms, specular
/// atlas metadata, and blend mode without spawning a separate `ShaderEffect`.
class SpriteMaterial {
  SpriteMaterial({
    required this.shaderAssetId,
    List<double>? uniforms,
    this.specularAtlasId,
    this.blendModeName = 'srcOver',
    this.enabled = true,
  }) : uniforms = uniforms ?? [];

  /// Registered fragment shader asset key.
  String shaderAssetId;

  /// Ordered float uniforms bound to indices `0..uniforms.length - 1`.
  List<double> uniforms;

  /// Optional specular map atlas ID sampled by lighting-aware materials.
  String? specularAtlasId;

  /// Blend mode name matching `ui.BlendMode.name`.
  String blendModeName;

  /// When `false`, renderer falls back to the standard sprite pipeline.
  bool enabled;

  /// Resolves [blendModeName] to a `ui.BlendMode` (defaults to `srcOver`).
  ui.BlendMode get blendMode => ui.BlendMode.values.firstWhere(
    (m) => m.name == blendModeName,
    orElse: () => ui.BlendMode.srcOver,
  );

  /// Writes [uniforms] sequentially onto [shader] starting at [startIndex].
  void applyUniforms(ui.FragmentShader shader, {int startIndex = 0}) {
    for (var i = 0; i < uniforms.length; i++) {
      shader.setFloat(startIndex + i, uniforms[i]);
    }
  }

  Map<String, dynamic> toJson() => {
    'shaderAssetId': shaderAssetId,
    if (uniforms.isNotEmpty) 'uniforms': uniforms,
    if (specularAtlasId != null) 'specularAtlasId': specularAtlasId,
    if (blendModeName != 'srcOver') 'blendModeName': blendModeName,
    'enabled': enabled,
  };

  factory SpriteMaterial.fromJson(Map<String, dynamic> json) => SpriteMaterial(
    shaderAssetId: json['shaderAssetId'] as String? ?? '',
    uniforms: (json['uniforms'] as List<dynamic>? ?? const [])
        .map((v) => (v as num).toDouble())
        .toList(),
    specularAtlasId: json['specularAtlasId'] as String?,
    blendModeName: json['blendModeName'] as String? ?? 'srcOver',
    enabled: json['enabled'] as bool? ?? true,
  );
}
