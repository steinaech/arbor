@tool
class_name ArborSurface
extends RefCounted

## Collects the vertices and triangles of one mesh surface, then adds it to an ArrayMesh.
## Triangles follow Godot's front-face winding: clockwise seen from the front.

var _positions := PackedVector3Array()
var _normals := PackedVector3Array()
var _tangents := PackedFloat32Array()
var _uvs := PackedVector2Array()
var _uv2s := PackedVector2Array()
var _colours := PackedColorArray()
var _indices := PackedInt32Array()


func vertex_count() -> int:
	return _positions.size()


## tangent points along increasing U; the bitangent follows the normal-tangent cross product.
func add_vertex(position: Vector3, normal: Vector3, tangent: Vector3, uv: Vector2, uv2: Vector2, colour: Color) -> void:
	_positions.append(position)
	_normals.append(normal)
	_tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
	_uvs.append(uv)
	_uv2s.append(uv2)
	_colours.append(colour)


func add_triangle(a: int, b: int, c: int) -> void:
	_indices.append_array([a, b, c])


## Two triangles: a-b-c and a-c-d.
func add_quad(a: int, b: int, c: int, d: int) -> void:
	_indices.append_array([a, b, c, a, c, d])


func commit(mesh: ArrayMesh, material: Material) -> void:
	if _indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _positions
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TANGENT] = _tangents
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2s
	arrays[Mesh.ARRAY_COLOR] = _colours
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
