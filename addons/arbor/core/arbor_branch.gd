@tool
class_name ArborBranch
extends RefCounted

## One grown branch (or the trunk): a polyline with a radius at every point, plus what the
## wind shader needs to move it.

## 0 for the trunk, 1 for branches on the trunk, and so on.
var level := 0
## Seeds this branch's own random choices, so editing one level leaves the others in place.
var random_seed := 0
var points := PackedVector3Array()
var radii := PackedFloat32Array()
## Distance from the base to each point, in metres.
var distances := PackedFloat32Array()
var radial_segments := 6
## Sway phase (0–1) where the branch starts. It matches the parent's phase there, so a
## branch never pulls away from its parent as they move.
var phase_start := 0.0
## Sway phase at the tip: the branch's own, so neighbouring branches move out of step.
var phase_end := 0.0
## How much the branch already sways with its parents where it starts, in levels.
var sway_base := 0.0


func length() -> float:
	return distances[distances.size() - 1] if not distances.is_empty() else 0.0


func point_at(share: float) -> Vector3:
	var located := _locate(share)
	return points[int(located.x)].lerp(points[int(located.x) + 1], located.y)


func radius_at(share: float) -> float:
	var located := _locate(share)
	return lerpf(radii[int(located.x)], radii[int(located.x) + 1], located.y)


func direction_at(share: float) -> Vector3:
	var located := _locate(share)
	return (points[int(located.x) + 1] - points[int(located.x)]).normalized()


func phase_at(share: float) -> float:
	return lerpf(phase_start, phase_end, clampf(share, 0.0, 1.0))


## Sway weight (in levels) at a share of the length. The trunk only bends as a whole.
func sway_at(share: float) -> float:
	return 0.0 if level == 0 else sway_base + clampf(share, 0.0, 1.0)


## Segment index and blend inside it for a share of the length.
func _locate(share: float) -> Vector2:
	var target := clampf(share, 0.0, 1.0) * length()
	for index in points.size() - 1:
		if distances[index + 1] >= target:
			var span := distances[index + 1] - distances[index]
			return Vector2(index, (target - distances[index]) / span if span > 0.0 else 0.0)
	return Vector2(points.size() - 2, 1.0)
