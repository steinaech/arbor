@tool
class_name ArborTree
extends Resource

## A tree species: trunk, branch levels, leaves, bark and how it moves in the wind. The same
## resource with a different seed grows a different individual of the species.
##
## Edits to the branch levels and leaves count as edits to the tree, so a tree node using it
## rebuilds when any part changes.

## Settings that only change how the tree looks or moves, not its shape. Editing them
## updates the shared materials without regrowing any meshes.
const LOOK_ONLY_PROPERTIES: Array[StringName] = [
	&"bark_colour", &"bark_ridge_colour", &"bark_roughness", &"wind_bend", &"wind_sway", &"wind_flutter",
	&"colour", &"colour_variant", &"translucency", &"shape", &"leaves_per_card", &"leaf_length", &"leaf_width", &"texture_size",
]
const SKIPPED_PROPERTIES: Array[StringName] = [&"resource_path", &"resource_name", &"script"]
## Each level added with the button below the first is this much shorter than its parent
## level's default, with fewer branches and less mesh detail.
const ADDED_LEVEL_LENGTH := 0.4
const ADDED_LEVEL_COUNT_DROP := 3
const ADDED_LEVEL_MIN_COUNT := 4
const ADDED_LEVEL_START := 0.2
const ADDED_LEVEL_DETAIL_DROP := 2
const MIN_SEGMENTS := 2
const MIN_RADIAL_SEGMENTS := 3

## Goes up by one on every edit, so caches can tell a stale build from a current one.
var revision := 0
var _fingerprint := ""
var _shape_fingerprint := ""
var _fingerprint_revision := -1

## Starting point for the random choices. Change it for another tree of the same species.
@export var random_seed := 1:
	set(value):
		random_seed = value
		emit_changed()

@export_group("Trunk")
@export_range(0.5, 80.0, 0.1, "suffix:m") var height := 9.0:
	set(value):
		height = value
		emit_changed()

@export_range(0.0, 1.0, 0.01) var height_variance := 0.15:
	set(value):
		height_variance = value
		emit_changed()

@export_range(0.02, 3.0, 0.01, "suffix:m") var trunk_radius := 0.25:
	set(value):
		trunk_radius = value
		emit_changed()

## Radius at the top of the trunk as a share of its base.
@export_range(0.0, 1.0, 0.01) var trunk_tip_radius := 0.15:
	set(value):
		trunk_tip_radius = value
		emit_changed()

## Extra width at the base, as a share of the radius, fading over the bottom tenth.
@export_range(0.0, 3.0, 0.01) var root_flare := 0.6:
	set(value):
		root_flare = value
		emit_changed()

## Lean away from vertical, in degrees.
@export_range(0.0, 45.0, 0.1, "suffix:°") var lean := 4.0:
	set(value):
		lean = value
		emit_changed()

## Total bend along the trunk, in degrees.
@export_range(-90.0, 90.0, 0.1, "suffix:°") var trunk_curvature := 6.0:
	set(value):
		trunk_curvature = value
		emit_changed()

## Random kinks along the trunk, in degrees per segment.
@export_range(0.0, 30.0, 0.1, "suffix:°") var trunk_wobble := 3.0:
	set(value):
		trunk_wobble = value
		emit_changed()

@export_range(2, 48, 1) var trunk_segments := 12:
	set(value):
		trunk_segments = value
		emit_changed()

@export_range(3, 32, 1) var trunk_radial_segments := 10:
	set(value):
		trunk_radial_segments = value
		emit_changed()

@export_group("Branches")
## Adds one more level of branches, growing from the current outermost level.
@export_tool_button("Add Branch Level", "Add") var add_level_button := add_branch_level
## Branch levels, each growing from the one before. The first grows from the trunk.
## Or add one by hand: Add Element, then click the empty slot and pick New ArborBranchLevel.
## Replace the whole array to change it (the Inspector does): editing it in place from code
## skips the rebuild.
@export var levels: Array[ArborBranchLevel] = []:
	set(value):
		for level in levels:
			_unwatch(level)
		levels = value
		for level in levels:
			_watch(level)
		emit_changed()

## Branches thinner than this, in metres, are left out.
@export_range(0.0, 0.1, 0.001, "suffix:m") var min_radius := 0.004:
	set(value):
		min_radius = value
		emit_changed()

@export_group("Leaves")
## Gives the tree leaf cards if it has none.
@export_tool_button("Add Leaves", "Add") var add_leaves_button := add_leaves
@export var leaves: ArborLeaves:
	set(value):
		_unwatch(leaves)
		leaves = value
		_watch(leaves)
		emit_changed()

