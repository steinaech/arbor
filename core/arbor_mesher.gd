@tool
class_name ArborMesher
extends RefCounted

## Turns a grown skeleton into meshes: bark tubes and leaf cards, with the wind data the
## shaders read packed into each vertex:
## - UV2.x: height up the tree, 0 at the base and 1 at the top (the whole-tree bend).
## - UV2.y: branch sway weight, in levels (0 on the trunk, rising toward the twig tips).
## - COLOR.r: sway phase, COLOR.g: leaf flutter weight, COLOR.b: leaf colour variant.

const SURFACE_BARK := 0
const SURFACE_LEAVES := 1
## The far mesh keeps every this many rings along each branch.
const FAR_RING_STRIDE := 2
const MIN_RADIAL_SEGMENTS := 3
## Leaf cards fan out from their branch by an angle between these, in degrees.
const LEAF_SPREAD_DEGREES := Vector2(20.0, 70.0)
## Salt mixed into a branch's seed for its leaves, so leaves and branches draw different numbers.
const LEAF_SEED_SALT := 7919
const MIN_CROWN_SIZE := 0.01
## Most leaf cards one mesh may have; further cards are left out.
const MAX_LEAF_CARDS := 40000


## Builds the near and far meshes of one tree.
static func build(tree: ArborTree, seed_offset := 0) -> ArborTreeMeshes:
	var branches := ArborGenerator.grow(tree, seed_offset)
	var trunk := branches[0]
	var meshes := ArborTreeMeshes.new()
	meshes.trunk_height = trunk.length()
	meshes.trunk_radius = trunk.radius_at(ArborGenerator.ROOT_FLARE_HEIGHT)
	meshes.source = "%s#%d" % [tree.fingerprint(), seed_offset]
	var top := 0.0
	for branch in branches:
		for point in branch.points:
			top = maxf(top, point.y)
	var materials := ArborMaterials.for_tree(tree)
	meshes.near_mesh = _build_mesh(tree, branches, top, materials, 1.0)
	meshes.far_mesh = _build_mesh(tree, branches, top, materials, tree.far_detail)
	meshes.over_budget = branches.size() >= ArborGenerator.MAX_BRANCHES or _leaf_card_estimate(tree, branches) > MAX_LEAF_CARDS
	return meshes


static func _leaf_card_estimate(tree: ArborTree, branches: Array[ArborBranch]) -> int:
	if tree.leaves == null or not tree.leaves.enabled:
		return 0
	var first_level := maxi(0, branches[branches.size() - 1].level - tree.leaves.levels + 1)
	var total := 0
	for branch in branches:
		if branch.level >= first_level:
			total += roundi(branch.length() * (1.0 - tree.leaves.start) * tree.leaves.per_metre)
	return total


static func _build_mesh(tree: ArborTree, branches: Array[ArborBranch], top: float, materials: Array[Material], detail: float) -> ArrayMesh:
	var far := detail < 1.0
	var deepest := branches[branches.size() - 1].level
	var bark := ArborSurface.new()
	for branch in branches:
		# The far mesh drops the finest twigs; their leaves still show.
		if far and deepest >= 2 and branch.level == deepest:
			continue
		var radial := maxi(MIN_RADIAL_SEGMENTS, roundi(branch.radial_segments * detail))
		_add_tube(bark, tree, branch, top, radial, FAR_RING_STRIDE if far else 1)
	var mesh := ArrayMesh.new()
	bark.commit(mesh, materials[SURFACE_BARK])
	if tree.leaves and tree.leaves.enabled:
		var foliage := ArborSurface.new()
		_add_leaves(foliage, tree, branches, top, deepest, detail)
		foliage.commit(mesh, materials[SURFACE_LEAVES])
	return mesh


