@tool
class_name ArborImpostor
extends RefCounted

## Turns a tree into one card for far away: pictures of its colour and normals from all around,
## and a shader that shows the nearest one. Taking the pictures needs a graphics card, so this
## works in the editor but not headless.

const IMPOSTOR_SHADER := preload("res://addons/arbor/shaders/arbor_impostor.gdshader")
const BAKE_SHADER := preload("res://addons/arbor/shaders/arbor_impostor_bake.gdshader")
const GRID := Vector2i(4, 4)
## Pixels across one picture in the finished texture.
const VIEW_SIZE := 256
## Pictures are taken this many times larger, then shrunk, to smooth their edges.
const OVERSAMPLING := 4
## Empty border around the tree in each picture, as a share of its size.
const MARGIN := 0.03
const NO_RENDERER := "ArborImpostor: pictures need a graphics card, so not in headless mode."
const LEAF_TEXTURE_PARAMETER := &"leaf_texture"
const COPIED_PARAMETERS: Array[StringName] = [&"colour", &"colour_variant", &"leaf_texture",
	&"bark_colour", &"ridge_colour", &"ridge_depth", &"bark_noise"]


## The card for a tree mesh made by ArborMesher, or null without a renderer. Takes a few frames;
## `host` is any node in the tree.
static func build(mesh: ArrayMesh, host: Node) -> ArrayMesh:
	if DisplayServer.get_name() == "headless":
		push_error(NO_RENDERER)
		return null
	var frame := _frame_around(mesh)
	var materials := _bake_materials(mesh)
	var colours := await _photograph(mesh, materials, frame, false, host)
	var normals := await _photograph(mesh, materials, frame, true, host)
	var material := ShaderMaterial.new()
	material.shader = IMPOSTOR_SHADER
	material.set_shader_parameter(&"colour_views", _finish(colours, Image.COMPRESS_SOURCE_SRGB))
	material.set_shader_parameter(&"normal_views", _finish(normals, Image.COMPRESS_SOURCE_GENERIC))
	material.set_shader_parameter(&"grid", GRID)
	for surface in mesh.get_surface_count():
		var translucency: Variant = (mesh.surface_get_material(surface) as ShaderMaterial).get_shader_parameter(&"translucency")
		if translucency != null:
			material.set_shader_parameter(&"translucency", translucency)
	return _card(frame, material)


## What each picture shows: x is half its width, y its bottom and z its top, in metres.
static func _frame_around(mesh: ArrayMesh) -> Vector3:
	var reach := 0.0
	for surface in mesh.get_surface_count():
		for vertex: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			reach = maxf(reach, Vector2(vertex.x, vertex.z).length())
	var bounds := mesh.get_aabb()
	var margin := bounds.size.y * MARGIN
	return Vector3(reach + margin, bounds.position.y - margin, bounds.end.y + margin)


static func _bake_materials(mesh: ArrayMesh) -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = []
	for surface in mesh.get_surface_count():
		var original: ShaderMaterial = mesh.surface_get_material(surface)
		var material := ShaderMaterial.new()
		material.shader = BAKE_SHADER
		for parameter in COPIED_PARAMETERS:
			var value: Variant = original.get_shader_parameter(parameter)
			if value != null:
				material.set_shader_parameter(parameter, value)
		material.set_shader_parameter(&"is_leaf", original.get_shader_parameter(LEAF_TEXTURE_PARAMETER) != null)
		materials.append(material)
	return materials


## Every side of the tree on one sheet, in a grid.
static func _photograph(mesh: ArrayMesh, materials: Array[ShaderMaterial], frame: Vector3, shows_normals: bool, host: Node) -> Image:
	var size := VIEW_SIZE * OVERSAMPLING
	var studio := SubViewport.new()
	studio.size = Vector2i(size, size)
	studio.own_world_3d = true
	studio.transparent_bg = true
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var stage := Node3D.new()
	var tree := MeshInstance3D.new()
	tree.mesh = mesh
	for surface in materials.size():
		materials[surface].set_shader_parameter(&"shows_normals", shows_normals)
		tree.set_surface_override_material(surface, materials[surface])
	# Pictures are square and trees are not: the card stretches them back.
	var height := frame.z - frame.y
	stage.scale = Vector3(0.5 / frame.x, 1.0 / height, 0.5 / frame.x)
	stage.add_child(tree)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	camera.position = Vector3(0.0, (frame.y + frame.z) * 0.5 / height, 2.0)
	studio.add_child(stage)
	studio.add_child(camera)
	host.add_child(studio)
	var sheet := Image.create_empty(VIEW_SIZE * GRID.x, VIEW_SIZE * GRID.y, false, Image.FORMAT_RGBA8)
	var views := GRID.x * GRID.y
	for view in views:
		tree.rotation.y = -TAU * view / views
		if tree.is_physics_interpolated():
			tree.reset_physics_interpolation()
		# The first frame may still show the last view.
		for wait in 2:
			await RenderingServer.frame_post_draw
		var picture := studio.get_texture().get_image()
		picture.convert(Image.FORMAT_RGBA8)
		# Carries colour past the edges, so shrinking doesn't mix in the black behind the tree.
		picture.fix_alpha_edges()
		picture.resize(VIEW_SIZE, VIEW_SIZE, Image.INTERPOLATE_BILINEAR if OVERSAMPLING == 1 else Image.INTERPOLATE_TRILINEAR)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), Vector2i(view % GRID.x, view / GRID.x) * VIEW_SIZE)
	studio.queue_free()
	return sheet


static func _finish(sheet: Image, source: Image.CompressSource) -> ImageTexture:
	sheet.fix_alpha_edges()
	sheet.generate_mipmaps()
	sheet.compress(Image.COMPRESS_S3TC, source)
	return ImageTexture.create_from_image(sheet)


static func _card(frame: Vector3, material: ShaderMaterial) -> ArrayMesh:
	var surface := ArborSurface.new()
	for corner: Vector2 in [Vector2(0.0, 1.0), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0)]:
		var position := Vector3(lerpf(-frame.x, frame.x, corner.x), lerpf(frame.z, frame.y, corner.y), 0.0)
		surface.add_vertex(position, Vector3.BACK, Vector3.RIGHT, corner, Vector2.ZERO, Color.WHITE)
	surface.add_quad(0, 1, 2, 3)
	var mesh := ArrayMesh.new()
	surface.commit(mesh, material)
	mesh.custom_aabb = AABB(Vector3(-frame.x, frame.y, -frame.x), Vector3(frame.x * 2.0, frame.z - frame.y, frame.x * 2.0))
	return mesh
