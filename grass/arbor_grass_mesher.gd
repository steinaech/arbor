@tool
class_name ArborGrassMesher
extends RefCounted

## Builds one tuft: tapering blades rooted around the origin, arching outward.
## Vertex data the grass shader reads:
##   UV.y    share of the way up the blade
##   UV2.x   how far wind moves the vertex, in metres per unit of lean
##   COLOR.r blade shade, COLOR.g flutter phase

const HALF := 0.5
## Blades narrow slowly at first, then quickly to a point.
const TAPER_POWER := 2.0
## A blade leaves the ground upright and does this share of its arch by halfway.
const ARCH_POWER := 1.5
## Edge normals turn outward this much, so a flat blade shades as if folded.
const EDGE_ROUNDING := 0.5
const OUTWARD_SPREAD := 0.9


static func build(grass: ArborGrass, blade_count: int, segments: int, width_scale: float, material: Material) -> ArrayMesh:
	var surface := ArborSurface.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = grass.random_seed
	for blade in blade_count:
		_add_blade(surface, grass, rng, segments, width_scale)
	var mesh := ArrayMesh.new()
	surface.commit(mesh, material)
	return mesh


static func _add_blade(surface: ArborSurface, grass: ArborGrass, rng: RandomNumberGenerator, segments: int, width_scale: float) -> void:
	var around := rng.randf() * TAU
	var root := Vector3(cos(around), 0.0, sin(around)) * grass.radius * sqrt(rng.randf())
	var heading := around + rng.randf_range(-OUTWARD_SPREAD, OUTWARD_SPREAD)
	var outward := Vector3(cos(heading), 0.0, sin(heading))
	var side := outward.cross(Vector3.UP)
	var length := grass.height * (1.0 - grass.height_variance * rng.randf())
	var arch := deg_to_rad(grass.arch * (1.0 - grass.arch_variance * rng.randf()))
	var half_width := grass.width * width_scale * HALF
	var colour := Color(rng.randf(), rng.randf(), 0.0)
	var point := root
	var previous_left := -1
	for ring in segments + 1:
		var share := float(ring) / segments
		var tilt := arch * pow(share, ARCH_POWER)
		var along := Vector3.UP * cos(tilt) + outward * sin(tilt)
		if ring > 0:
			# Step along the middle of the segment, so few segments still reach as far as many.
			var step_tilt := arch * pow((ring - 0.5) / segments, ARCH_POWER)
			point += (Vector3.UP * cos(step_tilt) + outward * sin(step_tilt)) * length / segments
		var normal := side.cross(along).normalized()
		var wind_reach := Vector2(share * share * length, 0.0)
		var first := surface.vertex_count()
		if ring == segments:
			surface.add_vertex(point, normal, side, Vector2(0.5, 1.0), wind_reach, colour)
			surface.add_triangle(previous_left, first, previous_left + 1)
			return
		var reach := side * half_width * (1.0 - pow(share, TAPER_POWER))
		surface.add_vertex(point - reach, (normal - side * EDGE_ROUNDING).normalized(), side, Vector2(0.0, share), wind_reach, colour)
		surface.add_vertex(point + reach, (normal + side * EDGE_ROUNDING).normalized(), side, Vector2(1.0, share), wind_reach, colour)
		if ring > 0:
			surface.add_quad(previous_left, first, first + 1, previous_left + 1)
		previous_left = first