## A tube along the branch, capped at the tip. U wraps around in whole bark tiles, V runs
## along the length in metres over the tile size.
static func _add_tube(surface: ArborSurface, tree: ArborTree, branch: ArborBranch, top: float, radial: int, stride: int) -> void:
	var rings := PackedInt32Array()
	for index in range(0, branch.points.size() - 1, stride):
		rings.append(index)
	rings.append(branch.points.size() - 1)
	var tiles_around := maxi(1, roundi(TAU * branch.radii[0] / tree.bark_tile))
	var length := maxf(branch.length(), MIN_CROWN_SIZE)
	var frame_normal := ArborGenerator.perpendicular(_ring_direction(branch, rings[0]))
	var previous_direction := _ring_direction(branch, rings[0])
	var first_vertex := surface.vertex_count()
	for ring in rings:
		var direction := _ring_direction(branch, ring)
		# Parallel transport: turn the frame only as much as the branch turns, so it never twists.
		frame_normal = Quaternion(previous_direction, direction) * frame_normal if not previous_direction.is_equal_approx(direction) else frame_normal
		frame_normal = (frame_normal - direction * frame_normal.dot(direction)).normalized()
		previous_direction = direction
		var frame_side := direction.cross(frame_normal)
		var share := branch.distances[ring] / length
		var sway := branch.sway_at(share)
		var data := Color(branch.phase_at(share), 0.0, 0.0, 1.0)
		for side in radial + 1:
			var angle := TAU * side / radial
			var normal := frame_normal * cos(angle) + frame_side * sin(angle)
			var around := -frame_normal * sin(angle) + frame_side * cos(angle)
			var position := branch.points[ring] + normal * branch.radii[ring]
			surface.add_vertex(position, normal, around, Vector2(float(side) / radial * tiles_around, branch.distances[ring] / tree.bark_tile),
					Vector2(_height_weight(position, top), sway), data)
	for ring_index in rings.size() - 1:
		var row := first_vertex + ring_index * (radial + 1)
		var next_row := row + radial + 1
		for side in radial:
			surface.add_quad(row + side, next_row + side, next_row + side + 1, row + side + 1)
	var last_row := first_vertex + (rings.size() - 1) * (radial + 1)
	_add_tip_cap(surface, tree, branch, top, last_row, radial)


static func _add_tip_cap(surface: ArborSurface, tree: ArborTree, branch: ArborBranch, top: float, row: int, radial: int) -> void:
	var last := branch.points.size() - 1
	var direction := _ring_direction(branch, last)
	var tip := branch.points[last] + direction * branch.radii[last]
	var tip_vertex := surface.vertex_count()
	surface.add_vertex(tip, direction, ArborGenerator.perpendicular(direction), Vector2(0.5, (branch.length() + branch.radii[last]) / tree.bark_tile),
			Vector2(_height_weight(tip, top), branch.sway_at(1.0)), Color(branch.phase_end, 0.0, 0.0, 1.0))
	for side in radial:
		surface.add_triangle(row + side, tip_vertex, row + side + 1)


