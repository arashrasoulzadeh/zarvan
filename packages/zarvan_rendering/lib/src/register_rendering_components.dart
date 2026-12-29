import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/schemas.dart';

import 'rendering/animation.dart';
import 'rendering/animation_transition.dart';
import 'rendering/backdrop_blur.dart';
import 'rendering/clip_shape.dart';
import 'rendering/hit_flash.dart';
import 'rendering/hud_bar.dart';
import 'rendering/light2d.dart';
import 'rendering/nine_slice_sprite.dart';
import 'rendering/one_shot_fx.dart';
import 'rendering/parallax_layer.dart';
import 'rendering/particle.dart';
import 'rendering/particle_emitter.dart';
import 'rendering/particle_forces.dart';
import 'rendering/screen_tint.dart';
import 'rendering/shader_effect.dart';
import 'rendering/shape.dart';
import 'rendering/sprite.dart';
import 'rendering/sprite_material.dart';
import 'rendering/sprite_states.dart';
import 'rendering/static_tile_map_cache.dart';
import 'rendering/text.dart';

/// Registers render-facing component types used by [EngineView].
void registerRenderingComponents(World world) {
  world.components.register<Particle>(
    'particle', (value) => value.toJson(), Particle.fromJson,
    schema: particleSchema,
  );
  world.components.register<ParticleEmitter>(
    'particleEmitter', (value) => value.toJson(), ParticleEmitter.fromJson,
    schema: particleEmitterSchema,
  );
  world.components.register<ParticleForces>(
    'particleForces', (value) => value.toJson(), ParticleForces.fromJson,
    schema: particleForcesSchema,
  );
  world.components.register<Sprite>(
    'sprite', (value) => value.toJson(), Sprite.fromJson,
    schema: spriteSchema,
  );
  world.components.register<SpriteMaterial>(
    'spriteMaterial', (value) => value.toJson(), SpriteMaterial.fromJson,
  );
  world.components.register<AnimationState>(
    'animationState', (value) => value.toJson(), AnimationState.fromJson,
    schema: animationStateSchema,
  );
  world.components.register<SpriteStates>(
    'spriteStates', (value) => value.toJson(), SpriteStates.fromJson,
    schema: spriteStatesSchema,
  );
  world.components.register<OneShotFx>(
    'oneShotFx', (value) => value.toJson(), OneShotFx.fromJson,
    schema: oneShotFxSchema,
  );
  world.components.register<ParallaxLayer>(
    'parallaxLayer', (value) => value.toJson(), ParallaxLayer.fromJson,
    schema: parallaxLayerSchema,
  );
  world.components.register<Text>(
    'text', (value) => value.toJson(), Text.fromJson,
    schema: textSchema,
  );
  world.components.register<Shape>(
    'shape', (value) => value.toJson(), Shape.fromJson,
    schema: shapeSchema,
  );
  world.components.register<HudBar>(
    'hudBar', (value) => value.toJson(), HudBar.fromJson,
    schema: hudBarSchema,
  );
  world.components.register<NineSliceSprite>(
    'nineSliceSprite', (value) => value.toJson(), NineSliceSprite.fromJson,
    schema: nineSliceSpriteSchema,
  );
  world.components.register<AnimationTransition>(
    'animationTransition',
    (value) => value.toJson(),
    AnimationTransition.fromJson,
    schema: animationTransitionSchema,
  );
  world.components.register<Light2D>(
    'light2d', (value) => value.toJson(), Light2D.fromJson,
    schema: light2dSchema,
  );
  world.components.register<BackdropBlur>(
    'backdropBlur', (value) => value.toJson(), BackdropBlur.fromJson,
    schema: backdropBlurSchema,
  );
  world.components.register<ShaderEffect>(
    'shaderEffect', (value) => value.toJson(), ShaderEffect.fromJson,
    schema: shaderEffectSchema,
  );
  world.components.register<ScreenTint>(
    'screenTint', (value) => value.toJson(), ScreenTint.fromJson,
    schema: screenTintSchema,
  );
  world.components.register<HitFlash>(
    'hitFlash', (value) => value.toJson(), HitFlash.fromJson,
    schema: hitFlashSchema,
  );
  world.components.register<ClipShape>(
    'clipShape', (value) => value.toJson(), ClipShape.fromJson,
    schema: clipShapeSchema,
  );
  world.components.register<StaticTileMapCache>(
    'staticTileMapCache',
    (value) => value.toJson(),
    StaticTileMapCache.fromJson,
    schema: staticTileMapCacheSchema,
  );
}
