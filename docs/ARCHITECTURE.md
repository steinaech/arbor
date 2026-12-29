# Architecture

Arbor is a Godot addon with three independent features, trees, grass and rocks, on two small
shared layers. Trees, grass and rocks don't know about each other.

```
trees (core/, nodes/, presets/)   grass/        rocks/
             |                      |  \        /  |
             |                      |   scatter/   |
             +--------- shared: core/arbor_noise, core/arbor_editor,
                        core/arbor_surface, shaders/arbor_wind_globals
```

## What each part offers

| Resource (data) | Node (what the user adds) | Built by |
|---|---|---|
| `ArborTree` | `ArborTree3D`: `bake()`, `export_for_instancing()` | `ArborGenerator`, `ArborMesher`, `ArborMaterials`, `ArborImpostor` |
| `ArborGrass`: `near_mesh()`, `far_mesh()`, `material()`, `set_trampling()` | `ArborGrass3D`: `regrow()`, `is_settled()` | `ArborGrassMesher` |
| `ArborRock`: `mesh(seed_offset)`, `collision_shape(seed_offset)`, `material()` | `ArborRock3D`, `ArborRockField3D`: `regrow()`, `is_settled()` | `ArborRockMesher` |
| `ArborPlacement`: `place(rect, cell, ground, origin)`, which returns `Placed`: `transforms` and `seeds` | used by both field nodes | |

`ArborWind` sets the global wind that the tree and grass shaders read: `arbor_wind_direction`,
`arbor_wind_strength` and `arbor_wind_drift`. `plugin.gd` registers their defaults.

## Scatter layer

- `ArborPlacement` decides where things land. Each cell has its own random seed, so the layout
  doesn't depend on the order cells are filled in. Each thing also gets its own seed, so editing
  the ground in one spot leaves the rest of the cell alone. Take any further random choice from
  that seed.
- `ArborGround` reads height, slope and texture from Terrain3D, or casts rays when there is
  none. Terrain3D is found by class name and is never a hard dependency. Rays pass through
  characters, rigid bodies and bodies in the `arbor_bodies` group.
- `ArborCells` keeps square cells filled around the camera, nearest first, within a time budget,
  and reuses cell nodes. A field node owns one and gives it two callbacks: make a cell, fill a
  cell. Cells are filled outside the scene tree, then added. It listens to Terrain3D's
  `maps_edited` and `region_map_changed` signals, and refills when the terrain is removed.

A new scattered feature needs a resource, a mesher and a node with those two callbacks.

## Caching and edits

Grass and rock resources own their meshes and material. Shape edits drop the meshes and emit
`changed`, which refills the fields using them. Colour and wind edits only update the material.

## Per-instance and per-vertex data

Each mesher's header comment lists what it writes and its shader reads. Grass tufts also carry
`INSTANCE_CUSTOM`: random, dry patch noise, and the distance at which the tuft is gone.

Rock levels of detail come from the engine (`ImporterMesh.generate_lods`).