## Leaf cards along the outermost levels. Cards are placed first so their normals can bend
## toward the outside of the whole crown.
static func _add_leaves(surface: ArborSurface, tree: ArborTree, branches: Array[ArborBranch], top: float, deepest: int, detail: float) -> void:
	var leaves := tree.leaves
	var first_level := maxi(0, deepest - leaves.levels + 1)
	# Fewer, bigger cards keep the far crown about as full as the near one.
	var far_scale := sqrt(1.0 / detail)
	var cards: Array[Dictionary] = []
	var crown := AABB()
	var crown_started := false
	for branch in branches:
		if branch.level < first_level:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([branch.random_seed, LEAF_SEED_SALT])
		var count := roundi(branch.length() * (1.0 - leaves.start) * leaves.per_metre)
		if cards.size() >= MAX_LEAF_CARDS:
			break
		for index in count:
			# Every card draws all its numbers, kept or not, so the far mesh is a subset of the near.
			var share := lerpf(leaves.start, 1.0, (index + rng.randf()) / count)
			var keep := rng.randf() < detail
			var size_noise := rng.randf_range(-leaves.size_variance, leaves.size_variance)
			var spread := deg_to_rad(rng.randf_range(LEAF_SPREAD_DEGREES.x, LEAF_SPREAD_DEGREES.y))
			var spin := rng.randf() * TAU
			var roll := rng.randf() * TAU
			var tint := rng.randf()
			if not keep:
				continue
			var stem := branch.point_at(share)
			var direction := branch.direction_at(share)
			var side := ArborGenerator.perpendicular(direction).rotated(direction, spin)
			var up := (direction * cos(spread) + side * sin(spread)).normalized()
			up = (up + Vector3.DOWN * sin(deg_to_rad(leaves.droop))).normalized()
			var facing := ArborGenerator.perpendicular(up).rotated(up, roll)
			var skyward := Vector3.UP - up * up.dot(Vector3.UP)
			if skyward.length() > MIN_CROWN_SIZE:
				skyward = skyward.normalized()
				if facing.dot(skyward) < 0.0:
					facing = -facing
				facing = facing.slerp(skyward, leaves.face_up).normalized()
			var width := leaves.size * (1.0 + size_noise) * far_scale
			cards.append({
				"stem": stem, "up": up, "facing": facing, "width": width, "height": width * leaves.aspect,
				"sway": branch.sway_at(share), "phase": branch.phase_at(share), "tint": tint,
			})
			crown = crown.expand(stem) if crown_started else AABB(stem, Vector3.ZERO)
			crown_started = true
	var centre := crown.get_center()
	var half := crown.size * 0.5
	half = Vector3(maxf(half.x, MIN_CROWN_SIZE), maxf(half.y, MIN_CROWN_SIZE), maxf(half.z, MIN_CROWN_SIZE))
	for card in cards:
		_add_card(surface, card, centre, half, top, leaves.crown_normals)


static func _add_card(surface: ArborSurface, card: Dictionary, centre: Vector3, half: Vector3, top: float, crown_normals: float) -> void:
	var up: Vector3 = card.up
	var facing: Vector3 = card.facing
	var across := up.cross(facing).normalized()
	var stem: Vector3 = card.stem
	var half_width: float = card.width * 0.5
	var height: float = card.height
	var corners := [stem - across * half_width, stem + across * half_width,
			stem + across * half_width + up * height, stem - across * half_width + up * height]
	var uvs := [Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)]
	var flutter := [0.0, 0.0, 1.0, 1.0]
	# Pick the card's outward side once, from its middle, so all four corners agree.
	var middle := stem + up * height * 0.5
	var card_normal := facing if facing.dot(_crown_direction(middle, centre, half)) >= 0.0 else -facing
	var first := surface.vertex_count()
	for corner_index in corners.size():
		var corner: Vector3 = corners[corner_index]
		var normal := card_normal.lerp(_crown_direction(corner, centre, half), crown_normals).normalized()
		surface.add_vertex(corner, normal, across, uvs[corner_index], Vector2(_height_weight(corner, top), card.sway),
				Color(card.phase, flutter[corner_index], card.tint, 1.0))
	# Wound so the face looks along `facing`; the shader draws both sides.
	surface.add_quad(first, first + 3, first + 2, first + 1)


## Direction from the crown's centre out through a point, treating the crown as an ellipsoid.
static func _crown_direction(position: Vector3, centre: Vector3, half: Vector3) -> Vector3:
	return ((position - centre) / half).normalized()


## Average direction of the segments either side of a point.
static func _ring_direction(branch: ArborBranch, index: int) -> Vector3:
	var last := branch.points.size() - 1
	var before := branch.points[index] - branch.points[maxi(index - 1, 0)]
	var after := branch.points[mini(index + 1, last)] - branch.points[index]
	var direction := before.normalized() + after.normalized()
	return direction.normalized() if direction.length() > MIN_CROWN_SIZE else after.normalized()


static func _height_weight(position: Vector3, top: float) -> float:
	return clampf(position.y / maxf(top, MIN_CROWN_SIZE), 0.0, 1.0)
