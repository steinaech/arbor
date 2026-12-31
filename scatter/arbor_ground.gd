@tool
class_name ArborGround
extends RefCounted

## Reads the ground under a point: from a Terrain3D node when the scene has one, otherwise
## by casting a ray down onto physics bodies. Terrain3D is only looked up by name, so Arbor
## works without it installed.

const TERRAIN_CLASS := "Terrain3D"
## Rays start and end this far above and below the field's height, in metres.
const RAY_REACH := 1000.0
## Arbor's own bodies join this group so rays pass through them, as they do through anything
## that moves: grass and rocks never land on a trunk, another rock or a character.
const IGNORED_GROUP := &"arbor_bodies"
const NO_TEXTURE := -1

## The point and slope found by the last successful sample.
var position := Vector3.ZERO
var normal := Vector3.UP

var _terrain_data: Object
var _space: PhysicsDirectSpaceState3D
var _query: PhysicsRayQueryParameters3D
var _field_height := 0.0


## The scene's Terrain3D node, or null.
static func find_terrain(node: Node) -> Node3D:
	var tree := node.get_tree()
	var root: Node = tree.edited_scene_root if Engine.is_editor_hint() else tree.root
	if root == null:
		return null
	if root.is_class(TERRAIN_CLASS):
		return root
	var found := root.find_children("*", TERRAIN_CLASS, true, false)
	return found[0] if not found.is_empty() else null


func _init(node: Node3D, terrain: Node3D, layers: int, field_height: float) -> void:
	if terrain:
		_terrain_data = terrain.get(&"data")
	if _terrain_data == null:
		_space = node.get_world_3d().direct_space_state
		_query = PhysicsRayQueryParameters3D.new()
		_query.collision_mask = layers
		_field_height = field_height


## Looks up the ground at a world position. False where there is none, such as a terrain hole.
func sample(x: float, z: float) -> bool:
	if _terrain_data:
		return _sample_terrain(Vector3(x, 0.0, z))
	return _sample_physics(x, z)


## Which terrain texture covers most of the last sampled point, or NO_TEXTURE off Terrain3D.
func texture() -> int:
	return texture_at(position.x, position.z)


## Which terrain texture covers most of (x, z), or NO_TEXTURE off Terrain3D.
## Cheap to call before sample() to reject slots on the wrong texture without computing normals.
func texture_at(x: float, z: float) -> int:
	if _terrain_data == null:
		return NO_TEXTURE
	# x is the base texture, y the one over it, z how much the one over it shows.
	var layers: Vector3 = _terrain_data.get_texture_id(Vector3(x, 0.0, z))
	if is_nan(layers.x):
		return NO_TEXTURE
	return int(layers.y) if layers.z > 0.5 else int(layers.x)


func _sample_terrain(point: Vector3) -> bool:
	point.y = _terrain_data.get_height(point)
	if is_nan(point.y):
		return false
	var slope: Vector3 = _terrain_data.get_normal(point)
	position = point
	normal = slope if slope.is_finite() else Vector3.UP
	return true


func _sample_physics(x: float, z: float) -> bool:
	_query.from = Vector3(x, _field_height + RAY_REACH, z)
	_query.to = Vector3(x, _field_height - RAY_REACH, z)
	var hit := _space.intersect_ray(_query)
	while not hit.is_empty() and not _is_ground(hit.collider):
		_query.exclude += [hit.rid]
		hit = _space.intersect_ray(_query)
	if hit.is_empty():
		return false
	position = hit.position
	normal = hit.normal
	return true


## Characters, rigid bodies and Arbor's own bodies aren't ground.
static func _is_ground(collider: Object) -> bool:
	if collider is PhysicsBody3D and not collider is StaticBody3D:
		return false
	return not (collider is Node and collider.is_in_group(IGNORED_GROUP))
