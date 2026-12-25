@tool
class_name ArborRock
extends Resource

## A kind of rock: its size, how it is chipped, worn and layered, and its colours. The same
## resource with a different seed offset gives a different rock of the same kind. Everything
## showing the same rock and offset shares one mesh, collision shape and material.

const SHADER := preload("res://addons/arbor/rocks/arbor_rock.gdshader")
const GRAIN_TEXTURE_SIZE := 256
const GRAIN_FREQUENCY := 0.02
const GRAIN_OCTAVES := 5
const GRAIN_BUMP := 8.0

## Starting point for the random choices. Change it for another rock of the same kind.
@export var random_seed := 1:
	set(value):
		random_seed = value
		_shape_changed()

@export_group("Shape")
## Rough width, height and depth.
@export var size := Vector3(1.4, 1.0, 1.2):
	set(value):
		size = value
		_shape_changed()

## Random change to each side of the size, as a share of it.
@export_range(0.0, 0.9, 0.01) var size_variance := 0.2:
	set(value):
		size_variance = value
		_shape_changed()

## Flat faces chipped off the rock. 0 leaves it round.
@export_range(0, 40, 1) var facets := 14:
	set(value):
		facets = value
		_shape_changed()

## How deep the flat faces cut, from 0 (barely) to 1.
@export_range(0.0, 1.0, 0.01) var facet_depth := 0.7:
	set(value):
		facet_depth = value
		_shape_changed()

## Edges between faces, from 0 (worn round) to 1 (crisp).
@export_range(0.0, 1.0, 0.01) var sharpness := 0.8:
	set(value):
		sharpness = value
		_shape_changed()

## Height of lumps and dents, as a share of the size.
@export_range(0.0, 0.5, 0.005) var lumpiness := 0.05:
	set(value):
		lumpiness = value
		_shape_changed()

## Lumps across the rock: higher makes them smaller.
@export_range(0.2, 8.0, 0.01) var lump_scale := 1.8:
	set(value):
		lump_scale = value
		_shape_changed()

## Ledges from horizontal layers, as a share of the size. 0 is solid rock.
@export_range(0.0, 0.4, 0.005) var layering := 0.0:
	set(value):
		layering = value
		_shape_changed()

@export_range(2, 24, 1) var layers := 7:
	set(value):
		layers = value
		_shape_changed()

## Share of the height cut off flat underneath, so the rock sits on the ground.
@export_range(0.0, 0.8, 0.01) var flat_base := 0.25:
	set(value):
		flat_base = value
		_shape_changed()

## Mesh detail up close. The engine makes the simpler distant versions from it.
@export_range(2, 48, 1) var detail := 24:
	set(value):
		detail = value
		_shape_changed()

@export_group("Look")
@export var colour := Color(0.44, 0.42, 0.39):
	set(value):
		colour = value
		_update_material()

## Second colour that patches and whole rocks blend toward, for variety.
@export var colour_variant := Color(0.34, 0.33, 0.32):
	set(value):
		colour_variant = value
		_update_material()

@export var crevice_colour := Color(0.15, 0.14, 0.13):
	set(value):
		crevice_colour = value
		_update_material()

## Strength of the fine surface grain.
@export_range(0.0, 1.0, 0.01) var grain := 0.6:
	set(value):
		grain = value
		_update_material()

## Size of one grain texture repeat.
@export_range(0.1, 10.0, 0.01, "exp", "suffix:m") var grain_tile := 1.5:
	set(value):
		grain_tile = value
		_update_material()

@export_range(0.0, 1.0, 0.01) var roughness := 0.9:
	set(value):
		roughness = value
		_update_material()

@export_group("Cover")
## Moss, or snow, sand or dust in another colour: it settles on faces that point up.
@export var cover_colour := Color(0.2, 0.27, 0.09):
	set(value):
		cover_colour = value
		_update_material()

## How much of the rock is covered, from 0 (none) to 1.
@export_range(0.0, 1.0, 0.01) var cover := 0.25:
	set(value):
		cover = value
		_update_material()

static var _grain_noise: NoiseTexture2D
static var _grain_normal: NoiseTexture2D

var _meshes: Dictionary[int, ArrayMesh] = {}
var _collision_shapes: Dictionary[int, ConvexPolygonShape3D] = {}
var _material: ShaderMaterial


func mesh(seed_offset: int) -> ArrayMesh:
	if not _meshes.has(seed_offset):
		_meshes[seed_offset] = ArborRockMesher.build(self, seed_offset, material())
	return _meshes[seed_offset]


## A simplified convex hull of the rock.
func collision_shape(seed_offset: int) -> ConvexPolygonShape3D:
	if not _collision_shapes.has(seed_offset):
		_collision_shapes[seed_offset] = mesh(seed_offset).create_convex_shape(true, true)
	return _collision_shapes[seed_offset]


func material() -> ShaderMaterial:
	if _material == null:
		if _grain_noise == null:
			var noise := ArborNoise.fractal(GRAIN_FREQUENCY, GRAIN_OCTAVES)
			_grain_noise = ArborNoise.texture(noise, GRAIN_TEXTURE_SIZE)
			_grain_normal = ArborNoise.texture(noise, GRAIN_TEXTURE_SIZE, GRAIN_BUMP)
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter("grain_noise", _grain_noise)
		_material.set_shader_parameter("grain_normal", _grain_normal)
		_update_material()
	return _material


func _shape_changed() -> void:
	_meshes.clear()
	_collision_shapes.clear()
	emit_changed()


## Colours only touch the shared material, so editing them never rebuilds a mesh.
func _update_material() -> void:
	if _material == null:
		return
	for parameter in [&"colour", &"colour_variant", &"crevice_colour", &"grain", &"grain_tile", &"roughness", &"cover_colour", &"cover"]:
		_material.set_shader_parameter(parameter, get(parameter))
