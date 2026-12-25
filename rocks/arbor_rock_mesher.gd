@tool
class_name ArborRockMesher
extends RefCounted

## Builds one rock: an engine box mesh rounded into a ball, cut by random flat faces, then
## roughened with noise and ledges. The engine smooths the normals and makes the distant
## levels of detail. The base sits at height 0.
## Vertex data the rock shader reads: COLOR.r is height within the lumps, 0 in dents.

## How far out a face can cut: from grazing the ball to this share of its radius.
const SHALLOWEST_CUT := 0.98
const DEEPEST_CUT := 0.5
## Blend between faces at sharpness 0 and 1. Higher is crisper.
const EDGE_BLEND := Vector2(6.0, 60.0)
## Faces seen at a shallower angle than this never cut the point.
const MIN_FACING := 0.05
const LUMP_OCTAVES := 4
## Rounding that makes the box's shared edge points match exactly, so no seams open.
const SNAP := 0.0001
## Share of each layer taken up by the step to the next.
const LEDGE_STEP := 0.3
const LOD_NORMAL_MERGE_DEGREES := 60.0
const LOD_NORMAL_SPLIT_DEGREES := 25.0


static func build(rock: ArborRock, seed_offset: int, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([rock.random_seed, seed_offset])
	var half_size := rock.size * 0.5
	for axis in 3:
		half_size[axis] *= 1.0 + rng.randf_range(-rock.size_variance, rock.size_variance)
	var faces: Array[Plane] = []
	for face in rock.facets:
		var facing := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		faces.append(Plane(facing, lerpf(SHALLOWEST_CUT, rng.randf_range(DEEPEST_CUT, SHALLOWEST_CUT), rock.facet_depth)))
	var ledges := PackedFloat32Array()
	for layer in rock.layers + 1:
		ledges.append(rng.randf_range(-1.0, 1.0))
	var lumps := ArborNoise.fractal(rock.lump_scale, LUMP_OCTAVES, rng.randi())
	var blend := lerpf(EDGE_BLEND.x, EDGE_BLEND.y, rock.sharpness)

	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.0
	box.subdivide_width = rock.detail
	box.subdivide_height = rock.detail
	box.subdivide_depth = rock.detail
	var source := box.get_mesh_arrays()
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var colours := PackedColorArray()
	colours.resize(points.size())
	var floor_height := -half_size.y * (1.0 - rock.flat_base)
	for index in points.size():
		var direction := _even_direction(points[index].snappedf(SNAP))
		var lump := lumps.get_noise_3dv(direction)
		var point := direction * (_cut_radius(direction, faces, blend) + lump * rock.lumpiness)
		var ledge := 1.0 + rock.layering * _ledge_at(point.y, ledges)
		point = Vector3(point.x * ledge, point.y, point.z * ledge) * half_size
		points[index] = Vector3(point.x, maxf(point.y, floor_height) - floor_height, point.z)
		colours[index] = Color(lump * 0.5 + 0.5, 0.0, 0.0)
	return _finish(points, colours, source[Mesh.ARRAY_INDEX], material)


## Box surface to sphere, spreading the grid so squares near the corners aren't squashed.
static func _even_direction(point: Vector3) -> Vector3:
	return Vector3(tan(point.x * PI * 0.25), tan(point.y * PI * 0.25), tan(point.z * PI * 0.25)).normalized()


## Distance to the nearest cut in a direction, with faces blended where they meet.
static func _cut_radius(direction: Vector3, faces: Array[Plane], blend: float) -> float:
	var total := exp(-blend)
	for face in faces:
		var facing := direction.dot(face.normal)
		if facing > MIN_FACING:
			total += exp(-blend * face.d / facing)
	return -log(total) / blend


## How far the layer at a height juts out, from -1 to 1, stepping quickly between layers.
static func _ledge_at(height: float, ledges: PackedFloat32Array) -> float:
	var layer := clampf(height * 0.5 + 0.5, 0.0, 1.0) * (ledges.size() - 1)
	var below := mini(int(layer), ledges.size() - 2)
	return lerpf(ledges[below], ledges[below + 1], smoothstep(1.0 - LEDGE_STEP, 1.0, layer - below))


static func _finish(points: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	# Joins the box's six sides into one closed surface.
	tool.index()
	tool.optimize_indices_for_cache()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays(), [], {}, material)
	importer.generate_lods(LOD_NORMAL_MERGE_DEGREES, LOD_NORMAL_SPLIT_DEGREES, [])
	return importer.get_mesh()
