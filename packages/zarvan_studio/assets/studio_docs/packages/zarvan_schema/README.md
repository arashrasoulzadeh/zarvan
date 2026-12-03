# zarvan_schema

Pure-Dart component schemas for the ZARVAN.

Each registered component (in `zarvan_core`, `zarvan_flutter`,
`zarvan_platformer`, and `zarvan_idle`) has a `ComponentSchema` here: its field
names, types,
ranges, enum options, defaults, and nested list/object shapes. The
`zarvan studio validate` CLI and the studio read these to check levels without
importing Flutter; the Studio inspector also uses the nested shapes for typed
controls inside structured values.

Recursive descriptors cover list members, fixed object properties, values in
dynamic-key maps, and discriminated object variants; list fields can also set
item-count bounds or require the same length as a sibling or the product of two
integer fields.
Core schemas use them for common collections such as tile
ids, inventory counts, team ids, fog-of-war cells, status effects, and resource
amounts. Idle schemas also cover string-encoded big-number maps and structured
milestone, reward, and season-pass entries. The `zarvan_idle` wave-combat
components now describe fighter roles and stats, enemy powers, active conditions,
hit feedback, and damage-number animation state. Schemas are added only where a
component defines the serialized shape. Idle generator cost curves expose the
`geometric`, `linear`, and `table` forms as discriminator-selected variants.

The schemas are data. Each one must match its component's `toJson` keys, and
the drift tests in the engine packages enforce that. See
`docs/adr/0001-hand-written-component-schemas.md` and
`docs/adr/0004-schemas-in-engine-schema.md`.
