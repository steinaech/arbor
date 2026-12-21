@tool
class_name ArborGenerator
extends RefCounted

## Grows a tree skeleton from an ArborTree: the trunk, then each branch level in turn. Pure
## data with no nodes, so it runs the same in the editor and in game.

## Share of the trunk's height the root flare fades over.
const ROOT_FLARE_HEIGHT := 0.1
## Random shift of a branch along its parent, in branch spacings.
const PLACEMENT_JITTER := 0.35
## A child is never thicker than this share of its parent where it grows.
const MAX_CHILD_RADIUS := 0.9
const MIN_BRANCH_LENGTH := 0.02
## Most branches one tree may have. Growth stops here so a runaway setting can't freeze the
## editor; ArborTree3D warns when a tree hits it.
const MAX_BRANCHES := 8000
## Below this, a direction counts as vertical when working out a bend axis.
const VERTICAL_EPSILON := 0.001


static func grow(tree: ArborTree, seed_offset := 0) -> Array[ArborBranch]:
	var branches: Array[ArborBranch] = []
	var trunk := _grow_trunk(tree, hash([tree.random_seed, seed_offset]))
	branches.append(trunk)
	var parents: Array[ArborBranch] = [trunk]
	for level_index in tree.levels.size():
		var settings := tree.levels[level_index]
		if settings == null:
			break
		var room := MAX_BRANCHES - branches.size()
		var children: Array[ArborBranch] = []
		for parent in parents:
			if children.size() >= room:
				break
			children.append_array(_grow_children(tree, settings, parent, level_index + 1))
		children.resize(mini(children.size(), room))
		if children.is_empty():
			break
		branches.append_array(children)
		parents = children
	return branches


## Any vector at right angles to the given one.
static func perpendicular(direction: Vector3) -> Vector3:
	var reference := Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT
	return direction.cross(reference).normalized()


static func _grow_trunk(tree: ArborTree, random_seed: int) -> ArborBranch:
	var rng := _rng(random_seed)
	var trunk := ArborBranch.new()
	trunk.random_seed = random_seed
	trunk.radial_segments = tree.trunk_radial_segments
	trunk.phase_start = rng.randf()
	trunk.phase_end = trunk.phase_start
	var azimuth := rng.randf() * TAU
	var lean_axis := Vector3(cos(azimuth), 0.0, sin(azimuth))
	var direction := Vector3.UP.rotated(lean_axis, deg_to_rad(tree.lean))
	var height := tree.height * (1.0 + rng.randf_range(-tree.height_variance, tree.height_variance))
	_grow_line(trunk, Vector3.ZERO, direction, height, tree.trunk_segments,
			tree.trunk_curvature, tree.trunk_wobble, 0.0, lean_axis, rng)
	for index in trunk.points.size():
		var share := trunk.distances[index] / height
		var flare := pow(maxf(0.0, 1.0 - share / ROOT_FLARE_HEIGHT), 2.0)
		trunk.radii.append(tree.trunk_radius * lerpf(1.0, tree.trunk_tip_radius, share) * (1.0 + tree.root_flare * flare))
	return trunk


static func _grow_children(tree: ArborTree, settings: ArborBranchLevel, parent: ArborBranch, level: int) -> Array[ArborBranch]:
	var children: Array[ArborBranch] = []
	var rng := _rng(hash([parent.random_seed, level]))
	var count := roundi(settings.count * (1.0 + rng.randf_range(-settings.count_variance, settings.count_variance)))
	if count <= 0:
		return children
	var spacing := (settings.end - settings.start) / count
	var azimuth := rng.randf() * TAU
	for index in count:
		# Draw every random number up front so skipping a branch leaves the others unchanged.
		var share := clampf(settings.start + spacing * (index + 0.5 + rng.randf_range(-PLACEMENT_JITTER, PLACEMENT_JITTER)), 0.0, 1.0)
		azimuth += deg_to_rad(settings.spiral + rng.randf_range(-settings.spiral_variance, settings.spiral_variance))
		var length_noise := rng.randf_range(-settings.length_variance, settings.length_variance)
		var angle_noise := rng.randf_range(-settings.angle_variance, settings.angle_variance)
		var child_seed := hash([parent.random_seed, level, index])
		var parent_radius := parent.radius_at(share)
		var radius := minf(parent_radius * settings.radius_ratio, parent_radius * MAX_CHILD_RADIUS)
		var length := parent.length() * settings.length * settings.length_scale_at(share) * (1.0 + length_noise)
		if radius < tree.min_radius or length < MIN_BRANCH_LENGTH:
			continue
		var tangent := parent.direction_at(share)
		var outward := perpendicular(tangent).rotated(tangent, azimuth)
		var angle := deg_to_rad(settings.angle + settings.angle_offset_at(share) + angle_noise)
		var direction := (tangent * cos(angle) + outward * sin(angle)).normalized()
		children.append(_grow_branch(settings, parent, share, level, child_seed, direction, length, radius))
	return children


static func _grow_branch(settings: ArborBranchLevel, parent: ArborBranch, share: float, level: int,
		random_seed: int, direction: Vector3, length: float, radius: float) -> ArborBranch:
	var rng := _rng(random_seed)
	var branch := ArborBranch.new()
	branch.level = level
	branch.random_seed = random_seed
	branch.radial_segments = settings.radial_segments
	branch.phase_start = parent.phase_at(share)
	branch.phase_end = rng.randf()
	branch.sway_base = parent.sway_at(share)
	var curvature := settings.curvature + rng.randf_range(-settings.curvature_variance, settings.curvature_variance)
	_grow_line(branch, parent.point_at(share), direction, length, settings.segments,
			curvature, settings.wobble, settings.gravity, perpendicular(direction), rng)
	for index in branch.points.size():
		branch.radii.append(radius * lerpf(1.0, settings.tip_radius, branch.distances[index] / length))
	return branch


## Fills a branch's points and distances: a line that bends by curvature degrees in total
## (positive lifts it), sags with gravity and kinks randomly by up to wobble degrees per step.
## fallback_axis is the bend axis while the line points straight up or down.
static func _grow_line(branch: ArborBranch, start: Vector3, direction: Vector3, length: float, segments: int,
		curvature: float, wobble: float, gravity: float, fallback_axis: Vector3, rng: RandomNumberGenerator) -> void:
	var step := length / segments
	var bend_step := deg_to_rad(curvature) / segments
	var point := start
	branch.points.append(point)
	branch.distances.append(0.0)
	for index in segments:
		point += direction * step
		branch.points.append(point)
		branch.distances.append(step * (index + 1))
		var bend_axis := direction.cross(Vector3.UP)
		bend_axis = fallback_axis if bend_axis.length() < VERTICAL_EPSILON else bend_axis.normalized()
		direction = direction.rotated(bend_axis, bend_step)
		var kink_axis := perpendicular(direction).rotated(direction, rng.randf() * TAU)
		direction = direction.rotated(kink_axis, deg_to_rad(rng.randf_range(-wobble, wobble)))
		direction = (direction + Vector3.DOWN * gravity / segments).normalized()


static func _rng(random_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	return rng
