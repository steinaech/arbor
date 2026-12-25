@tool
@icon("res://addons/arbor/icons/arbor_rock_field_3d.svg")
class_name ArborRockField3D
extends Node3D

## Rocks spread over Terrain3D or any ground with collision. Use one field for each size:
## few boulders seen from far away, many stones seen up close. Rocks and their collision
## only exist within the view distance of the camera.

const CELL_SIZE := 32.0
const HIDE_FADE := 10.0
## The engine measures distance to the middle of a cell. Its corners can be this much closer.
const CELL_REACH := CELL_SIZE * sqrt(2.0) * 0.5
const DEFAULT_DENSITY := 0.02
const DEFAULT_SCALE_RANGE := Vector2(0.4, 1.8)
const DEFAULT_SMALL_BIAS := 2.0
const DEFAULT_MAX_SLOPE := 50.0
const NO_ROCK_WARNING := "Set a rock resource (see addons/arbor/rocks/presets)."
const NO_PLACEMENT_WARNING := "Set a placement, which says how many rocks there are and where."
const ENDLESS_WARNING := "A view distance of 0 needs a placement with an area size."

@export var rock: ArborRock:
	set(value):
		_cells.watch(rock, value)
		rock = value
		_cells.has_content = value != null
		update_configuration_warnings()

## How many different rocks of this kind to mix.
@export_range(1, 16, 1) var variants := 5:
	set(value):
		variants = value
		_cells.queue_restart()

@export var placement: ArborPlacement = _default_placement():
	set(value):
		placement = value
		_cells.placement = value
		update_configuration_warnings()

## How deep rocks sit in the ground, as a share of their height.
@export_range(0.0, 0.9, 0.01) var sink := 0.15:
	set(value):
		sink = value
		_cells.queue_restart()

## Rocks within this distance always show. They hide a cell at a time, so some show a little
## past it. 0 keeps the whole area filled, which needs an area size.
@export_range(0.0, 2000.0, 1.0, "suffix:m") var view_distance := 250.0:
	set(value):
		view_distance = value
		_cells.view_distance = value
		update_configuration_warnings()

@export var cast_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
	set(value):
		cast_shadow = value
		_cells.queue_restart()

@export_group("Collision")
@export var collision := true:
	set(value):
		collision = value
		_cells.queue_restart()

@export_flags_3d_physics var collision_layer := 1:
	set(value):
		collision_layer = value
		_cells.queue_restart()

## Fills the field again. Only needed after moving ground that isn't Terrain3D.
@export_tool_button("Regrow", "Reload") var regrow_button := regrow

var _cells := ArborCells.new(CELL_SIZE, _create_cell, _fill_cell)


func _init() -> void:
	_cells.name = "RockCells"
	# Starting values skip their setters, so pass them on here.
	_cells.placement = placement
	_cells.view_distance = view_distance
	add_child(_cells, false, INTERNAL_MODE_BACK)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if rock == null:
		warnings.append(NO_ROCK_WARNING)
	if placement == null:
		warnings.append(NO_PLACEMENT_WARNING)
	elif view_distance == 0.0 and not placement.area_around(Vector3.ZERO).has_area():
		warnings.append(ENDLESS_WARNING)
	return warnings


func regrow() -> void:
	_cells.refill()


## True when all the rocks around the camera are in place.
func is_settled() -> bool:
	return _cells.is_settled()


static func _default_placement() -> ArborPlacement:
	var result := ArborPlacement.new()
	result.density = DEFAULT_DENSITY
	result.scale_range = DEFAULT_SCALE_RANGE
	result.small_bias = DEFAULT_SMALL_BIAS
	result.max_slope = DEFAULT_MAX_SLOPE
	return result


## One body for the whole cell, holding one multimesh for each variant in use.
func _create_cell() -> Node3D:
	var body := StaticBody3D.new()
	body.collision_mask = 0
	body.add_to_group(ArborGround.IGNORED_GROUP)
	return body


func _fill_cell(cell_node: Node3D, cell: Vector2i, rect: Rect2, ground: ArborGround) -> void:
	var rng := RandomNumberGenerator.new()
	var by_variant: Array[Array] = []
	by_variant.resize(variants)
	var placed := placement.place(rect, cell, ground, cell_node.position)
	for index in placed.transforms.size():
		rng.seed = hash(placed.seeds[index] + rock.random_seed)
		var variant := rng.randi_range(0, variants - 1)
		var depth := rock.mesh(variant).get_aabb().end.y * sink
		by_variant[variant].append(placed.transforms[index].translated_local(Vector3.DOWN * depth))
	_fill_meshes(cell_node, by_variant)
	_fill_collision(cell_node, by_variant)


func _fill_meshes(cell_node: Node3D, by_variant: Array[Array]) -> void:
	while cell_node.get_child_count() < variants:
		var added := MultiMeshInstance3D.new()
		added.multimesh = MultiMesh.new()
		added.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		cell_node.add_child(added)
	for index in cell_node.get_child_count():
		var instance: MultiMeshInstance3D = cell_node.get_child(index)
		var places: Array = by_variant[index] if index < variants else []
		var rocks := instance.multimesh
		instance.visible = not places.is_empty()
		instance.cast_shadow = cast_shadow
		instance.visibility_range_end = view_distance + CELL_REACH if view_distance > 0.0 else 0.0
		instance.visibility_range_end_margin = HIDE_FADE
		instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		rocks.instance_count = places.size()
		if places.is_empty():
			continue
		rocks.mesh = rock.mesh(index)
		for place in places.size():
			rocks.set_instance_transform(place, places[place])


func _fill_collision(body: StaticBody3D, by_variant: Array[Array]) -> void:
	for shape_owner in body.get_shape_owners():
		body.remove_shape_owner(shape_owner)
	body.collision_layer = collision_layer
	if not collision:
		return
	for variant in variants:
		for place: Transform3D in by_variant[variant]:
			var shape_owner := body.create_shape_owner(body)
			body.shape_owner_set_transform(shape_owner, place)
			body.shape_owner_add_shape(shape_owner, rock.collision_shape(variant))
