@tool
@icon("res://addons/arbor/icons/arbor_rock_3d.svg")
class_name ArborRock3D
extends Node3D

## One rock placed by hand, with collision. For many rocks spread over the ground, use an
## ArborRockField3D.

const NO_ROCK_WARNING := "Set a rock resource (see addons/arbor/rocks/presets)."

@export var rock: ArborRock:
	set(value):
		if rock and rock.changed.is_connected(_queue_build):
			rock.changed.disconnect(_queue_build)
		rock = value
		if rock and not rock.changed.is_connected(_queue_build):
			rock.changed.connect(_queue_build)
		_queue_build()

## A different rock of the same kind.
@export var seed_offset := 0:
	set(value):
		seed_offset = value
		_queue_build()

## Past this distance the rock is hidden. 0 never hides it.
@export_range(0.0, 5000.0, 1.0, "suffix:m") var hide_distance := 0.0:
	set(value):
		hide_distance = value
		_queue_build()

@export var cast_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
	set(value):
		cast_shadow = value
		_queue_build()

@export_group("Collision")
@export var collision := true:
	set(value):
		collision = value
		_queue_build()

@export_flags_3d_physics var collision_layer := 1:
	set(value):
		collision_layer = value
		_queue_build()

var _instance: MeshInstance3D
var _body: StaticBody3D
var _collider: CollisionShape3D
var _build_queued := false


func _enter_tree() -> void:
	_queue_build()


func _get_configuration_warnings() -> PackedStringArray:
	return PackedStringArray() if rock else PackedStringArray([NO_ROCK_WARNING])


func _queue_build() -> void:
	if _build_queued or not is_inside_tree():
		return
	_build_queued = true
	_build.call_deferred()


func _build() -> void:
	_build_queued = false
	if not is_inside_tree():
		return
	if _instance == null:
		# Built at run time and never saved with the scene.
		_instance = MeshInstance3D.new()
		_instance.name = "RockMesh"
		_collider = CollisionShape3D.new()
		_body = StaticBody3D.new()
		_body.name = "RockBody"
		_body.collision_mask = 0
		_body.add_to_group(ArborGround.IGNORED_GROUP)
		_body.add_child(_collider)
		add_child(_instance, false, INTERNAL_MODE_BACK)
		add_child(_body, false, INTERNAL_MODE_BACK)
	_instance.mesh = rock.mesh(seed_offset) if rock else null
	_instance.visibility_range_end = hide_distance
	_instance.cast_shadow = cast_shadow
	_collider.shape = rock.collision_shape(seed_offset) if rock and collision else null
	_collider.disabled = _collider.shape == null
	_body.collision_layer = collision_layer
	update_configuration_warnings()
