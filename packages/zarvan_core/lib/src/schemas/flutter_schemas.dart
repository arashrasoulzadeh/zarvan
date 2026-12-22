import 'field_schema.dart';

// Schemas for components registered by zarvan_flutter. See core_schemas.dart
// for the contract each must meet.

const _stringItem = FieldSchema('item', FieldType.string);
const _doubleItem = FieldSchema('item', FieldType.double);
const _intMapValue = FieldSchema('value', FieldType.int);
const _doubleMapValue = FieldSchema('value', FieldType.double);
const _stringMapValue = FieldSchema('value', FieldType.string);

const spriteSchema = ComponentSchema('sprite', [
  FieldSchema('atlasId', FieldType.string, required: true),
  FieldSchema('region', FieldType.string, required: true),
  FieldSchema('rotation', FieldType.double, defaultValue: 0),
  FieldSchema('scaleX', FieldType.double, defaultValue: 1),
  FieldSchema('scaleY', FieldType.double, defaultValue: 1),
  FieldSchema('screenSpace', FieldType.bool, defaultValue: false),
  FieldSchema('offsetX', FieldType.double, defaultValue: 0),
  FieldSchema('offsetY', FieldType.double, defaultValue: 0),
  FieldSchema('clipTop', FieldType.double, defaultValue: 0),
  FieldSchema('clipBottom', FieldType.double, defaultValue: 1),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
  FieldSchema('normalAtlasId', FieldType.string, optional: true),
  FieldSchema('tintArgb', FieldType.int, optional: true),
]);

const _animationEventFields = [
  FieldSchema('type', FieldType.string, required: true),
  FieldSchema('data', FieldType.object, optional: true),
];

const _spriteClipFields = [
  FieldSchema('atlasId', FieldType.string, required: true),
  FieldSchema('frames', FieldType.int, required: true),
  FieldSchema('loop', FieldType.bool, defaultValue: false),
  FieldSchema('frameSeconds', FieldType.double, defaultValue: 0.1),
  FieldSchema(
    'frameEvents',
    FieldType.list,
    optional: true,
    items: FieldSchema(
      'frame',
      FieldType.list,
      items: FieldSchema(
        'event',
        FieldType.object,
        properties: _animationEventFields,
      ),
    ),
  ),
];

const _sceneTransitionConfigFields = [
  FieldSchema(
    'type',
    FieldType.enumeration,
    options: [
      'fade',
      'iris',
      'slideLeft',
      'slideRight',
      'slideUp',
      'slideDown',
      'crossfade',
      'pixelDissolve',
      'portal',
      'pageTurn',
      'lanterns',
      'ripple',
    ],
    defaultValue: 'fade',
  ),
  FieldSchema('duration', FieldType.double, min: 0, defaultValue: 0.5),
  FieldSchema(
    'easing',
    FieldType.enumeration,
    options: ['linear', 'easeInQuad', 'easeOutQuad', 'easeInOutQuad'],
    defaultValue: 'easeInOutQuad',
  ),
  FieldSchema('fadeColorArgb', FieldType.int, defaultValue: 0xFF000000),
  FieldSchema('portalX', FieldType.double, defaultValue: 0),
  FieldSchema('portalY', FieldType.double, defaultValue: 0),
  FieldSchema('portalColorArgb', FieldType.int, defaultValue: 0xFFFFFFFF),
  FieldSchema('portalReverse', FieldType.bool, defaultValue: false),
  FieldSchema('originX', FieldType.double, defaultValue: 0.5),
  FieldSchema('originY', FieldType.double, defaultValue: 0.5),
  FieldSchema('inputGraceSeconds', FieldType.double, min: 0, defaultValue: 0.1),
];

