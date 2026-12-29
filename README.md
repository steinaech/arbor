# Arbor: procedural trees, grass and rocks for Godot 4

Grow trees in the editor from a resource: a trunk, any number of branch levels and leaf cards,
with wind, a near/far level of detail, trunk collision and baking. Cover the ground with grass
and rocks, on [Terrain3D](https://github.com/TokisanGames/Terrain3D) or any ground with
collision. Pure GDScript and Godot shaders, no external tools.

## Install

The repository is the addon folder itself, and must live at `res://addons/arbor/`
(its scripts and shaders load from that path). Requires Godot 4.8 or later.

- As a git submodule: `git submodule add <repo url> addons/arbor`
- Or clone or copy it into your project's `addons/arbor/` folder.

## Quick start

1. Enable **Arbor** in Project Settings ▸ Plugins. It adds two shader globals
   (`arbor_wind_direction`, `arbor_wind_strength`); reload the project if trees show shader
   errors the first time.
2. Add an **ArborTree3D** node and set its **Tree** to one of `presets/*.tres`
   (broadleaf, conifer, birch, shrub).
3. Add one **ArborWind** node to the scene for moving wind and gusts.
4. Open `demo/arbor_demo.tscn` to see all four tree presets.
5. For grass, add an **ArborGrass3D** and set its **Grass** to one of `grass/presets/*.tres`.
6. For rocks, add an **ArborRockField3D** and set its **Rock** to one of `rocks/presets/*.tres`,
   or place a single **ArborRock3D** by hand.

## Building a species

An `ArborTree` resource describes a species. A brand-new one is a bare trunk: click the
resource in the Inspector and press **Add Branch Level** (Branches group) once per level,
then **Add Leaves** (Leaves group). Three levels make a full tree. The node warns while the
tree has no branches or leaves.

 Change **Random Seed** for another tree of the
same species, or set **Seed Offset** on a node to vary one tree without touching the resource.
Use **Make Unique** on a preset before editing it, or save a copy.

| Group | What it does |
|---|---|
| Trunk | Height, radius and taper, root flare, lean, bend and random kinks, mesh detail. |
| Branches | A list of `ArborBranchLevel`s. The first grows from the trunk, each next one from the level before. |
| Leaves | `ArborLeaves`: cards along the outermost levels, their size, angle and the drawn leaf shape. |
| Bark | Colours, ridge depth and texture repeat size. |
| Wind | How much this species bends, sways and flutters. |
| Level of detail | How much detail the far mesh keeps. |

**Branch level settings:**
- **Count and placement:** branches per parent; where along the parent they start and end; the spiral angle between them (137.5° spreads them evenly).
- **Size:** length as a share of the parent; a curve to shape length along the parent (falling toward the tip makes a cone, like a conifer); radius ratio and tip taper.
- **Direction:** angle from the parent, with an optional curve along the parent; total bend (positive lifts); gravity (positive droops, negative reaches for light); wobble.
- **Mesh:** segments along and sides around.

**Leaves** are textured cards. The texture is drawn procedurally: a twig with oval, lobed or
needle leaves. The shader tints it with the leaf colours. Card normals bend toward the outside
of the crown (**Crown Normals**), so the canopy shades as one soft shape.

## The ArborTree3D node

- Edits to the resource regrow every node using it. Colour and wind edits only update the
  shared materials; shape edits regrow the meshes.
- Nodes with the same tree and seed offset share one set of meshes and materials.
- **Level of detail:** the near mesh switches to the far mesh at **Far Mesh Distance**, fading
  over **Fade Distance**. The far mesh has fewer sides and rings, no finest twigs, and fewer
  but larger leaf cards. The tree hides at **Hide Distance** (0 never hides it).
- **Collision:** a cylinder around the trunk, on the chosen physics layers.
- **Bake:** saves the meshes to a `.res` file and loads them instead of growing the tree when
  the scene opens.
  - A tree saved as its own file bakes next to it (`<tree>_seed<N>.res`), shared by every node
    with that seed offset.
  - An embedded tree bakes next to the scene.
  - If the tree changes after baking, the node grows it live again and warns until you re-bake.
- Growth stops at 8,000 branches and 40,000 leaf cards so a runaway setting can't freeze the
  editor. The node warns when a tree hits either limit.

## Forests

One `ArborTree3D` per tree suits hand-placed trees. For a forest, paint them with an instancer
such as Terrain3D, which draws many copies in batches:

1. Set up an ArborTree3D with the species and seed offset you want, and press **Export for
   Instancing** (Forest export group). It saves `<tree>_seed<N>.scn` in **Export Folder**.
2. Repeat with a few seed offsets per species, so the forest doesn't look cloned.
3. In Terrain3D's asset dock, drop each scene on a mesh slot, set its LOD ranges, and paint.

- The scene holds the near mesh, the far mesh and an impostor card as `TreeLOD0`, `TreeLOD1` and
  `TreeLOD2`, with their materials. Show the card from about 100 m; it stays cheap past a kilometre.
  Wind works on painted trees, and each sways in its own time.
- It is a copy: export again after editing the tree, then reload the project so Terrain3D picks
  up the new meshes.
- Files are named after the tree resource, so two species files with the same name need
  different export folders.
- With **Trunk Collision** on, the scene also holds the trunk's collision shape. Terrain3D itself
  ignores it, so painted trees are solid only if your game reads the shapes and builds bodies.
  Turn it off for shrubs and anything else to pass through.

## Grass and rocks

`ArborGrass3D` and `ArborRockField3D` fill the ground around the camera, in the editor and in
the game. They use the scene's Terrain3D node if there is one, and refill as you sculpt or paint
it. On other ground they need collision on the placement's **Ground Layers**; press **Regrow**
after moving it. Characters and rigid bodies never count as ground.

Each field has an `ArborPlacement`:

| Setting | What it does |
|---|---|
| Density | Things per square metre. |
| Area Size | The rectangle covered, centred on the node. Zero covers all the ground. |
| Clumping, Clump Size | Gathers things into patches. |
| Min/Max Slope, Height Range | Which ground is used. |
| Terrain Textures | Terrain3D texture numbers to use, such as only the grass texture. |
| Scale Range, Small Bias | Sizes, and how much more common small ones are. |
| Follow Slope | 0 stands upright, 1 tips to match the ground. |

**Grass** (`ArborGrass`): tuft shape, colours, dry patches and wind. It thins out toward **View
Distance** instead of ending in a line. Presets: meadow, lawn, dry steppe, reeds. A lawn needs a
higher density than the default, around 30. To press grass flat, such as under wheels, call
`set_trampling()` with a map of the ground seen from above.

**Rocks** (`ArborRock`): size, flat facets, sharpness, lumps, ledges, colours, and a cover of
moss, snow or sand on top. Presets: boulder, river stone, slab, crag. **Variants** sets how many
different rocks a field mixes. Use one field per size: many stones with a short view distance,
few crags with a long one.

Rocks and their collision only exist within the field's **View Distance** of the camera. If
something far away must collide with them, give the placement an area size and set the view
distance to 0, which keeps the whole area filled.

## Wind

Trees and grass share the same wind.

The shaders read three global parameters: direction, strength and how far the wind has drifted.
`ArborWind` sets them every frame, with gusts and some swing in direction. Without an
`ArborWind`, trees and grass use the values in Project Settings ▸
Shader Globals, and an `ArborWind` that leaves the scene puts those back.

Each tree vertex carries its wind data:

| Channel | Meaning |
|---|---|
| UV2.x | Height up the tree (0 to 1), for the whole-tree bend. |
| UV2.y | Branch sway weight, in levels. |
| COLOR.r | Sway phase. A branch starts at its parent's phase, so the two never pull apart. |
| COLOR.g | Leaf flutter weight. |
| COLOR.b | Leaf colour variant. |

## Files

```
core/       resources (ArborTree, ArborBranchLevel, ArborLeaves, ArborTreeMeshes)
            generator, mesher, surface builder, leaf texture, shared materials
nodes/      ArborTree3D, ArborWind
shaders/    bark, leaf, shared wind include
presets/    broadleaf, conifer, birch, shrub
scatter/    placement, ground reading and camera-following cells, shared by grass and rocks
grass/      ArborGrass3D, its resource, mesher, shader and presets
rocks/      ArborRock3D, ArborRockField3D, their resource, mesher, shader and presets
docs/       architecture, changelog, tech debt
demo/       arbor_demo.tscn
```
