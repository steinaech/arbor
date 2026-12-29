@tool
class_name ArborGrass
extends Resource

## A kind of grass: the shape of one tuft, its colours and how it moves in the wind. Every
## field using the same resource shares its two meshes and its material.

const SHADER := preload("res://addons/arbor/grass/arbor_grass.gdshader")
const GUST_TEXTURE_SIZE := 256
const GUST_FREQUENCY := 0.012
const GUST_OCTAVES := 3
## The far mesh has no bends to show, so its blades are one segment.
const FAR_SEGMENTS := 1

## Starting point for the random choices within a tuft.
@export var random_seed := 1:
	set(value):
		random_seed = value
		_shape_changed()

@export_group("Tuft")
@export_range(1, 64, 1) var blades := 24:
	set(value):
		blades = value
		_shape_changed()

## How far from the middle of the tuft blades take root.
@export_range(0.0, 2.0, 0.01, "suffix:m") var radius := 0.28:
	set(value):
		radius = value
		_shape_changed()

@export_range(0.02, 4.0, 0.01, "suffix:m") var height := 0.42:
	set(value):
		height = value
		_shape_changed()

@export_range(0.0, 1.0, 0.01) var height_variance := 0.45:
	set(value):
		height_variance = value
		_shape_changed()

## Blade width at the base.
@export_range(0.002, 0.3, 0.001, "suffix:m") var width := 0.018:
	set(value):
		width = value
		_shape_changed()

## How far blades arch over, in degrees from upright at the tip.
@export_range(0.0, 120.0, 0.5, "suffix:°") var arch := 45.0:
	set(value):
		arch = value
		_shape_changed()

@export_range(0.0, 1.0, 0.01) var arch_variance := 0.6:
	set(value):
		arch_variance = value
		_shape_changed()

## Segments along each blade.
@export_range(1, 8, 1) var segments := 3:
	set(value):
		segments = value
		_shape_changed()

@export_group("Look")
@export var root_colour := Color(0.12, 0.2, 0.05):
	set(value):
		root_colour = value
		_update_material()

@export var tip_colour := Color(0.36, 0.5, 0.15):
	set(value):
		tip_colour = value
		_update_material()

## Colour of dry patches and the odd dry tuft.
@export var dry_colour := Color(0.58, 0.52, 0.27):
	set(value):
		dry_colour = value
		_update_material()

## How much of the grass is dry, from 0 (none) to 1.
@export_range(0.0, 1.0, 0.01) var dryness := 0.25:
	set(value):
		dryness = value
		_update_material()

## Light that passes through blades facing away from the sun.
@export_range(0.0, 1.0, 0.01) var translucency := 0.5:
	set(value):
		translucency = value
		_update_material()

## How much blades take the ground's shading, from 0 (each its own) to 1 (one soft surface).
@export_range(0.0, 1.0, 0.01) var ground_shading := 0.7:
	set(value):
		ground_shading = value
		_update_material()

@export_group("Wind")
## How far blades lean with the wind.
@export_range(0.0, 2.0, 0.01) var wind_bend := 0.7:
	set(value):
		wind_bend = value
		_update_material()

## How much single blades quiver.
@export_range(0.0, 2.0, 0.01) var wind_flutter := 0.4:
	set(value):
		wind_flutter = value
		_update_material()

@export_group("Level of detail")
## Share of the blades kept in the far mesh. The ones left are widened to cover the same ground.
@export_range(0.05, 1.0, 0.01) var far_detail := 0.35:
	set(value):
		far_detail = value
		_shape_changed()

static var _gust_noise: NoiseTexture2D

var _near_mesh: ArrayMesh
var _far_mesh: ArrayMesh
var _material: ShaderMaterial


func near_mesh() -> ArrayMesh:
	if _near_mesh == null:
		_near_mesh = ArborGrassMesher.build(self, blades, segments, 1.0, material())
	return _near_mesh


func far_mesh() -> ArrayMesh:
	if _far_mesh == null:
		var kept := maxi(1, roundi(blades * far_detail))
		_far_mesh = ArborGrassMesher.build(self, kept, FAR_SEGMENTS, float(blades) / kept, material())
	return _far_mesh


func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		if _gust_noise == null:
			_gust_noise = ArborNoise.texture(ArborNoise.fractal(GUST_FREQUENCY, GUST_OCTAVES), GUST_TEXTURE_SIZE)
		_material.set_shader_parameter("gust_noise", _gust_noise)
		_update_material()
	return _material


## Bends the grass down where a map says so, such as under wheels or feet. The map is seen from
## above and repeats every `span` metres: x and z of the world divided by it are its UV, and red
## is how flat the grass lies. Only grass within `reach` of `centre` (x and z) along both axes
## uses it. A reach of 0 turns it off.
func set_trampling(map: Texture2D, span: float, centre: Vector2, reach: float) -> void:
	material().set_shader_parameter(&"trample_map", map)
	material().set_shader_parameter(&"trample_span", span)
	material().set_shader_parameter(&"trample_centre", centre)
	material().set_shader_parameter(&"trample_reach", reach)


func _shape_changed() -> void:
	_near_mesh = null
	_far_mesh = null
	emit_changed()


## Colours and wind only touch the shared material, so editing them never refills a field.
func _update_material() -> void:
	if _material == null:
		return
	for parameter in [&"root_colour", &"tip_colour", &"dry_colour", &"dryness", &"translucency", &"ground_shading", &"wind_bend", &"wind_flutter"]:
		_material.set_shader_parameter(parameter, get(parameter))
