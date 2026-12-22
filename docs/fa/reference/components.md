---
title: مرجع مؤلفه‌ها (۱۲۵ مؤلفه)
description: مرجع کامل تمام ۱۲۵ مؤلفهٔ داخلی ZARVAN و ساختار دقیق JSON آن‌ها در World.toJson و Level.loadInto.
---

# مرجع مؤلفه‌ها

<!-- ترجمهٔ مرجع تولیدشده از روی docs/reference/components.md. -->

تمامی مؤلفه‌های داخلی موتور و دقیقاً همان ساختار JSON که در `World.toJson()` تولید می‌شود و توسط `applyPatch` و `Level.loadInto` پذیرفته می‌شود. این مرجع مستقیماً از روی طرح‌واره‌های `zarvan_core/schemas.dart` ساخته شده است — همان طرح‌واره‌هایی که Studio و `zarvan lint` برای اعتبارسنجی استفاده می‌کنند.

**۱۲۵ مؤلفه**، گروه‌بندی‌شده بر پایهٔ دامنهٔ داده. طرح‌واره‌ها در Core نگهداری می‌شوند و کتابخانه‌های مالک، مؤلفه‌های خود را ثبت می‌کنند. پرش سریع به: [Core](#zarvan_core) · [رندرینگ و پوسته](#renderer-and-shell) · [گیم‌پلی · پلتفرمر](#gameplay-platformer) · [گیم‌پلی · Idle و نبرد موجی](#gameplay-idle)

## zarvan_core

داده‌های عمومی مشترک میان ژانرها. ثبت‌شده توسط `registerCoreComponents`.

### `position`

| فیلد | نوع | توضیحات |
|---|---|---|
| `x` | `double` | الزامی; پیش‌فرض `0` |
| `y` | `double` | الزامی; پیش‌فرض `0` |

### `velocity`

| فیلد | نوع | توضیحات |
|---|---|---|
| `x` | `double` | الزامی; پیش‌فرض `0` |
| `y` | `double` | الزامی; پیش‌فرض `0` |

### `collider`

| فیلد | نوع | توضیحات |
|---|---|---|
| `radius` | `double` | الزامی; 0 تا ∞ |
| `blocksLight` | `bool` | پیش‌فرض `false` |
| `pushable` | `bool` | پیش‌فرض `true` |
| `collisionGroup` | `int` | پیش‌فرض `1` |
| `collisionMask` | `int` | پیش‌فرض `-1` |

### `aiState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `behaviorId` | `string` | الزامی |
| `memory` | `object` | may be null |

### `button`

| فیلد | نوع | توضیحات |
|---|---|---|
| `actionId` | `string` | الزامی |

### `buttonHitBox`

| فیلد | نوع | توضیحات |
|---|---|---|
| `width` | `double` | الزامی; 0 تا ∞ |
| `height` | `double` | الزامی; 0 تا ∞ |

### `roomExit`

| فیلد | نوع | توضیحات |
|---|---|---|
| `targetSceneId` | `string` | الزامی |
| `spawnPoint` | `string` | الزامی |

### `tileMap`

| فیلد | نوع | توضیحات |
|---|---|---|
| `cols` | `int` | الزامی; 1 تا ∞ |
| `rows` | `int` | الزامی; 1 تا ∞ |
| `tileWidth` | `double` | الزامی; 0 تا ∞ |
| `tileHeight` | `double` | الزامی; 0 تا ∞ |
| `tiles` | `list` | الزامی |
| `solidTileIds` | `list` |  |
| `oneWayTileIds` | `list` |  |
| `slopeUpRightTileIds` | `list` |  |
| `slopeUpLeftTileIds` | `list` |  |
| `ladderTileIds` | `list` |  |
| `conveyorSpeedByTileId` | `object` | map values `double` |
| `frictionByTileId` | `object` | map values `double` |
| `atlasId` | `string` | may be null |
| `regionByTileId` | `object` | map values `string` |
| `zIndex` | `int` | پیش‌فرض `0` |
| `backgroundTiles` | `list` | may be null |
| `foregroundTiles` | `list` | may be null |
| `tileAnimations` | `object` | may be null; map values `list` |
| `tileAnimationFps` | `double` | 0 تا ∞; پیش‌فرض `6` |
| `collisionGroups` | `object` | may be null; map values `int` |

### `particle`

| فیلد | نوع | توضیحات |
|---|---|---|
| `age` | `double` | 0 تا ∞ |
| `lifetime` | `double` | الزامی; 0 تا ∞ |
| `startScale` | `double` | 0 تا ∞ |
| `endScale` | `double` | 0 تا ∞ |
| `startAlpha` | `double` | 0 تا 1 |
| `endAlpha` | `double` | 0 تا 1 |
| `colorArgb` | `int` |  |
| `zIndex` | `int` |  |
| `followEmitter` | `bool` |  |
| `emitterEntityId` | `int` | may be null |

### `particleEmitter`

| فیلد | نوع | توضیحات |
|---|---|---|
| `rate` | `double` | 0 تا ∞ |
| `burstCount` | `int` | 0 تا ∞ |
| `speedMin` | `double` | 0 تا ∞ |
| `speedMax` | `double` | 0 تا ∞ |
| `angleMin` | `double` |  |
| `angleMax` | `double` |  |
| `lifetimeMin` | `double` | 0 تا ∞ |
| `lifetimeMax` | `double` | 0 تا ∞ |
| `startScale` | `double` | 0 تا ∞ |
| `endScale` | `double` | 0 تا ∞ |
| `startAlpha` | `double` | 0 تا 1 |
| `endAlpha` | `double` | 0 تا 1 |
| `colorArgb` | `int` |  |
| `zIndex` | `int` |  |
| `emissionShape` | `enumeration` | یکی از `point`, `circle`, `rect`, `edge`; پیش‌فرض `point` |
| `emissionRadius` | `double` | 0 تا ∞ |
| `emissionHalfWidth` | `double` | 0 تا ∞ |
| `emissionHalfHeight` | `double` | 0 تا ∞ |
| `edgeStartX` | `double` |  |
| `edgeStartY` | `double` |  |
| `edgeEndX` | `double` |  |
| `edgeEndY` | `double` |  |
| `followEmitter` | `bool` |  |
| `accumulator` | `double` | 0 تا ∞ |

### `tween`

| فیلد | نوع | توضیحات |
|---|---|---|
| `from` | `double` | الزامی |
| `to` | `double` | الزامی |
| `duration` | `double` | الزامی; 0 تا ∞ |
| `elapsed` | `double` | 0 تا ∞ |
| `loop` | `bool` |  |
| `pingPong` | `bool` |  |
| `easing` | `enumeration` | یکی از `linear`, `easeInQuad`, `easeOutQuad`, `easeInOutQuad`; پیش‌فرض `linear` |
| `reversed` | `bool` |  |

### `triggerZone`

| فیلد | نوع | توضیحات |
|---|---|---|
| `triggerId` | `string` | الزامی |
| `data` | `object` | may be null |

### `pushable`

| فیلد | نوع | توضیحات |
|---|---|---|
| `pushSpeed` | `double` | 0 تا ∞ |

### `dialogueGraph`

| فیلد | نوع | توضیحات |
|---|---|---|
| `nodes` | `object` | الزامی; map values `object` |
| `startNodeId` | `string` | الزامی |
| `metadata` | `object` | may be null |

### `gameState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `data` | `object` |  |
| `migrationVersion` | `int` | 1 تا ∞; پیش‌فرض `1` |

### `inventory`

| فیلد | نوع | توضیحات |
|---|---|---|
| `items` | `object` | map values `int` |

### `particleForces`

| فیلد | نوع | توضیحات |
|---|---|---|
| `radius` | `double` | 0 تا ∞; پیش‌فرض `100` |
| `strength` | `double` | پیش‌فرض `500` |
| `isWind` | `bool` | پیش‌فرض `false` |
| `windDirection` | `double` | پیش‌فرض `0` |
| `falloffExponent` | `double` | 0 تا ∞; پیش‌فرض `2` |

### `hearing`

| فیلد | نوع | توضیحات |
|---|---|---|
| `range` | `double` | الزامی; 0 تا ∞ |

### `soundEvent`

| فیلد | نوع | توضیحات |
|---|---|---|
| `x` | `double` | الزامی |
| `y` | `double` | الزامی |
| `loudness` | `double` | الزامی; 0 تا ∞ |
| `tag` | `string` | may be null |
| `data` | `object` | may be null |

### `team`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |

### `actionPoints`

| فیلد | نوع | توضیحات |
|---|---|---|
| `max` | `int` | الزامی; 0 تا ∞ |
| `current` | `int` | 0 تا ∞ |

### `turnState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `order` | `list` | الزامی |
| `activeIndex` | `int` | 0 تا ∞ |
| `round` | `int` | 1 تا ∞ |
| `eliminated` | `list` |  |
| `winner` | `string` | may be null |

### `gridPosition`

| فیلد | نوع | توضیحات |
|---|---|---|
| `col` | `int` | الزامی |
| `row` | `int` | الزامی |

### `gridFootprint`

| فیلد | نوع | توضیحات |
|---|---|---|
| `size` | `int` | 1 تا ∞ |

### `orderQueue`

| فیلد | نوع | توضیحات |
|---|---|---|
| `orders` | `list` | items use `type` variants: `move`: `col` (int, الزامی), `row` (int, الزامی); `attack`: `target` (int, الزامی, min 0); `defend`; `overwatch` |

### `selected`

نشانگر (Marker): صرفاً وجود دارد یا ندارد، بدون فیلد.

### `countdownTimer`

| فیلد | نوع | توضیحات |
|---|---|---|
| `name` | `string` | الزامی |
| `remaining` | `double` | الزامی; 0 تا ∞ |
| `interval` | `double` | may be null; 0 تا ∞ |

### `tags`

| فیلد | نوع | توضیحات |
|---|---|---|
| `tags` | `list` | الزامی |

### `prefabRef`

| فیلد | نوع | توضیحات |
|---|---|---|
| `name` | `string` | الزامی |

### `name`

| فیلد | نوع | توضیحات |
|---|---|---|
| `value` | `string` | الزامی |

### `parent`

| فیلد | نوع | توضیحات |
|---|---|---|
| `entity` | `int` | الزامی; 0 تا ∞ |

### `unitStats`

| فیلد | نوع | توضیحات |
|---|---|---|
| `maxHp` | `int` | الزامی; 1 تا ∞ |
| `hp` | `int` | 0 تا ∞ |
| `attack` | `int` | 0 تا ∞; پیش‌فرض `1` |
| `defense` | `int` | 0 تا ∞; پیش‌فرض `0` |

### `vision`

| فیلد | نوع | توضیحات |
|---|---|---|
| `range` | `int` | الزامی; 0 تا ∞ |

### `fogOfWar`

| فیلد | نوع | توضیحات |
|---|---|---|
| `cols` | `int` | الزامی; 1 تا ∞ |
| `rows` | `int` | الزامی; 1 تا ∞ |
| `visible` | `object` | map values `list` |
| `explored` | `object` | map values `list` |

### `attackProfile`

| فیلد | نوع | توضیحات |
|---|---|---|
| `range` | `int` | 1 تا ∞; پیش‌فرض `1` |
| `cost` | `int` | 0 تا ∞; پیش‌فرض `1` |

### `statusEffects`

| فیلد | نوع | توضیحات |
|---|---|---|
| `effects` | `list` |  |

### `objective`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `col` | `int` | الزامی |
| `row` | `int` | الزامی |
| `owner` | `string` | may be null |

### `objectiveRules`

| فیلد | نوع | توضیحات |
|---|---|---|
| `holdTurnsToWin` | `int` | الزامی; 1 تا ∞ |
| `holds` | `object` | map values `int` |

### `realtimeStats`

| فیلد | نوع | توضیحات |
|---|---|---|
| `speed` | `double` | 0 تا ∞; پیش‌فرض `2` |
| `attackInterval` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `moveProgress` | `double` | 0 تا ∞ |
| `cooldown` | `double` | 0 تا ∞ |

### `vip`

نشانگر (Marker): صرفاً وجود دارد یا ندارد، بدون فیلد.

### `flag`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `homeTeam` | `string` | الزامی |
| `homeCol` | `int` | الزامی |
| `homeRow` | `int` | الزامی |
| `col` | `int` |  |
| `row` | `int` |  |
| `carrier` | `int` | may be null |

### `deliveryZone`

| فیلد | نوع | توضیحات |
|---|---|---|
| `team` | `string` | الزامی |
| `col` | `int` | الزامی |
| `row` | `int` | الزامی |

### `flagRules`

| فیلد | نوع | توضیحات |
|---|---|---|
| `capturesToWin` | `int` | الزامی; 1 تا ∞ |
| `captures` | `object` | map values `int` |

### `treasury`

| فیلد | نوع | توضیحات |
|---|---|---|
| `team` | `string` | الزامی |
| `amounts` | `object` | map values `int` |
| `incomePerSecond` | `object` | map values `double` |
| `carry` | `object` | map values `double` |

### `producer`

| فیلد | نوع | توضیحات |
|---|---|---|
| `cost` | `object` | map values `int` |
| `seconds` | `double` | الزامی; 0 تا ∞ |
| `template` | `object` | map values `object` |
| `queued` | `int` | 0 تا ∞ |
| `progress` | `double` | 0 تا ∞ |
| `paid` | `bool` |  |
| `requires` | `list` |  |

### `resourceNode`

| فیلد | نوع | توضیحات |
|---|---|---|
| `resource` | `string` | الزامی |
| `amount` | `int` | الزامی; 0 تا ∞ |

### `depot`

| فیلد | نوع | توضیحات |
|---|---|---|
| `accepts` | `list` |  |

### `gatherer`

| فیلد | نوع | توضیحات |
|---|---|---|
| `capacity` | `int` | 1 تا ∞ |
| `secondsPerUnit` | `double` | 0 تا ∞ |
| `node` | `int` | may be null |
| `phase` | `enumeration` | یکی از `idle`, `toNode`, `harvesting`, `toDepot` |
| `carrying` | `string` | may be null |
| `carried` | `int` | 0 تا ∞ |
| `progress` | `double` | 0 تا ∞ |

### `construction`

| فیلد | نوع | توضیحات |
|---|---|---|
| `remaining` | `double` | الزامی; 0 تا ∞ |
| `needsBuilder` | `bool` |  |

### `builder`

| فیلد | نوع | توضیحات |
|---|---|---|
| `site` | `int` | may be null |

### `techState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `team` | `string` | الزامی |
| `researched` | `list` |  |

### `provides`

| فیلد | نوع | توضیحات |
|---|---|---|
| `tech` | `list` |  |

### `bigTreasury`

| فیلد | نوع | توضیحات |
|---|---|---|
| `amounts` | `object` | map values `string` |
| `incomePerSecond` | `object` | map values `string` |

### `spawner`

| فیلد | نوع | توضیحات |
|---|---|---|
| `prefab` | `string` | الزامی |
| `every` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `count` | `int` | 1 تا ∞; پیش‌فرض `1` |
| `maxAlive` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `total` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `delay` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `radius` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `active` | `bool` | پیش‌فرض `true` |
| `waves` | `list` |  |
| `elapsed` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `spawned` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `cycles` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `waveIndex` | `int` | 0 تا ∞; پیش‌فرض `0` |

### `spawnedBy`

| فیلد | نوع | توضیحات |
|---|---|---|
| `spawner` | `int` | الزامی |

### `joint`

| فیلد | نوع | توضیحات |
|---|---|---|
| `kind` | `enumeration` | یکی از `spring`, `rope`, `rod`; پیش‌فرض `spring` |
| `other` | `int` | may be null |
| `anchorX` | `double` | پیش‌فرض `0` |
| `anchorY` | `double` | پیش‌فرض `0` |
| `length` | `double` | 0 تا ∞; پیش‌فرض `50` |
| `stiffness` | `double` | 0 تا ∞; پیش‌فرض `40` |
| `damping` | `double` | 0 تا ∞; پیش‌فرض `4` |
| `breakDistance` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `conveyorZone`

| فیلد | نوع | توضیحات |
|---|---|---|
| `width` | `double` | 0 تا ∞; پیش‌فرض `64` |
| `height` | `double` | 0 تا ∞; پیش‌فرض `16` |
| `speedX` | `double` | پیش‌فرض `60` |
| `speedY` | `double` | پیش‌فرض `0` |

### `teleporter`

| فیلد | نوع | توضیحات |
|---|---|---|
| `width` | `double` | 0 تا ∞; پیش‌فرض `32` |
| `height` | `double` | 0 تا ∞; پیش‌فرض `32` |
| `targetX` | `double` | پیش‌فرض `0` |
| `targetY` | `double` | پیش‌فرض `0` |
| `targetEntity` | `int` | may be null |
| `cooldown` | `double` | 0 تا ∞; پیش‌فرض `0.5` |

## رندرینگ و پوسته {#renderer-and-shell}

داده‌های رندرینگ و ورودی. ثبت‌شده توسط `registerFlutterComponents` (به‌طور خودکار توسط `GameRunner` فراخوانی می‌شود).

### `sprite`

| فیلد | نوع | توضیحات |
|---|---|---|
| `atlasId` | `string` | الزامی |
| `region` | `string` | الزامی |
| `rotation` | `double` | پیش‌فرض `0` |
| `scaleX` | `double` | پیش‌فرض `1` |
| `scaleY` | `double` | پیش‌فرض `1` |
| `screenSpace` | `bool` | پیش‌فرض `false` |
| `offsetX` | `double` | پیش‌فرض `0` |
| `offsetY` | `double` | پیش‌فرض `0` |
| `clipTop` | `double` | پیش‌فرض `0` |
| `clipBottom` | `double` | پیش‌فرض `1` |
| `zIndex` | `int` | پیش‌فرض `0` |
| `normalAtlasId` | `string` | may be null |
| `tintArgb` | `int` | may be null |

### `hitFlash`

| فیلد | نوع | توضیحات |
|---|---|---|
| `remaining` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `tintArgb` | `int` | پیش‌فرض `4294914867` |

### `animationState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `clip` | `object` | الزامی |
| `frameIndex` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `elapsed` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `playing` | `bool` | پیش‌فرض `true` |
| `crossfadeSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `spriteStates`

| فیلد | نوع | توضیحات |
|---|---|---|
| `clips` | `object` | الزامی; map values `object` |
| `current` | `string` | پیش‌فرض `idle` |
| `restState` | `string` | پیش‌فرض `idle` |
| `holdStates` | `list` |  |

### `oneShotFx`

نشانگر (Marker): صرفاً وجود دارد یا ندارد، بدون فیلد.

### `inputState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `pressed` | `list` |  |
| `axes` | `object` | map values `double` |

### `parallaxLayer`

| فیلد | نوع | توضیحات |
|---|---|---|
| `atlasId` | `string` | الزامی |
| `region` | `string` | الزامی |
| `scrollFactorX` | `double` | پیش‌فرض `0.5` |
| `scrollFactorY` | `double` | پیش‌فرض `0` |
| `tileX` | `bool` | پیش‌فرض `true` |
| `tileY` | `bool` | پیش‌فرض `false` |
| `fitHeight` | `bool` | پیش‌فرض `false` |
| `zIndex` | `int` | پیش‌فرض `0` |

### `text`

| فیلد | نوع | توضیحات |
|---|---|---|
| `text` | `string` | الزامی |
| `fontSize` | `double` | 1 تا ∞; پیش‌فرض `16` |
| `colorArgb` | `int` | پیش‌فرض `4294967295` |
| `align` | `enumeration` | یکی از `left`, `center`, `right`; پیش‌فرض `center` |
| `screenSpace` | `bool` | پیش‌فرض `false` |
| `zIndex` | `int` | پیش‌فرض `0` |
| `maxWidth` | `double` | may be null; 0 تا ∞ |
| `textScale` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `alpha` | `double` | 0 تا 1; پیش‌فرض `1` |
| `rtl` | `bool` | may be null |
| `fontFamily` | `string` | may be null |
| `shadowArgb` | `int` | may be null |

### `hudBar`

| فیلد | نوع | توضیحات |
|---|---|---|
| `value` | `double` | الزامی; 0 تا ∞ |
| `maxValue` | `double` | الزامی; 0 تا ∞ |
| `width` | `double` | 0 تا ∞; پیش‌فرض `100` |
| `height` | `double` | 0 تا ∞; پیش‌فرض `12` |
| `fillColorArgb` | `int` | پیش‌فرض `4283300428` |
| `backgroundColorArgb` | `int` | پیش‌فرض `2147483648` |
| `screenSpace` | `bool` | پیش‌فرض `true` |
| `zIndex` | `int` | پیش‌فرض `0` |

### `shape`

| فیلد | نوع | توضیحات |
|---|---|---|
| `kind` | `enumeration` | یکی از `circle`, `roundedRect`, `ring`; پیش‌فرض `circle` |
| `width` | `double` | 0 تا ∞; پیش‌فرض `40` |
| `height` | `double` | 0 تا ∞; پیش‌فرض `40` |
| `cornerRadius` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `strokeWidth` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `colorArgb` | `int` | پیش‌فرض `4294967295` |
| `dashLength` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `gapLength` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `screenSpace` | `bool` | پیش‌فرض `false` |
| `alpha` | `double` | 0 تا 1; پیش‌فرض `1` |
| `zIndex` | `int` | پیش‌فرض `0` |

### `nineSliceSprite`

| فیلد | نوع | توضیحات |
|---|---|---|
| `atlasId` | `string` | الزامی |
| `region` | `string` | الزامی |
| `width` | `double` | الزامی; 0 تا ∞ |
| `height` | `double` | الزامی; 0 تا ∞ |
| `insetLeft` | `double` | الزامی; 0 تا ∞ |
| `insetTop` | `double` | الزامی; 0 تا ∞ |
| `insetRight` | `double` | الزامی; 0 تا ∞ |
| `insetBottom` | `double` | الزامی; 0 تا ∞ |
| `zIndex` | `int` | پیش‌فرض `0` |

### `animationTransition`

| فیلد | نوع | توضیحات |
|---|---|---|
| `atlasId` | `string` | الزامی |
| `region` | `string` | الزامی |
| `scaleX` | `double` | پیش‌فرض `1` |
| `scaleY` | `double` | پیش‌فرض `1` |
| `rotation` | `double` | پیش‌فرض `0` |
| `zIndex` | `int` | پیش‌فرض `0` |
| `remainingSeconds` | `double` | الزامی; 0 تا ∞ |
| `totalSeconds` | `double` | الزامی; 0 تا ∞ |

### `light2d`

| فیلد | نوع | توضیحات |
|---|---|---|
| `radius` | `double` | 0 تا ∞; پیش‌فرض `100` |
| `intensity` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `colorArgb` | `int` | پیش‌فرض `16777215` |
| `coneAngle` | `double` | may be null; 0 تا ∞ |
| `coneDirection` | `double` | پیش‌فرض `0` |
| `castsShadows` | `bool` | پیش‌فرض `false` |
| `blockOneWayPlatforms` | `bool` | پیش‌فرض `false` |
| `flickerSpeed` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `flickerAmount` | `double` | 0 تا ∞; پیش‌فرض `0.3` |
| `flickerAffectsRadius` | `bool` | پیش‌فرض `true` |
| `baseIntensity` | `double` | may be null; 0 تا ∞ |
| `baseRadius` | `double` | may be null; 0 تا ∞ |
| `flickerElapsed` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `shadowRayCount` | `int` | 1 تا ∞; پیش‌فرض `48` |
| `shadowSmoothingSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `shadowEdgeSoftness` | `double` | 0 تا ∞; پیش‌فرض `8` |
| `minZIndex` | `int` | may be null |
| `maxZIndex` | `int` | may be null |
| `cacheShadowGeometry` | `bool` | پیش‌فرض `false` |
| `overbrightIntensity` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `openAirFalloffScale` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `useGpuShadows` | `bool` | پیش‌فرض `false` |

### `backdropBlur`

| فیلد | نوع | توضیحات |
|---|---|---|
| `sigma` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `belowZIndex` | `int` | الزامی |

### `shaderEffect`

| فیلد | نوع | توضیحات |
|---|---|---|
| `kind` | `enumeration` | یکی از `portal`, `glow`, `shine`; پیش‌فرض `portal` |
| `width` | `double` | الزامی; 0 تا ∞ |
| `height` | `double` | الزامی; 0 تا ∞ |
| `zIndex` | `int` | پیش‌فرض `0` |
| `speed` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `images` | `list` |  |
| `blur` | `double` | 0 تا ∞; پیش‌فرض `0.03` |
| `detail` | `double` | 1 تا ∞; پیش‌فرض `30` |
| `rimGlow` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `saturation` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `border` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `intensity` | `double` | 0 تا ∞; پیش‌فرض `0.5` |
| `period` | `double` | 0 تا ∞; پیش‌فرض `5` |
| `rimArgb` | `int` | پیش‌فرض `4290068492` |
| `armArgb` | `int` | پیش‌فرض `4294952253` |
| `coreArgb` | `int` | پیش‌فرض `4294963640` |
| `params` | `list` |  |

### `screenTint`

| فیلد | نوع | توضیحات |
|---|---|---|
| `colorArgb` | `int` | الزامی |

### `staticTileMapCache`

| فیلد | نوع | توضیحات |
|---|---|---|
| `chunkSizeCells` | `int` | 1 تا 64; پیش‌فرض `8` |
| `revision` | `int` | 0 تا ∞; پیش‌فرض `0` |

### `clipShape`

| فیلد | نوع | توضیحات |
|---|---|---|
| `isCircle` | `bool` | پیش‌فرض `true` |
| `radius` | `double` | 0 تا ∞; پیش‌فرض `100` |
| `width` | `double` | 0 تا ∞; پیش‌فرض `200` |
| `height` | `double` | 0 تا ∞; پیش‌فرض `200` |
| `mode` | `enumeration` | یکی از `reveal`, `cutout`; پیش‌فرض `reveal` |
| `softness` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `playerOptions`

| فیلد | نوع | توضیحات |
|---|---|---|
| `masterVolume` | `double` | 0 تا 1 |
| `musicVolume` | `double` | 0 تا 1 |
| `sfxVolume` | `double` | 0 تا 1 |
| `controlScheme` | `string` |  |
| `keyboardBindings` | `object` | map values `int` |
| `gamepadBindings` | `object` | map values `int` |
| `touchBindings` | `object` | map values `string` |
| `textScale` | `double` | 0 تا ∞ |
| `highContrast` | `bool` |  |
| `colorblindMode` | `string` |  |
| `reduceMotion` | `bool` |  |
| `screenShakeIntensity` | `double` | 0 تا ∞ |
| `dialogueSpeed` | `double` | 0 تا ∞ |
| `locale` | `string` |  |
| `showFpsOverlay` | `bool` |  |
| `custom` | `object` |  |

### `sceneTransition`

| فیلد | نوع | توضیحات |
|---|---|---|
| `config` | `object` | الزامی |
| `covering` | `bool` |  |
| `progress` | `double` | 0 تا 1 |
| `isRunning` | `bool` |  |
| `isComplete` | `bool` |  |

### `selectionMarker`

| فیلد | نوع | توضیحات |
|---|---|---|
| `owner` | `int` | الزامی; 0 تا ∞ |

## گیم‌پلی · پلتفرمر {#gameplay-platformer}

داده‌های گیم‌پلی پلتفرمر. ثبت‌شده توسط `registerPlatformerComponents`.

### `gravity`

| فیلد | نوع | توضیحات |
|---|---|---|
| `scale` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `fallMultiplier` | `double` | 0 تا ∞; پیش‌فرض `1` |

### `platformBody`

| فیلد | نوع | توضیحات |
|---|---|---|
| `width` | `double` | الزامی; 0 تا ∞ |
| `height` | `double` | الزامی; 0 تا ∞ |
| `oneWay` | `bool` | پیش‌فرض `false` |

### `platformerController`

| فیلد | نوع | توضیحات |
|---|---|---|
| `grounded` | `bool` | پیش‌فرض `false` |
| `jumpSpeed` | `double` | 0 تا ∞; پیش‌فرض `300` |
| `jumpRequested` | `bool` |  |
| `coyoteTimeSeconds` | `double` | 0 تا ∞ |
| `jumpBufferSeconds` | `double` | 0 تا ∞ |
| `maxAirJumps` | `int` | 0 تا ∞ |
| `wallJumpPushSpeed` | `double` | 0 تا ∞ |
| `wallSlideMaxFallSpeed` | `double` | may be null; 0 تا ∞ |
| `dashSpeed` | `double` | 0 تا ∞ |
| `dashDurationSeconds` | `double` | 0 تا ∞ |
| `jumpCutMultiplier` | `double` | 0 تا ∞ |
| `timeSinceGrounded` | `double` | 0 تا ∞ |
| `timeSinceJumpPressed` | `double` | 0 تا ∞ |
| `airJumpsUsed` | `int` | 0 تا ∞ |
| `touchingWallLeft` | `bool` |  |
| `touchingWallRight` | `bool` |  |
| `dashRequested` | `bool` |  |
| `dashTimeRemaining` | `double` | 0 تا ∞ |
| `dashUsed` | `bool` |  |
| `jumpHeldLastTick` | `bool` |  |
| `hitstunSeconds` | `double` | 0 تا ∞ |
| `facingSign` | `double` |  |
| `climbSpeed` | `double` | 0 تا ∞ |
| `onLadder` | `bool` |  |
| `groundFriction` | `double` | 0 تا ∞ |
| `ledgeGrabEnabled` | `bool` |  |
| `ledgeGrabbing` | `bool` |  |
| `ledgeMantleTargetX` | `double` |  |
| `ledgeMantleTargetY` | `double` |  |
| `inWater` | `bool` |  |

### `movementAnimationSet`

| فیلد | نوع | توضیحات |
|---|---|---|
| `idle` | `object` | الزامی |
| `walk` | `object` | الزامی |
| `jump` | `object` | may be null |
| `moveThreshold` | `double` | 0 تا ∞ |

### `jumpAnimationSet`

| فیلد | نوع | توضیحات |
|---|---|---|
| `start` | `object` | الزامی |
| `rising` | `object` | الزامی |
| `peak` | `object` | الزامی |
| `falling` | `object` | الزامی |
| `landing` | `object` | الزامی |
| `completed` | `object` | الزامی |
| `peakVelocityThreshold` | `double` | 0 تا ∞ |
| `startHoldSeconds` | `double` | 0 تا ∞ |
| `landingHoldSeconds` | `double` | 0 تا ∞ |
| `completedHoldSeconds` | `double` | 0 تا ∞ |
| `moveInterruptThreshold` | `double` | 0 تا ∞ |

### `jumpAnimationPhaseState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `elapsed` | `double` | 0 تا ∞ |

### `health`

| فیلد | نوع | توضیحات |
|---|---|---|
| `current` | `double` | الزامی; 0 تا ∞ |
| `max` | `double` | الزامی; 1 تا ∞ |
| `invincibleSeconds` | `double` | 0 تا ∞ |
| `isGuarding` | `bool` | پیش‌فرض `false` |
| `guardDamageReduction` | `double` | 0 تا 1; پیش‌فرض `1` |
| `stability` | `double` | 0 تا ∞ |
| `maxStability` | `double` | 0 تا ∞ |
| `guardBreakStunSeconds` | `double` | 0 تا ∞ |
| `guardBreakTimer` | `double` | 0 تا ∞ |
| `stabilityRegenPerSecond` | `double` | 0 تا ∞ |

### `checkpoint`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `activated` | `bool` | پیش‌فرض `false` |

### `lastCheckpoint`

| فیلد | نوع | توضیحات |
|---|---|---|
| `x` | `double` | الزامی |
| `y` | `double` | الزامی |

### `projectile`

| فیلد | نوع | توضیحات |
|---|---|---|
| `damage` | `double` | الزامی; 0 تا ∞ |
| `lifetimeSeconds` | `double` | 0 تا ∞ |
| `elapsed` | `double` | 0 تا ∞ |
| `owner` | `int` | may be null |

### `healthHudLink`

| فیلد | نوع | توضیحات |
|---|---|---|
| `source` | `int` | الزامی |

### `waterZone`

| فیلد | نوع | توضیحات |
|---|---|---|
| `width` | `double` | الزامی; 0 تا ∞ |
| `height` | `double` | الزامی; 0 تا ∞ |
| `maxFallSpeed` | `double` | 0 تا ∞ |
| `swimUpSpeed` | `double` | 0 تا ∞ |

### `weapon`

| فیلد | نوع | توضیحات |
|---|---|---|
| `kind` | `enumeration` | یکی از `melee`, `ranged`; پیش‌فرض `melee` |
| `damage` | `double` | 0 تا ∞ |
| `cooldownSeconds` | `double` | 0 تا ∞ |
| `cooldownRemaining` | `double` | 0 تا ∞ |
| `meleeRange` | `double` | 0 تا ∞ |
| `meleeRadius` | `double` | 0 تا ∞ |
| `meleeDurationSeconds` | `double` | 0 تا ∞ |
| `meleeHitboxFromAnimation` | `bool` | پیش‌فرض `false` |
| `projectileSpeed` | `double` | 0 تا ∞ |
| `projectileRadius` | `double` | 0 تا ∞ |
| `projectileLifetimeSeconds` | `double` | 0 تا ∞ |
| `comboCount` | `int` | 0 تا ∞ |
| `comboWindowSeconds` | `double` | 0 تا ∞ |
| `comboTimer` | `double` | 0 تا ∞ |
| `currentComboStep` | `int` | 0 تا ∞ |
| `comboDamageMultipliers` | `list` | may be null |
| `comboCooldowns` | `list` | may be null |
| `comboMeleeRanges` | `list` | may be null |
| `comboMeleeRadii` | `list` | may be null |
| `comboMeleeDurations` | `list` | may be null |
| `atlasId` | `string` | may be null |
| `spriteRegion` | `string` | may be null |

### `enemyCombat`

| فیلد | نوع | توضیحات |
|---|---|---|
| `state` | `enumeration` | یکی از `idle`, `patrol`, `alert`, `approach`, `telegraph`, `attack`, `recovery`, `reposition`, `stagger`, `guard`, `retreat` |
| `stateTimer` | `double` | 0 تا ∞ |
| `target` | `int` | may be null |
| `detectionRange` | `double` | 0 تا ∞ |
| `engageRange` | `double` | 0 تا ∞ |
| `attackRange` | `double` | 0 تا ∞ |
| `telegraphDuration` | `double` | 0 تا ∞ |
| `attackDuration` | `double` | 0 تا ∞ |
| `recoveryDuration` | `double` | 0 تا ∞ |
| `repositionDuration` | `double` | 0 تا ∞ |
| `staggerDuration` | `double` | 0 تا ∞ |
| `guardDuration` | `double` | 0 تا ∞ |
| `retreatHealthFraction` | `double` | 0 تا 1 |
| `approachSpeed` | `double` | 0 تا ∞ |
| `repositionSpeed` | `double` | 0 تا ∞ |
| `retreatSpeed` | `double` | 0 تا ∞ |
| `patrolSpeed` | `double` | 0 تا ∞ |
| `patrolMinX` | `double` | may be null |
| `patrolMaxX` | `double` | may be null |

### `parry`

| فیلد | نوع | توضیحات |
|---|---|---|
| `parryTimer` | `double` | 0 تا ∞ |
| `parryCooldownTimer` | `double` | 0 تا ∞ |
| `parryWindowSeconds` | `double` | 0 تا ∞ |
| `parryStunSeconds` | `double` | 0 تا ∞ |
| `parryCooldownSeconds` | `double` | 0 تا ∞ |

## گیم‌پلی · Idle و نبرد موجی {#gameplay-idle}

داده‌های بازی‌های Idle و نبرد موجی. ثبت‌شده توسط `registerIdleComponents` و `registerWaveCombatComponents`.

### `generator`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `owned` | `int` | 0 تا ∞ |
| `maxOwned` | `int` | may be null; 1 تا ∞ |
| `costResource` | `string` |  |
| `cost` | `object` | الزامی; `type` variants: `geometric`: `base` (string, الزامی), `growth` (double, الزامی, min 1); `linear`: `base` (string, الزامی), `step` (string, الزامی); `table`: `prices` (list, الزامی, items string, min items 1), `tailGrowth` (double, may be null, min 1, پیش‌فرض 1) |
| `output` | `object` | map values `string` |
| `requires` | `list` |  |
| `milestones` | `list` |  |

### `upgrade`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `cost` | `object` | map values `string` |
| `target` | `string` |  |
| `multiplier` | `string` |  |
| `bonusPerOwned` | `string` | may be null |
| `synergyOf` | `string` | may be null |
| `purchased` | `bool` |  |
| `requires` | `list` |  |

### `idleModifiers`

| فیلد | نوع | توضیحات |
|---|---|---|
| `additive` | `object` | map values `string` |
| `multiplicative` | `object` | map values `string` |

### `idleStats`

| فیلد | نوع | توضیحات |
|---|---|---|
| `runEarned` | `object` | map values `string` |
| `lifetimeEarned` | `object` | map values `string` |
| `prestigeCount` | `int` | 0 تا ∞ |
| `taps` | `int` | 0 تا ∞ |
| `secondsPlayed` | `double` | 0 تا ∞ |
| `eventCounts` | `object` | map values `int` |

### `prestigeRule`

| فیلد | نوع | توضیحات |
|---|---|---|
| `currency` | `string` | الزامی |
| `basedOn` | `string` | الزامی |
| `divisor` | `string` |  |
| `exponent` | `double` | 0 تا ∞ |
| `bonusPerUnit` | `double` | 0 تا ∞ |
| `startingAmounts` | `object` | map values `string` |
| `keepUpgrades` | `bool` |  |
| `keepGenerators` | `list` |  |
| `id` | `string` |  |
| `resetsCurrencies` | `list` |  |

### `achievement`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `stat` | `string` | الزامی |
| `atLeast` | `string` | الزامی |
| `reward` | `string` |  |
| `unlocked` | `bool` |  |

### `researchNode`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `cost` | `object` | map values `string` |
| `requires` | `list` |  |
| `unlocks` | `list` |  |
| `purchased` | `bool` |  |

### `timeWarpOffer`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `seconds` | `int` | الزامی; 1 تا ∞ |
| `cost` | `object` | map values `string` |

### `seasonPass`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `name` | `string` | may be null |
| `nameKey` | `string` | may be null |
| `xpStat` | `string` | الزامی |
| `tiers` | `list` |  |
| `claimed` | `int` | 0 تا ∞ |

### `boost`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `multiplier` | `string` | الزامی |
| `remaining` | `double` | الزامی; 0 تا ∞ |

### `goldenEvents`

| فیلد | نوع | توضیحات |
|---|---|---|
| `meanInterval` | `double` | الزامی; 1 تا ∞ |
| `lifetime` | `double` | الزامی; 0 تا ∞ |
| `rewards` | `list` | الزامی |
| `countdown` | `double` |  |
| `offered` | `int` | may be null; 0 تا ∞ |
| `offerRemaining` | `double` | 0 تا ∞ |

### `autoBuyer`

| فیلد | نوع | توضیحات |
|---|---|---|
| `enabled` | `bool` |  |
| `intervalSeconds` | `double` | 0.01 تا ∞ |
| `mainResource` | `string` |  |
| `maxPerRun` | `int` | 1 تا ∞ |
| `elapsed` | `double` | 0 تا ∞ |

### `challenge`

| فیلد | نوع | توضیحات |
|---|---|---|
| `id` | `string` | الزامی |
| `name` | `string` | may be null |
| `rules` | `list` |  |
| `goalStat` | `string` | الزامی |
| `goalAtLeast` | `string` | الزامی |
| `reward` | `string` |  |
| `active` | `bool` |  |
| `completed` | `bool` |  |

### `combatRole`

| فیلد | نوع | توضیحات |
|---|---|---|
| `side` | `enumeration` | الزامی; یکی از `hero`, `enemy` |

### `enemyPowers`

| فیلد | نوع | توضیحات |
|---|---|---|
| `rageBelowHp` | `double` | 0 تا 1; پیش‌فرض `0` |
| `rageAttackSpeed` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `rageAttack` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `dodge` | `double` | 0 تا 1; پیش‌فرض `0` |
| `firstStrike` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `firstStrikeUsed` | `bool` | پیش‌فرض `false` |
| `bleedFraction` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `bleedSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `poisonFraction` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `poisonSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `poisonMaxStacks` | `int` | 1 تا ∞; پیش‌فرض `1` |
| `stunChance` | `double` | 0 تا 1; پیش‌فرض `0` |
| `stunSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `volleyEvery` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `volleyArrows` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `volleyDamage` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `attacksMade` | `int` | 0 تا ∞; پیش‌فرض `0` |

### `combatStats`

| فیلد | نوع | توضیحات |
|---|---|---|
| `maxHp` | `double` | الزامی; 0 تا ∞ |
| `attack` | `double` | الزامی; 0 تا ∞ |
| `attackSpeed` | `double` | الزامی; 0 تا ∞ |
| `armor` | `double` | الزامی; 0 تا ∞ |
| `cooldown` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `critChance` | `double` | 0 تا 1; پیش‌فرض `0` |
| `critMultiplier` | `double` | 0 تا ∞; پیش‌فرض `1.5` |

### `conditions`

| فیلد | نوع | توضیحات |
|---|---|---|
| `active` | `list` |  |

### `hitRecoil`

| فیلد | نوع | توضیحات |
|---|---|---|
| `direction` | `double` | الزامی; -1 تا 1 |
| `amplitude` | `double` | الزامی; 0 تا ∞ |
| `life` | `double` | الزامی; 0 تا ∞ |
| `age` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `screenFlash`

| فیلد | نوع | توضیحات |
|---|---|---|
| `rgb` | `int` | الزامی; 0 تا 16777215 |
| `peak` | `double` | الزامی; 0 تا 1 |
| `life` | `double` | الزامی; 0 تا ∞ |
| `age` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `windupTint`

| فیلد | نوع | توضیحات |
|---|---|---|
| `remaining` | `double` | الزامی; 0 تا ∞ |
| `tintArgb` | `int` | الزامی |

### `damageNumber`

| فیلد | نوع | توضیحات |
|---|---|---|
| `life` | `double` | الزامی; 0 تا ∞ |
| `riseSpeed` | `double` | الزامی |
| `colorArgb` | `int` | الزامی |
| `popScale` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `popSeconds` | `double` | 0 تا ∞; پیش‌فرض `0.15` |
| `driftX` | `double` | پیش‌فرض `0` |
| `age` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `factoryTrackNode`

| فیلد | نوع | توضیحات |
|---|---|---|
| `nodeId` | `string` | الزامی |
| `kind` | `enumeration` | الزامی; یکی از `spawn`، `belt`، `switch`، `splitter`، `station`، `reject` |
| `outgoingNodeIds` | `list` | الزامی |
| `travelSeconds` | `double` | 0 تا ∞; پیش‌فرض `0.5` |

### `factoryRouteSwitch`

| فیلد | نوع | توضیحات |
|---|---|---|
| `routeIndex` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `lockSeconds` | `double` | 0 تا ∞; پیش‌فرض `0.18` |
| `lockRemainingSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `factoryPart`

| فیلد | نوع | توضیحات |
|---|---|---|
| `partKind` | `string` | الزامی |
| `currentNodeId` | `string` | الزامی |
| `edgeProgressSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `speedMultiplier` | `double` | 0 تا ∞; پیش‌فرض `1` |
| `selectedNextNodeId` | `string` | ممکن است null باشد |

### `factoryPartSpawner`

| فیلد | نوع | توضیحات |
|---|---|---|
| `partKinds` | `list` | الزامی |
| `spawnNodeId` | `string` | الزامی |
| `intervalSeconds` | `double` | 0 تا ∞; پیش‌فرض `1.5` |
| `elapsedSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `nextPartIndex` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `active` | `bool` | پیش‌فرض `true` |

### `robotAssemblyStation`

| فیلد | نوع | توضیحات |
|---|---|---|
| `robotKind` | `string` | الزامی |
| `recipe` | `object` | الزامی; مقادیر نگاشت `int` |
| `inventory` | `object` | پیش‌فرض `{}`; مقادیر نگاشت `int` |
| `assemblySeconds` | `double` | 0 تا ∞; پیش‌فرض `0.75` |
| `assemblyProgressSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `scrapPerBot` | `int` | 0 تا ∞; پیش‌فرض `10` |
| `botsCompleted` | `int` | 0 تا ∞; پیش‌فرض `0` |

### `factoryWaveState`

| فیلد | نوع | توضیحات |
|---|---|---|
| `botQuota` | `int` | الزامی; 1 تا ∞ |
| `botsAssembled` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `efficiency` | `double` | 0 تا 100; پیش‌فرض `100` |
| `combo` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `scrap` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `ended` | `bool` | پیش‌فرض `false` |

### `factoryGlitch`

| فیلد | نوع | توضیحات |
|---|---|---|
| `kind` | `enumeration` | الزامی; یکی از `jammedRoller`، `sparkingWire`، `overheatedBot` |
| `remainingSeconds` | `double` | الزامی; 0 تا ∞ |
| `efficiencyDrainPerSecond` | `double` | 0 تا ∞; پیش‌فرض `0` |

### `factoryGlitchDirector`

| فیلد | نوع | توضیحات |
|---|---|---|
| `eligibleNodeIds` | `list` | الزامی |
| `maxConcurrent` | `int` | 0 تا ∞; پیش‌فرض `1` |
| `cooldownSeconds` | `double` | 0 تا ∞; پیش‌فرض `12` |
| `glitchDurationSeconds` | `double` | 0 تا ∞; پیش‌فرض `8` |
| `efficiencyDrainPerSecond` | `double` | 0 تا ∞; پیش‌فرض `2` |
| `elapsedSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `active` | `bool` | پیش‌فرض `true` |

### `factorySurgeDirector`

| فیلد | نوع | توضیحات |
|---|---|---|
| `intervalSeconds` | `double` | 0 تا ∞; پیش‌فرض `20` |
| `durationSeconds` | `double` | 0 تا ∞; پیش‌فرض `6` |
| `speedMultiplier` | `double` | 0 تا ∞; پیش‌فرض `1.5` |
| `scrapBonusPerBot` | `int` | 0 تا ∞; پیش‌فرض `5` |
| `secondsUntilSurge` | `double` | 0 تا ∞; پیش‌فرض `20` |
| `remainingSeconds` | `double` | 0 تا ∞; پیش‌فرض `0` |
| `active` | `bool` | پیش‌فرض `true` |

### `factoryUpgradeProgression`

| فیلد | نوع | توضیحات |
|---|---|---|
| `scrapBalance` | `int` | 0 تا ∞; پیش‌فرض `0` |
| `levels` | `object` | پیش‌فرض `{}`; مقادیر نگاشت `int` |

