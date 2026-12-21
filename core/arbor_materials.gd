@tool
class_name ArborMaterials
extends RefCounted

## Bark and leaf materials for each tree resource, shared by every tree node that uses it
## so they draw in the same batches. Edits update the materials in place; the leaf texture
## is only redrawn when a setting it depends on changes.

const BARK_SHADER := preload("res://addons/arbor/shaders/arbor_bark.gdshader")
const LEAF_SHADER := preload("res://addons/arbor/shaders/arbor_leaf.gdshader")
const BARK_TEXTURE_SIZE := 256
const BARK_NOISE_FREQUENCY := 0.03
const BARK_NOISE_OCTAVES := 4
const BARK_BUMP_STRENGTH := 6.0

## Tree resource instance id -> {"tree" (weak), "bark", "leaf", "leaf_look"}. Entries whose
## tree is gone are dropped whenever a new tree is added.
static var _cache := {}
static var _bark_noise: NoiseTexture2D
static var _bark_normal: NoiseTexture2D


## [bark, leaf] materials for a tree, with its current settings.
static func for_tree(tree: ArborTree) -> Array[Material]:
	var key := tree.get_instance_id()
	if not _cache.has(key):
		_prune()
		var bark := ShaderMaterial.new()
		bark.shader = BARK_SHADER
		var leaf := ShaderMaterial.new()
		leaf.shader = LEAF_SHADER
		_cache[key] = {"tree": weakref(tree), "bark": bark, "leaf": leaf, "leaf_look": ""}
	var entry: Dictionary = _cache[key]
	_update_bark(entry.bark, tree)
	_update_leaf(entry, tree)
	return [entry.bark, entry.leaf]


static func _prune() -> void:
	for key in _cache.keys():
		if _cache[key].tree.get_ref() == null:
			_cache.erase(key)


static func _update_bark(material: ShaderMaterial, tree: ArborTree) -> void:
	_ensure_bark_textures()
	material.set_shader_parameter("bark_colour", tree.bark_colour)
	material.set_shader_parameter("ridge_colour", tree.bark_ridge_colour)
	material.set_shader_parameter("ridge_depth", tree.bark_roughness)
	material.set_shader_parameter("bark_noise", _bark_noise)
	material.set_shader_parameter("bark_normal", _bark_normal)
	_update_wind(material, tree)


static func _update_leaf(entry: Dictionary, tree: ArborTree) -> void:
	var material: ShaderMaterial = entry.leaf
	_update_wind(material, tree)
	var leaves := tree.leaves
	if leaves == null:
		return
	material.set_shader_parameter("colour", leaves.colour)
	material.set_shader_parameter("colour_variant", leaves.colour_variant)
	material.set_shader_parameter("translucency", leaves.translucency)
	var look := var_to_str([leaves.shape, leaves.leaves_per_card, leaves.leaf_length, leaves.leaf_width, leaves.texture_size])
	if look != entry.leaf_look:
		material.set_shader_parameter("leaf_texture", ArborLeafTexture.build(leaves))
		entry.leaf_look = look


static func _update_wind(material: ShaderMaterial, tree: ArborTree) -> void:
	material.set_shader_parameter("tree_height", tree.height)
	material.set_shader_parameter("wind_bend", tree.wind_bend)
	material.set_shader_parameter("wind_sway", tree.wind_sway)
	material.set_shader_parameter("wind_flutter", tree.wind_flutter)


## One seamless noise shared by all bark: the shader stretches it along the branch into ridges.
static func _ensure_bark_textures() -> void:
	if _bark_noise:
		return
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = BARK_NOISE_FREQUENCY
	noise.fractal_octaves = BARK_NOISE_OCTAVES
	_bark_noise = _noise_texture(noise, false)
	_bark_normal = _noise_texture(noise, true)


static func _noise_texture(noise: FastNoiseLite, as_normal_map: bool) -> NoiseTexture2D:
	var texture := NoiseTexture2D.new()
	texture.width = BARK_TEXTURE_SIZE
	texture.height = BARK_TEXTURE_SIZE
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = noise
	texture.as_normal_map = as_normal_map
	texture.bump_strength = BARK_BUMP_STRENGTH
	return texture
