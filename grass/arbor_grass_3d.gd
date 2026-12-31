@tool
@icon("res://addons/arbor/icons/arbor_grass_3d.svg")
class_name ArborGrass3D
extends Node3D

## A field of grass around the camera, growing on Terrain3D or any ground with collision.
## Cells of tufts fill in ahead of the camera and are reused behind it. Each tuft shrinks away
## at its own distance, so the field thins out instead of ending in a line.

## Every field is in this group while the scene runs.
const GROUP := &"arbor_grass"
const CELL_SIZE := 16.0
const DEFAULT_DENSITY := 9.0
## Tufts go at a random distance between this share of the view distance and all of it.
const THINNING_START := 0.45
const LOD_FADE := 3.0
const FLOATS_PER_TUFT := 16
const DRY_PATCH_FREQUENCY := 0.05
const DRY_PATCH_OCTAVES := 3
## Noise rarely reaches its full range, so stretch it to fill 0 to 1.
const DRY_NOISE_STRETCH := 0.9
const NO_GRASS_WARNING := "Set a grass resource (see addons/arbor/grass/presets)."
const NO_PLACEMENT_WARNING := "Set a placement, which says how much grass grows and where."

@export var grass: ArborGrass:
	set(value):
		_cells.watch(grass, value)
		grass = value
		_cells.has_content = value != null
		update_configuration_warnings()

@export var placement: ArborPlacement = _default_placement():
	set(value):
		placement = value
		_cells.placement = value
		update_configuration_warnings()

## No grass past this distance.
@export_range(5.0, 300.0, 1.0, "suffix:m") var view_distance := 60.0:
	set(value):
		view_distance = value
		_cells.view_distance = value
		update_configuration_warnings()

## Past this distance the simpler far mesh is drawn.
@export_range(1.0, 300.0, 0.5, "suffix:m") var far_mesh_distance := 18.0:
	set(value):
		far_mesh_distance = value
		_cells.queue_restart()

## Grass always receives shadows. Casting them costs much more.
@export var cast_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
	set(value):
		cast_shadow = value
		_cells.queue_restart()

## Fills the field again. Only needed after moving ground that isn't Terrain3D.
@export_tool_button("Regrow", "Reload") var regrow_button := regrow

var _cells := ArborCells.new(CELL_SIZE, _create_cell, _fill_cell)
var _dry_patches := ArborNoise.fractal(DRY_PATCH_FREQUENCY, DRY_PATCH_OCTAVES)


func _init() -> void:
	add_to_group(GROUP)
	_cells.name = "GrassCells"
	# Starting values skip their setters, so pass them on here.
	_cells.placement = placement
	_cells.view_distance = view_distance
	add_child(_cells, false, INTERNAL_MODE_BACK)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if grass == null:
		warnings.append(NO_GRASS_WARNING)
	if placement == null:
		warnings.append(NO_PLACEMENT_WARNING)
	return warnings


func regrow() -> void:
	_cells.refill()


## True when all the grass around the camera has grown in.
func is_settled() -> bool:
	return _cells.is_settled()


static func _default_placement() -> ArborPlacement:
	var result := ArborPlacement.new()
	result.density = DEFAULT_DENSITY
	return result


func _create_cell() -> Node3D:
	var cell := Node3D.new()
	for part in 2:
		var tufts := MultiMesh.new()
		tufts.transform_format = MultiMesh.TRANSFORM_3D
		tufts.use_custom_data = true
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = tufts
		cell.add_child(instance)
	return cell


func _fill_cell(cell_node: Node3D, cell: Vector2i, rect: Rect2, ground: ArborGround) -> void:
	var origin := cell_node.position
	var placed := placement.place(rect, cell, ground, origin)
	if placed.transforms.is_empty():
		for part in 2:
			var mmi := cell_node.get_child(part) as MultiMeshInstance3D
			mmi.visible = false
			mmi.multimesh.instance_count = 0
		return
	var buffer := PackedFloat32Array()
	buffer.resize(placed.transforms.size() * FLOATS_PER_TUFT)
	var rng := RandomNumberGenerator.new()
	var offset := 0
	for index in placed.transforms.size():
		var tuft := placed.transforms[index]
		rng.seed = hash(placed.seeds[index] + grass.random_seed)
		var basis := tuft.basis
		var at := tuft.origin
		buffer[offset] = basis.x.x
		buffer[offset + 1] = basis.y.x
		buffer[offset + 2] = basis.z.x
		buffer[offset + 3] = at.x
		buffer[offset + 4] = basis.x.y
		buffer[offset + 5] = basis.y.y
		buffer[offset + 6] = basis.z.y
		buffer[offset + 7] = at.y
		buffer[offset + 8] = basis.x.z
		buffer[offset + 9] = basis.y.z
		buffer[offset + 10] = basis.z.z
		buffer[offset + 11] = at.z
		buffer[offset + 12] = rng.randf()
		buffer[offset + 13] = _dry_patches.get_noise_2d(origin.x + at.x, origin.z + at.z) * DRY_NOISE_STRETCH + 0.5
		buffer[offset + 14] = view_distance * lerpf(THINNING_START, 1.0, rng.randf())
		offset += FLOATS_PER_TUFT
	_fill_part(cell_node.get_child(0), grass.near_mesh(), buffer, 0.0, far_mesh_distance)
	_fill_part(cell_node.get_child(1), grass.far_mesh(), buffer, far_mesh_distance, 0.0)


func _fill_part(instance: MultiMeshInstance3D, mesh: Mesh, buffer: PackedFloat32Array, nearest: float, farthest: float) -> void:
	var tufts := instance.multimesh
	tufts.mesh = mesh
	tufts.instance_count = buffer.size() / FLOATS_PER_TUFT
	instance.visible = tufts.instance_count > 0
	if tufts.instance_count > 0:
		tufts.buffer = buffer
	instance.cast_shadow = cast_shadow
	# Room for wind to push blades past their resting bounds.
	instance.extra_cull_margin = grass.height
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	instance.visibility_range_begin = nearest
	instance.visibility_range_begin_margin = LOD_FADE if nearest > 0.0 else 0.0
	instance.visibility_range_end = farthest
	instance.visibility_range_end_margin = LOD_FADE if farthest > 0.0 else 0.0
