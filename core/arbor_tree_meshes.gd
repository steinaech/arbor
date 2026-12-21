@tool
class_name ArborTreeMeshes
extends Resource

## The built meshes of one tree: a near and a far version plus the trunk size for collision.
## ArborTree3D builds one on the fly, or loads one saved by its Bake button.

@export var near_mesh: ArrayMesh
@export var far_mesh: ArrayMesh
@export var trunk_height := 0.0
@export var trunk_radius := 0.0
## The tree's fingerprint and seed when it was built, to tell when a bake is out of date.
@export var source := ""
## True when the tree hit the branch or leaf limit and was cut short.
@export var over_budget := false
