# Changelog

## 0.5.0

- **Impostors:** Export for Instancing adds a third level of detail, `TreeLOD2`: one card that turns to face the camera and shows the tree photographed from the nearest of 16 sides, with its own normals for lighting. `ArborImpostor.build()` makes one from any tree mesh. It needs a graphics card, so not headless.

## 0.4.0

- **Trampling:** `ArborGrass.set_trampling()` bends grass down where a map says so, such as under wheels. Every `ArborGrass3D` is in the `arbor_grass` group.

## 0.3.0

- **Grass:** `ArborGrass3D` fills the ground around the camera with wind-blown tufts from an `ArborGrass` resource. Presets: meadow, lawn, dry steppe, reeds.
- **Rocks:** `ArborRock` resources generate rocks with collision and automatic levels of detail. `ArborRock3D` places one, `ArborRockField3D` scatters many. Presets: boulder, river stone, slab, crag.
- **Placement:** `ArborPlacement` sets density, area, slope, height, clumping and terrain textures for both. Works on Terrain3D and on any ground with collision, and refills when a Terrain3D is sculpted or painted.
- Tree trunk bodies join the `arbor_bodies` group, so scattered things never land on them.
- The wind globals moved to `shaders/arbor_wind_globals.gdshaderinc`, shared by trees and grass.
- New shader global `arbor_wind_drift`, which moves gusts over the grass. The plugin adds it to Project Settings; reload the project once after updating.

## 0.2.0

- **Export for Instancing:** `ArborTree3D` saves a tree as a plain scene with numbered levels of detail, so Terrain3D or another instancer can paint forests.

## 0.1.0

- Procedural trees with wind, two-step level of detail, trunk collision and baking.
