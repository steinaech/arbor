@tool
class_name ArborTreeMeshes
extends Resource

## The built meshes of one tree: a near and a far version plus the trunk size for collision.
## ArborTree3D builds one on the fly, or loads one saved by its Bake button.

## The bounds grow by this share of the tree's height, so wind never sways a tree out of its
## own bounds and gets it culled.
const WIND_BOUNDS_MARGIN := 0.15
## Instancers such as Terrain3D find the detail levels by this name plus a number, 0 nearest.
const LOD_NODE_PREFIX := "TreeLOD"
const TRUNK_BODY_NAME := "TrunkBody"

@export var near_mesh: ArrayMesh
@export var far_mesh: ArrayMesh
## One card showing pictures of the tree, for the furthest distance. See ArborImpostor.
@export var impostor_mesh: ArrayMesh
@export var trunk_height := 0.0
@export var trunk_radius := 0.0
## The tree's fingerprint and seed when it was built, to tell when a bake is out of date.
@export var source := ""
## True when the tree hit the branch or leaf limit and was cut short.
@export var over_budget := false


## One box covering either mesh plus wind sway.
func wind_bounds() -> AABB:
	var bounds := near_mesh.get_aabb().merge(far_mesh.get_aabb())
	return bounds.grow(bounds.size.y * WIND_BOUNDS_MARGIN)


## A solid cylinder from the ground to the top of the trunk, on its own body.
func create_trunk_body(collision_layer: int) -> StaticBody3D:
	var collider := CollisionShape3D.new()
	collider.name = "TrunkShape"
	collider.shape = CylinderShape3D.new()
	var body := StaticBody3D.new()
	body.name = TRUNK_BODY_NAME
	# Persistent, so exported scenes keep it: grass and rocks never land on a trunk.
	body.add_to_group(ArborGround.IGNORED_GROUP, true)
	body.collision_layer = collision_layer
	body.collision_mask = 0
	body.add_child(collider)
	fit_trunk_collider(collider)
	return body


## Resizes a collider made by create_trunk_body to this tree's trunk.
func fit_trunk_collider(collider: CollisionShape3D) -> void:
	var cylinder: CylinderShape3D = collider.shape
	cylinder.radius = trunk_radius
	cylinder.height = trunk_height
	collider.position.y = trunk_height * 0.5


## A plain scene holding the meshes as numbered detail levels, for tools that draw many
## copies of one scene. The meshes carry their own wind bounds, because such tools take only
## the mesh and drop the settings on the node. The scene takes over the trunk body, if given.
func to_lod_scene(scene_name: String, trunk_body: StaticBody3D = null) -> PackedScene:
	var root := Node3D.new()
	root.name = scene_name
	var lod_meshes: Array[ArrayMesh] = [near_mesh, far_mesh]
	if impostor_mesh:
		lod_meshes.append(impostor_mesh)
	for lod in lod_meshes.size():
		var mesh: ArrayMesh = lod_meshes[lod].duplicate()
		mesh.custom_aabb = wind_bounds()
		var instance := MeshInstance3D.new()
		instance.name = "%s%d" % [LOD_NODE_PREFIX, lod]
		instance.mesh = mesh
		root.add_child(instance)
		instance.owner = root
	if trunk_body:
		root.add_child(trunk_body)
		trunk_body.owner = root
		for collider in trunk_body.get_children():
			collider.owner = root
	var scene := PackedScene.new()
	var error := scene.pack(root)
	root.free()
	return scene if error == OK else null
