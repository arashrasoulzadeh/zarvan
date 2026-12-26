import 'package:zarvan_core/zarvan_core.dart';
import '../physics/collision_system.dart';

/// Fired once per touch between [other] and a `TriggerZone`-tagged
/// entity ([zone]) — see `installTriggerZones`. [triggerId]/[data] are
/// copied straight from that `TriggerZone` at the moment of the touch.
class TriggerEvent {
  final String triggerId;
  final EntityId zone;
  final EntityId other;
  final Map<String, dynamic> data;

  TriggerEvent(this.triggerId, this.zone, this.other, this.data);
}

final _zoneSubscriptions = Expando<Subscription>();

/// Wires up every `TriggerZone` in [world]: whenever something collides
/// with one, emits `TriggerEvent`. Call once (e.g. from `Scene.populate`,
/// after `CollisionSystem` is registered) — same "subscribe once at
/// setup" shape as `onCollisionInvolving`/`onCollisionWithAny`, not a
/// per-tick `System`, since all this does is translate `CollisionEvent`
/// into a more specific event for zones.
///
/// A level author only ever has to attach a `TriggerZone` component and
/// give it an id — no custom Dart per zone the way a bespoke
/// `onCollisionInvolving` handler would otherwise need, the same
/// "menu is data, not code" shift `ButtonMenuScene` made for menus.
void installTriggerZones(World world) {
  if (_zoneSubscriptions[world]?.isActive ?? false) return;
  var lastTick = -2;
  var previous = <(int, int, int, int)>{};
  var current = <(int, int, int, int)>{};
  void signalOnEnter(int zone, int other, String name) {
    if (!world.hasVariableSignals) return;
    final tick = world.tick;
    if (tick != lastTick) {
      previous = tick == lastTick + 1 ? current : {};
      current = {};
      lastTick = tick;
    }
    final pair = (
      zone,
      world.generationOf(zone),
      other,
      world.generationOf(other),
    );
    if (current.add(pair) && !previous.contains(pair))
      world.signalVariables(name);
  }

  _zoneSubscriptions[world] = world.events.on<CollisionEvent>((event) {
    final zones = world.componentsOf<TriggerZone>();
    final zoneA = zones.get(event.a);
    if (zoneA != null) {
      world.events.emit(
        TriggerEvent(zoneA.triggerId, event.a, event.b, zoneA.data),
      );
      signalOnEnter(event.a, event.b, zoneA.triggerId);
    }
    final zoneB = zones.get(event.b);
    if (zoneB != null) {
      world.events.emit(
        TriggerEvent(zoneB.triggerId, event.b, event.a, zoneB.data),
      );
      signalOnEnter(event.b, event.a, zoneB.triggerId);
    }
  });
}
