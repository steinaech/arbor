@tool
@icon("res://addons/arbor/icons/arbor_tree_3d.svg")
class_name ArborTree3D
extends Node3D

## A tree grown from an ArborTree resource. Edit the resource and the tree regrows. Trees
## with the same resource and seed offset share one set of meshes, so a forest of a few
## variants is cheap. For big scenes, press Bake: the meshes are saved to a file and loaded
## instead of grown when the scene opens.

const STALE_BAKE_WARNING := "Baked meshes are out of date: press Bake to save the current tree."
const OVER_BUDGET_WARNING := "This tree hit the branch or leaf limit and was cut short: lower the branch counts or leaf density."
const RANGE_WARNING := "Hide distance is closer than the far mesh distance, so the far mesh never shows."
const NO_BRANCHES_WARNING := "The tree has no branch levels, so it's a bare trunk: click the tree resource and press Add Branch Level (Branches group)."
const NO_LEAVES_WARNING := "The tree has no leaves: click the tree resource and press Add Leaves (Leaves group)."

@export var tree: ArborTree:
	set(value):
		if tree and tree.changed.is_connected(_queue_build):
			tree.changed.disconnect(_queue_build)
		tree = value
		if tree and not tree.changed.is_connected(_queue_build):
			tree.changed.connect(_queue_build)
		_queue_build()

## Grows a different individual of the same species.
@export var seed_offset := 0:
	set(value):
		seed_offset = value
		_queue_build()

@export_group("Level of detail")
## Past this distance the simpler far mesh is drawn.
@export_range(1.0, 1000.0, 0.5, "suffix:m") var far_mesh_distance := 45.0:
	set(value):
		far_mesh_distance = value
		_apply_ranges()

## Past this distance the tree is hidden. 0 never hides it.
@export_range(0.0, 5000.0, 1.0, "suffix:m") var hide_distance := 400.0:
	set(value):
		hide_distance = value
		_apply_ranges()

## Distance over which one version fades into the next. 0 switches without fading.
@export_range(0.0, 50.0, 0.5, "suffix:m") var fade_distance := 4.0:
	set(value):
		fade_distance = value
		_apply_ranges()

@export_group("Rendering")
@export var cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
	set(value):
		cast_shadow = value
		_apply_ranges()

@export_group("Collision")
## A solid cylinder around the trunk.
@export var trunk_collision := true:
	set(value):
		trunk_collision = value
		_apply_collision()

@export_flags_3d_physics var collision_layer := 1:
	set(value):
		collision_layer = value
		_apply_collision()

@export_group("Bake")
## Saved meshes, used instead of growing the tree while they match it.
@export var baked: ArborTreeMeshes:
	set(value):
		baked = value
		_queue_build()

@export_tool_button("Bake", "Save") var bake_button := bake

@export_group("Forest export")
## Where Export for Instancing saves the tree's scene.
@export_dir var export_folder := "res://arbor_trees"
## Saves this tree as a scene that Terrain3D, or another instancer, can paint in large numbers.
@export_tool_button("Export for Instancing", "PackedScene") var export_button := export_for_instancing

## Meshes shared between trees: "<tree id>:<seed offset>" -> [shape fingerprint, weak ref to
## ArborTreeMeshes]. Trees hold the strong references, so meshes nobody shows are freed.
static var _shared := {}

var _meshes: ArborTreeMeshes
var _near: MeshInstance3D
var _far: MeshInstance3D
var _body: StaticBody3D
var _dirty := true
var _build_queued := false


func _enter_tree() -> void:
	if _dirty:
		_queue_build()


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if tree == null:
		warnings.append("Set a tree resource (see addons/arbor/presets).")
		return warnings
	if tree.levels.is_empty():
		warnings.append(NO_BRANCHES_WARNING)
	if tree.leaves == null:
		warnings.append(NO_LEAVES_WARNING)
	if baked and not _bake_matches():
		warnings.append(STALE_BAKE_WARNING)
	if _meshes and _meshes.over_budget:
		warnings.append(OVER_BUDGET_WARNING)
	if hide_distance > 0.0 and hide_distance <= far_mesh_distance:
		warnings.append(RANGE_WARNING)
	return warnings


## Saves the current meshes to a file and uses them from now on. A tree resource saved as
## its own file bakes next to it, shared by every node with the same seed offset; a tree
## embedded in a scene bakes next to the scene, named after this node's path.
func bake() -> void:
	if tree == null:
		push_warning("ArborTree3D: set a tree before baking.")
		return
	var path := _bake_path()
	if path.is_empty():
		push_warning("ArborTree3D: save the scene before baking a tree that is embedded in it.")
		return
	var error := ResourceSaver.save(ArborMesher.build(tree, seed_offset), path)
	if error != OK:
		push_error("ArborTree3D: could not save %s (error %d)." % [path, error])
		return
	baked = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	ArborEditor.mark_scene_unsaved()
	print("ArborTree3D: baked %s" % path)