/// The typed JSON fields shared by `AnimationClip` values embedded in components.
const animationClipFields = [
  FieldSchema('name', FieldType.string, required: true),
  FieldSchema(
    'frameRegions',
    FieldType.list,
    required: true,
    items: FieldSchema('region', FieldType.string),
  ),
  FieldSchema('frameDurationSeconds', FieldType.double, defaultValue: 0.1),
  FieldSchema('loop', FieldType.bool, defaultValue: true),
  FieldSchema(
    'frameOffsetsX',
    FieldType.list,
    optional: true,
    sameLengthAs: 'frameRegions',
    items: FieldSchema('offset', FieldType.double),
  ),
  FieldSchema(
    'frameOffsetsY',
    FieldType.list,
    optional: true,
    sameLengthAs: 'frameRegions',
    items: FieldSchema('offset', FieldType.double),
  ),
  FieldSchema(
    'frameEvents',
    FieldType.list,
    optional: true,
    sameLengthAs: 'frameRegions',
    items: FieldSchema(
      'frame',
      FieldType.list,
      items: FieldSchema(
        'event',
        FieldType.object,
        properties: _animationEventFields,
      ),
    ),
  ),
];

const hitFlashSchema = ComponentSchema('hitFlash', [
  FieldSchema('remaining', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('tintArgb', FieldType.int, defaultValue: 0xFFFF3333),
]);

const animationStateSchema = ComponentSchema('animationState', [
  FieldSchema(
    'clip',
    FieldType.object,
    required: true,
    properties: animationClipFields,
  ),
  FieldSchema('frameIndex', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('elapsed', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('playing', FieldType.bool, defaultValue: true),
  FieldSchema('crossfadeSeconds', FieldType.double, min: 0, defaultValue: 0),
]);

const spriteStatesSchema = ComponentSchema('spriteStates', [
  FieldSchema(
    'clips',
    FieldType.object,
    required: true,
    values: FieldSchema(
      'clip',
      FieldType.object,
      properties: _spriteClipFields,
    ),
  ),
  FieldSchema('current', FieldType.string, defaultValue: 'idle'),
  FieldSchema('restState', FieldType.string, defaultValue: 'idle'),
  FieldSchema('holdStates', FieldType.list, items: _stringItem),
]);

const oneShotFxSchema = ComponentSchema('oneShotFx', []);

const inputStateSchema = ComponentSchema('inputState', [
  FieldSchema('pressed', FieldType.list, items: _stringItem),
  FieldSchema('axes', FieldType.object, values: _doubleMapValue),
]);

const parallaxLayerSchema = ComponentSchema('parallaxLayer', [
  FieldSchema('atlasId', FieldType.string, required: true),
  FieldSchema('region', FieldType.string, required: true),
  FieldSchema('scrollFactorX', FieldType.double, defaultValue: 0.5),
  FieldSchema('scrollFactorY', FieldType.double, defaultValue: 0),
  FieldSchema('tileX', FieldType.bool, defaultValue: true),
  FieldSchema('tileY', FieldType.bool, defaultValue: false),
  FieldSchema('fitHeight', FieldType.bool, defaultValue: false),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
]);

const textSchema = ComponentSchema('text', [
  FieldSchema('text', FieldType.string, required: true),
  FieldSchema('fontSize', FieldType.double, min: 1, defaultValue: 16),
  FieldSchema('colorArgb', FieldType.int, defaultValue: 4294967295),
  FieldSchema(
    'align',
    FieldType.enumeration,
    options: ['left', 'center', 'right'],
    defaultValue: 'center',
  ),
  FieldSchema('screenSpace', FieldType.bool, defaultValue: false),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
  FieldSchema('maxWidth', FieldType.double, min: 0, optional: true),
  FieldSchema('textScale', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('alpha', FieldType.double, min: 0, max: 1, defaultValue: 1),
  FieldSchema('rtl', FieldType.bool, optional: true),
  FieldSchema('fontFamily', FieldType.string, optional: true),
  FieldSchema('shadowArgb', FieldType.int, optional: true),
]);

const hudBarSchema = ComponentSchema('hudBar', [
  FieldSchema('value', FieldType.double, required: true, min: 0),
  FieldSchema('maxValue', FieldType.double, required: true, min: 0),
  FieldSchema('width', FieldType.double, min: 0, defaultValue: 100),
  FieldSchema('height', FieldType.double, min: 0, defaultValue: 12),
  FieldSchema('fillColorArgb', FieldType.int, defaultValue: 4283300428),
  FieldSchema('backgroundColorArgb', FieldType.int, defaultValue: 2147483648),
  FieldSchema('screenSpace', FieldType.bool, defaultValue: true),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
]);

const shapeSchema = ComponentSchema('shape', [
  FieldSchema(
    'kind',
    FieldType.enumeration,
    options: ['circle', 'roundedRect', 'ring'],
    defaultValue: 'circle',
  ),
  FieldSchema('width', FieldType.double, min: 0, defaultValue: 40),
  FieldSchema('height', FieldType.double, min: 0, defaultValue: 40),
  FieldSchema('cornerRadius', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('rotation', FieldType.double, defaultValue: 0),
  FieldSchema('strokeWidth', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('colorArgb', FieldType.int, defaultValue: 4294967295),
  FieldSchema('dashLength', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('gapLength', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('screenSpace', FieldType.bool, defaultValue: false),
  FieldSchema('alpha', FieldType.double, min: 0, max: 1, defaultValue: 1),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
]);

const nineSliceSpriteSchema = ComponentSchema('nineSliceSprite', [
  FieldSchema('atlasId', FieldType.string, required: true),
  FieldSchema('region', FieldType.string, required: true),
  FieldSchema('width', FieldType.double, required: true, min: 0),
  FieldSchema('height', FieldType.double, required: true, min: 0),
  FieldSchema('insetLeft', FieldType.double, required: true, min: 0),
  FieldSchema('insetTop', FieldType.double, required: true, min: 0),
  FieldSchema('insetRight', FieldType.double, required: true, min: 0),
  FieldSchema('insetBottom', FieldType.double, required: true, min: 0),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
]);

const animationTransitionSchema = ComponentSchema('animationTransition', [
  FieldSchema('atlasId', FieldType.string, required: true),
  FieldSchema('region', FieldType.string, required: true),
  FieldSchema('scaleX', FieldType.double, defaultValue: 1),
  FieldSchema('scaleY', FieldType.double, defaultValue: 1),
  FieldSchema('rotation', FieldType.double, defaultValue: 0),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
  FieldSchema('remainingSeconds', FieldType.double, required: true, min: 0),
  FieldSchema('totalSeconds', FieldType.double, required: true, min: 0),
]);

const light2dSchema = ComponentSchema('light2d', [
  FieldSchema('radius', FieldType.double, min: 0, defaultValue: 100),
  FieldSchema('intensity', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('colorArgb', FieldType.int, defaultValue: 16777215),
  FieldSchema('coneAngle', FieldType.double, min: 0, optional: true),
  FieldSchema('coneDirection', FieldType.double, defaultValue: 0),
  FieldSchema('castsShadows', FieldType.bool, defaultValue: false),
  FieldSchema('blockOneWayPlatforms', FieldType.bool, defaultValue: false),
  FieldSchema('flickerSpeed', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('flickerAmount', FieldType.double, min: 0, defaultValue: 0.3),
  FieldSchema('flickerAffectsRadius', FieldType.bool, defaultValue: true),
  FieldSchema('baseIntensity', FieldType.double, min: 0, optional: true),
  FieldSchema('baseRadius', FieldType.double, min: 0, optional: true),
  FieldSchema('flickerElapsed', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('shadowRayCount', FieldType.int, min: 1, defaultValue: 48),
  FieldSchema(
    'shadowSmoothingSeconds',
    FieldType.double,
    min: 0,
    defaultValue: 0,
  ),
  FieldSchema('shadowEdgeSoftness', FieldType.double, min: 0, defaultValue: 8),
  FieldSchema('minZIndex', FieldType.int, optional: true),
  FieldSchema('maxZIndex', FieldType.int, optional: true),
  FieldSchema('cacheShadowGeometry', FieldType.bool, defaultValue: false),
  FieldSchema('overbrightIntensity', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('openAirFalloffScale', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('useGpuShadows', FieldType.bool, defaultValue: false),
]);

const backdropBlurSchema = ComponentSchema('backdropBlur', [
  FieldSchema('sigma', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('belowZIndex', FieldType.int, required: true),
]);

const shaderEffectSchema = ComponentSchema('shaderEffect', [
  FieldSchema(
    'kind',
    FieldType.enumeration,
    options: ['portal', 'glow', 'shine'],
    defaultValue: 'portal',
  ),
  FieldSchema('shaderAsset', FieldType.string),
  FieldSchema('width', FieldType.double, min: 0, required: true),
  FieldSchema('height', FieldType.double, min: 0, required: true),
  FieldSchema('rotation', FieldType.double, defaultValue: 0),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
  FieldSchema('speed', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('images', FieldType.list, items: _stringItem),
  FieldSchema('blur', FieldType.double, min: 0, defaultValue: 0.03),
  FieldSchema('detail', FieldType.double, min: 1, defaultValue: 30),
  FieldSchema('rimGlow', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('saturation', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('border', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('intensity', FieldType.double, min: 0, defaultValue: 0.5),
  FieldSchema('period', FieldType.double, min: 0, defaultValue: 5),
  FieldSchema('rimArgb', FieldType.int, defaultValue: 0xFFB5400C),
  FieldSchema('armArgb', FieldType.int, defaultValue: 0xFFFFC53D),
  FieldSchema('coreArgb', FieldType.int, defaultValue: 0xFFFFF1B8),
  FieldSchema('params', FieldType.list, items: _doubleItem),
]);

const screenTintSchema = ComponentSchema('screenTint', [
  FieldSchema('colorArgb', FieldType.int, required: true),
]);

const staticTileMapCacheSchema = ComponentSchema('staticTileMapCache', [
  FieldSchema(
    'chunkSizeCells',
    FieldType.int,
    min: 1,
    max: 64,
    defaultValue: 8,
  ),
  FieldSchema('revision', FieldType.int, min: 0, defaultValue: 0),
]);

const clipShapeSchema = ComponentSchema('clipShape', [
  FieldSchema('isCircle', FieldType.bool, defaultValue: true),
  FieldSchema('radius', FieldType.double, min: 0, defaultValue: 100),
  FieldSchema('width', FieldType.double, min: 0, defaultValue: 200),
  FieldSchema('height', FieldType.double, min: 0, defaultValue: 200),
  FieldSchema(
    'mode',
    FieldType.enumeration,
    options: ['reveal', 'cutout'],
    defaultValue: 'reveal',
  ),
  FieldSchema('softness', FieldType.double, min: 0, defaultValue: 0),
]);

const playerOptionsSchema = ComponentSchema('playerOptions', [
  FieldSchema('masterVolume', FieldType.double, min: 0, max: 1),
  FieldSchema('musicVolume', FieldType.double, min: 0, max: 1),
  FieldSchema('sfxVolume', FieldType.double, min: 0, max: 1),
  FieldSchema('controlScheme', FieldType.string),
  FieldSchema('keyboardBindings', FieldType.object, values: _intMapValue),
  FieldSchema('gamepadBindings', FieldType.object, values: _intMapValue),
  FieldSchema('touchBindings', FieldType.object, values: _stringMapValue),
  FieldSchema('textScale', FieldType.double, min: 0),
  FieldSchema('highContrast', FieldType.bool),
  FieldSchema('colorblindMode', FieldType.string),
  FieldSchema('reduceMotion', FieldType.bool),
  FieldSchema('screenShakeIntensity', FieldType.double, min: 0),
  FieldSchema('dialogueSpeed', FieldType.double, min: 0),
  FieldSchema('locale', FieldType.string),
  FieldSchema('showFpsOverlay', FieldType.bool),
  FieldSchema('custom', FieldType.object),
]);

const sceneTransitionSchema = ComponentSchema('sceneTransition', [
  FieldSchema(
    'config',
    FieldType.object,
    required: true,
    properties: _sceneTransitionConfigFields,
  ),
  FieldSchema('covering', FieldType.bool),
  FieldSchema('progress', FieldType.double, min: 0, max: 1),
  FieldSchema('isRunning', FieldType.bool),
  FieldSchema('isComplete', FieldType.bool),
]);

const selectionMarkerSchema = ComponentSchema('selectionMarker', [
  FieldSchema('owner', FieldType.int, required: true, min: 0),
]);
