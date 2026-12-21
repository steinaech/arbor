@tool
class_name ArborBranchLevel
extends Resource

## One level of branching: how many branches grow from each branch of the level below (the
## trunk for the first level), where, at what angle, how long and how they bend.

@export_group("Count and placement")
## Branches per parent branch.
@export_range(0, 200, 1) var count := 12:
	set(value):
		count = value
		emit_changed()

## Random spread of the count, as a share of it.
@export_range(0.0, 1.0, 0.01) var count_variance := 0.2:
	set(value):
		count_variance = value
		emit_changed()

## Where along the parent the first branch grows, from 0 (base) to 1 (tip).
@export_range(0.0, 1.0, 0.01) var start := 0.3:
	set(value):
		start = value
		emit_changed()

## Where along the parent the last branch grows.
@export_range(0.0, 1.0, 0.01) var end := 0.95:
	set(value):
		end = value
		emit_changed()

## Turn around the parent between one branch and the next, in degrees. 137.5 spreads them evenly.
@export_range(0.0, 360.0, 0.1, "suffix:°") var spiral := 137.5:
	set(value):
		spiral = value
		emit_changed()

@export_range(0.0, 180.0, 0.1, "suffix:°") var spiral_variance := 20.0:
	set(value):
		spiral_variance = value
		emit_changed()

@export_group("Size")
## Length as a share of the parent's length.
@export_range(0.01, 2.0, 0.01) var length := 0.45:
	set(value):
		length = value
		emit_changed()

@export_range(0.0, 1.0, 0.01) var length_variance := 0.2:
	set(value):
		length_variance = value
		emit_changed()

## Length multiplier by position along the parent (x 0 base, 1 tip). Falling toward 1 makes a
## cone, like a conifer. Empty keeps every branch at full length.
@export var length_along_parent: Curve:
	set(value):
		_rewatch(length_along_parent, value)
		length_along_parent = value
		emit_changed()

## Base radius as a share of the parent's radius where it grows.
@export_range(0.05, 1.0, 0.01) var radius_ratio := 0.55:
	set(value):
		radius_ratio = value
		emit_changed()

## Radius at the tip as a share of the base radius.
@export_range(0.0, 1.0, 0.01) var tip_radius := 0.15:
	set(value):
		tip_radius = value
		emit_changed()

@export_group("Direction")
## Angle away from the parent, in degrees. 90 grows straight out.
@export_range(0.0, 180.0, 0.1, "suffix:°") var angle := 50.0:
	set(value):
		angle = value
		emit_changed()

@export_range(0.0, 90.0, 0.1, "suffix:°") var angle_variance := 10.0:
	set(value):
		angle_variance = value
		emit_changed()

## Angle by position along the parent, added to angle, in degrees (x 0 base, 1 tip). Empty adds none.
@export var angle_along_parent: Curve:
	set(value):
		_rewatch(angle_along_parent, value)
		angle_along_parent = value
		emit_changed()

## Total bend along the branch, in degrees.
@export_range(-180.0, 180.0, 0.1, "suffix:°") var curvature := 10.0:
	set(value):
		curvature = value
		emit_changed()

@export_range(0.0, 180.0, 0.1, "suffix:°") var curvature_variance := 10.0:
	set(value):
		curvature_variance = value
		emit_changed()

## Pull toward the ground over the branch's length. Negative grows toward the light.
@export_range(-2.0, 2.0, 0.01) var gravity := 0.1:
	set(value):
		gravity = value
		emit_changed()

## Random kinks along the branch, in degrees per segment.
@export_range(0.0, 45.0, 0.1, "suffix:°") var wobble := 4.0:
	set(value):
		wobble = value
		emit_changed()

@export_group("Mesh")
## Segments along the branch.
@export_range(1, 32, 1) var segments := 6:
	set(value):
		segments = value
		emit_changed()

## Sides around the branch.
@export_range(3, 24, 1) var radial_segments := 6:
	set(value):
		radial_segments = value
		emit_changed()


## Length multiplier for a branch growing at a share of its parent's length.
func length_scale_at(share: float) -> float:
	return length_along_parent.sample(share) if length_along_parent else 1.0


## Extra angle, in degrees, for a branch growing at a share of its parent's length.
func angle_offset_at(share: float) -> float:
	return angle_along_parent.sample(share) if angle_along_parent else 0.0


## Passes a curve's own edits on as edits to this level, so the tree rebuilds.
func _rewatch(old_curve: Curve, new_curve: Curve) -> void:
	if old_curve and old_curve.changed.is_connected(emit_changed):
		old_curve.changed.disconnect(emit_changed)
	if new_curve and not new_curve.changed.is_connected(emit_changed):
		new_curve.changed.connect(emit_changed)