## Saves the current tree as "<tree>_seed<N>.scn" in the export folder: a plain scene with the
## near mesh, far mesh and impostor card as detail levels, plus the trunk's collision shape if Trunk Collision is
## on. It holds a copy, so export again after editing the tree.
func export_for_instancing() -> void:
	if tree == null:
		push_warning("ArborTree3D: set a tree before exporting.")
		return
	if export_folder.is_empty():
		push_warning("ArborTree3D: set an export folder first.")
		return
	var source_path := _bake_path()
	if source_path.is_empty():
		push_warning("ArborTree3D: save the scene before exporting a tree that is embedded in it.")
		return
	var error := DirAccess.make_dir_recursive_absolute(export_folder)
	if error != OK:
		push_error("ArborTree3D: could not create %s (error %d)." % [export_folder, error])
		return
	var scene_name := source_path.get_file().get_basename()
	var meshes := ArborMesher.build(tree, seed_offset)
	meshes.impostor_mesh = await ArborImpostor.build(meshes.near_mesh, self)
	var trunk_body := meshes.create_trunk_body(collision_layer) if trunk_collision else null
	var scene := meshes.to_lod_scene(scene_name, trunk_body)
	if scene == null:
		push_error("ArborTree3D: could not pack %s." % scene_name)
		return
	var path := export_folder.path_join(scene_name + ".scn")
	error = ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error("ArborTree3D: could not save %s (error %d)." % [path, error])
		return
	ArborEditor.refresh_file_system()
	print("ArborTree3D: exported %s" % path)


func _bake_path() -> String:
	var tree_path := tree.resource_path
	if tree_path and not tree_path.contains("::"):
		return "%s_seed%d.res" % [tree_path.get_basename(), seed_offset]
	var scene_root := owner if owner else self
	if scene_root.scene_file_path.is_empty():
		return ""
	var node_path := str(scene_root.get_path_to(self)).validate_filename().to_snake_case()
	return "%s_%s_seed%d.res" % [scene_root.scene_file_path.get_basename(), node_path, seed_offset]


func _bake_matches() -> bool:
	return baked != null and tree != null and baked.source == "%s#%d" % [tree.fingerprint(), seed_offset]


func _queue_build() -> void:
	_dirty = true
	if _build_queued or not is_inside_tree():
		return
	_build_queued = true
	_build.call_deferred()


func _build() -> void:
	_build_queued = false
	if not is_inside_tree():
		return
	_dirty = false
	_meshes = null
	if tree:
		_meshes = baked if _bake_matches() else _shared_meshes()
	_ensure_nodes()
	_near.mesh = _meshes.near_mesh if _meshes else null
	_far.mesh = _meshes.far_mesh if _meshes else null
	_apply_bounds()
	_apply_ranges()
	_apply_collision()
	update_configuration_warnings()


## Reuses meshes while the tree's shape is unchanged; a look-only edit (colours, wind) just
## refreshes the shared materials.
func _shared_meshes() -> ArborTreeMeshes:
	var key := "%d:%d" % [tree.get_instance_id(), seed_offset]
	var shape := tree.shape_fingerprint()
	var entry: Array = _shared.get(key, [])
	var meshes: ArborTreeMeshes = entry[1].get_ref() if not entry.is_empty() and entry[0] == shape else null
	if meshes:
		ArborMaterials.for_tree(tree)
		return meshes
	_prune_shared()
	meshes = ArborMesher.build(tree, seed_offset)
	_shared[key] = [shape, weakref(meshes)]
	return meshes


static func _prune_shared() -> void:
	for key in _shared.keys():
		if _shared[key][1].get_ref() == null:
			_shared.erase(key)


func _ensure_nodes() -> void:
	if _near:
		return
	# Built at run time and never saved with the scene.
	_near = MeshInstance3D.new()
	_near.name = "NearMesh"
	_far = MeshInstance3D.new()
	_far.name = "FarMesh"
	add_child(_near, false, INTERNAL_MODE_BACK)
	add_child(_far, false, INTERNAL_MODE_BACK)


## Both versions share one box covering either mesh plus wind sway, so they switch at the
## same distance.
func _apply_bounds() -> void:
	var bounds := _meshes.wind_bounds() if _meshes else AABB()
	_near.custom_aabb = bounds
	_far.custom_aabb = bounds


func _apply_ranges() -> void:
	if _near == null:
		return
	var hides := hide_distance > 0.0
	var switch_distance := minf(far_mesh_distance, hide_distance) if hides else far_mesh_distance
	var fade_mode := GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if fade_distance > 0.0 else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	for instance: MeshInstance3D in [_near, _far]:
		instance.cast_shadow = cast_shadow
		instance.visibility_range_fade_mode = fade_mode
	_near.visibility_range_end = switch_distance
	_near.visibility_range_end_margin = fade_distance
	_far.visible = not hides or hide_distance > far_mesh_distance
	_far.visibility_range_begin = far_mesh_distance
	_far.visibility_range_begin_margin = fade_distance
	_far.visibility_range_end = hide_distance
	_far.visibility_range_end_margin = fade_distance if hides else 0.0
	update_configuration_warnings()


## A cylinder from the ground to the top of the trunk. Its shape is resized in place when
## only the trunk changes.
func _apply_collision() -> void:
	if not is_inside_tree():
		return
	var wanted := trunk_collision and _meshes != null
	if not wanted:
		if _body:
			_body.queue_free()
			_body = null
		return
	if _body == null:
		_body = _meshes.create_trunk_body(collision_layer)
		add_child(_body, false, INTERNAL_MODE_BACK)
	_body.collision_layer = collision_layer
	_meshes.fit_trunk_collider(_body.get_child(0))