@export_group("Bark")
@export var bark_colour := Color(0.33, 0.25, 0.19):
	set(value):
		bark_colour = value
		emit_changed()

@export var bark_ridge_colour := Color(0.16, 0.12, 0.09):
	set(value):
		bark_ridge_colour = value
		emit_changed()

## How deep the bark's ridges look, from 0 (smooth) to 1.
@export_range(0.0, 1.0, 0.01) var bark_roughness := 0.7:
	set(value):
		bark_roughness = value
		emit_changed()

## Size of one bark texture repeat, in metres.
@export_range(0.05, 4.0, 0.01, "suffix:m") var bark_tile := 0.6:
	set(value):
		bark_tile = value
		emit_changed()

@export_group("Wind")
## How far the whole tree bends with the wind.
@export_range(0.0, 2.0, 0.01) var wind_bend := 0.6:
	set(value):
		wind_bend = value
		emit_changed()

## How far branches sway on their own.
@export_range(0.0, 2.0, 0.01) var wind_sway := 0.4:
	set(value):
		wind_sway = value
		emit_changed()

## How much leaves flutter.
@export_range(0.0, 2.0, 0.01) var wind_flutter := 0.5:
	set(value):
		wind_flutter = value
		emit_changed()

@export_group("Level of detail")
## Detail of the distant version, from 0.1 (sparse) to 1 (same as near).
@export_range(0.1, 1.0, 0.01) var far_detail := 0.35:
	set(value):
		far_detail = value
		emit_changed()


func _init() -> void:
	changed.connect(_on_changed)


## Appends a branch level. The first takes ArborBranchLevel's defaults (main limbs); later
## ones are shorter twigs with fewer branches and less detail than the level they grow from.
func add_branch_level() -> void:
	var level := ArborBranchLevel.new()
	if not levels.is_empty():
		var parent := levels[levels.size() - 1]
		level.length = ADDED_LEVEL_LENGTH
		level.start = ADDED_LEVEL_START
		level.count = maxi(ADDED_LEVEL_MIN_COUNT, parent.count - ADDED_LEVEL_COUNT_DROP)
		level.segments = maxi(MIN_SEGMENTS, parent.segments - ADDED_LEVEL_DETAIL_DROP)
		level.radial_segments = maxi(MIN_RADIAL_SEGMENTS, parent.radial_segments - ADDED_LEVEL_DETAIL_DROP)
	var next := levels.duplicate()
	next.append(level)
	levels = next
	notify_property_list_changed()
	ArborEditor.mark_scene_unsaved()


func add_leaves() -> void:
	if leaves:
		return
	leaves = ArborLeaves.new()
	notify_property_list_changed()
	ArborEditor.mark_scene_unsaved()


## Every setting of the tree, its levels and leaves as one string: two trees with the same
## fingerprint grow the same. Used to tell when baked meshes are out of date.
func fingerprint() -> String:
	_refresh_fingerprints()
	return _fingerprint


## Like fingerprint, but only the settings that change the tree's shape.
func shape_fingerprint() -> String:
	_refresh_fingerprints()
	return _shape_fingerprint


func _refresh_fingerprints() -> void:
	if _fingerprint_revision == revision:
		return
	_fingerprint = _describe(self, [])
	_shape_fingerprint = _describe(self, LOOK_ONLY_PROPERTIES)
	_fingerprint_revision = revision


func _on_changed() -> void:
	revision += 1


func _watch(part: Resource) -> void:
	if part and not part.changed.is_connected(emit_changed):
		part.changed.connect(emit_changed)


func _unwatch(part: Resource) -> void:
	if part and part.changed.is_connected(emit_changed):
		part.changed.disconnect(emit_changed)


static func _describe(value: Variant, skipped: Array[StringName]) -> String:
	if value is Resource:
		var resource: Resource = value
		var parts := PackedStringArray()
		for property in resource.get_property_list():
			var property_name := StringName(property.name)
			if property.usage & PROPERTY_USAGE_STORAGE and property_name not in SKIPPED_PROPERTIES and property_name not in skipped:
				parts.append("%s=%s" % [property_name, _describe(resource.get(property_name), skipped)])
		return "{%s}" % ",".join(parts)
	if value is Array:
		var parts := PackedStringArray()
		for item in value:
			parts.append(_describe(item, skipped))
		return "[%s]" % ",".join(parts)
	return var_to_str(value)
