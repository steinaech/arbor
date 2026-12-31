@tool
class_name ArborPlacement
extends Resource

## Where scattered things land: how many, in what area, on which slopes, heights and terrain
## textures, and how they are sized and turned. Grass and rock fields share it. The same
## seed always gives the same layout, cell by cell, whatever order cells are filled in.

const ANY_HEIGHT := Vector2(-10000.0, 10000.0)
## Clump noise between these values blends from bare to full.
const CLUMP_EDGE := Vector2(-0.15, 0.2)

@export var random_seed := 1:
	set(value):
		random_seed = value
		emit_changed()

## Things per square metre, before slope, height and clumping thin them out.
@export_range(0.0, 60.0, 0.0001, "or_greater", "exp") var density := 1.0:
	set(value):
		density = value
		emit_changed()

## Width (X) and depth (Z) covered, centred on the node. Zero covers all the ground there is.
@export var area_size := Vector2.ZERO:
	set(value):
		area_size = value.max(Vector2.ZERO)
		emit_changed()

@export_group("Clumping")
## How strongly things gather in patches, from 0 (even) to 1 (bare between patches).
@export_range(0.0, 1.0, 0.01) var clumping := 0.0:
	set(value):
		clumping = value
		emit_changed()

## Rough size of a patch.
@export_range(0.5, 500.0, 0.1, "exp", "suffix:m") var clump_size := 20.0:
	set(value):
		clump_size = value
		emit_changed()

@export_group("Ground")
## Steepest and gentlest ground used, in degrees. 0 is flat.
@export_range(0.0, 90.0, 0.5, "suffix:°") var min_slope := 0.0:
	set(value):
		min_slope = value
		emit_changed()

@export_range(0.0, 90.0, 0.5, "suffix:°") var max_slope := 35.0:
	set(value):
		max_slope = value
		emit_changed()

## Lowest (X) and highest (Y) ground used, in world height.
@export var height_range := ANY_HEIGHT:
	set(value):
		height_range = value
		emit_changed()

## Terrain3D texture numbers to use. Empty uses them all. Ignored on other ground.
@export var terrain_textures := PackedInt32Array():
	set(value):
		terrain_textures = value
		emit_changed()

## Physics layers that count as ground when the scene has no Terrain3D.
@export_flags_3d_physics var ground_layers := 1:
	set(value):
		ground_layers = value
		emit_changed()

@export_group("Size and direction")
## Smallest (X) and largest (Y) scale.
@export var scale_range := Vector2(0.8, 1.2):
	set(value):
		scale_range = value
		emit_changed()

## Above 1 makes small ones more common than large ones.
@export_range(0.2, 8.0, 0.01) var small_bias := 1.0:
	set(value):
		small_bias = value
		emit_changed()

## How much things tip to match the slope, from 0 (upright) to 1.
@export_range(0.0, 1.0, 0.01) var follow_slope := 0.5:
	set(value):
		follow_slope = value
		emit_changed()


var _clump_noise: FastNoiseLite
var _clump_noise_key := Vector2.ZERO


func _get_clump_noise() -> FastNoiseLite:
	if clumping <= 0.0:
		return null
	var key := Vector2(clump_size, float(random_seed))
	if _clump_noise == null or _clump_noise_key != key:
		_clump_noise_key = key
		_clump_noise = ArborNoise.fractal(1.0 / clump_size, 2, random_seed)
	return _clump_noise


## The part of the world covered, as x and z. Zero size means no limit.
func area_around(centre: Vector3) -> Rect2:
	return Rect2(Vector2(centre.x, centre.z) - area_size * 0.5, area_size)


## What landed in one rectangle of ground. The two lists match up by index.
class Placed extends RefCounted:
	var transforms: Array[Transform3D] = []
	## A random number for each thing, for choices such as its variant. It stays with the thing
	## when its neighbours come or go.
	var seeds := PackedInt64Array()


## Fills one rectangle of ground. Transforms are relative to origin. The rectangle is divided
## into equal slots with at most one thing each, so they spread evenly without lining up. Every slot
## makes all its random choices, used or not, so a change to the ground in one slot never moves
## the things in the others.
func place(rect: Rect2, cell: Vector2i, ground: ArborGround, origin: Vector3) -> Placed:
	var placed := Placed.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([random_seed, cell])
	var expected := density * rect.get_area()
	var slots_per_side := ceili(sqrt(expected))
	if slots_per_side == 0:
		return placed
	var slot_chance := expected / (slots_per_side * slots_per_side)
	var slot_size := rect.size / slots_per_side
	var lowest_up := cos(deg_to_rad(max_slope))
	var highest_up := cos(deg_to_rad(min_slope))
	var clumps := _get_clump_noise()
	for row in slots_per_side:
		for column in slots_per_side:
			var slot_roll := rng.randf()
			var x := rect.position.x + (column + rng.randf()) * slot_size.x
			var z := rect.position.y + (row + rng.randf()) * slot_size.y
			var clump_roll := rng.randf()
			var size_roll := rng.randf()
			var turn := rng.randf() * TAU
			var thing_seed := rng.randi()
			if slot_roll >= slot_chance:
				continue
			if clumps:
				var cover := smoothstep(CLUMP_EDGE.x, CLUMP_EDGE.y, clumps.get_noise_2d(x, z))
				if clump_roll > lerpf(1.0, cover, clumping):
					continue
			if not terrain_textures.is_empty():
				var tex := ground.texture_at(x, z)
				if tex != ArborGround.NO_TEXTURE and tex not in terrain_textures:
					continue
			if not ground.sample(x, z):
				continue
			var up := ground.normal
			if up.y < lowest_up or up.y > highest_up or ground.position.y < height_range.x or ground.position.y > height_range.y:
				continue
			var size := lerpf(scale_range.x, scale_range.y, pow(size_roll, small_bias))
			var turned := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
			var tipped := Basis(Quaternion(Vector3.UP, Vector3.UP.slerp(up, follow_slope).normalized()))
			placed.transforms.append(Transform3D(tipped * turned, ground.position - origin))
			placed.seeds.append(thing_seed)
	return placed
