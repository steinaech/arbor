@tool
class_name ArborLeafTexture
extends RefCounted

## Draws the leaf-card texture: a twig up the middle with leaves along it. RGB is a grey
## detail value (veins, darker edges) that the shader tints; alpha is the leaf outline.
## Mipmaps are built by hand so each keeps the same leaf coverage at the alpha cutoff, which
## stops the crown thinning out with distance.

const ALPHA_CUTOFF := 0.5
## The smallest stored alpha byte the shader keeps at that cutoff.
const ALPHA_CUTOFF_BYTE := 128
const BYTES_PER_PIXEL := 4
const CHANNEL_MAX := 255.0
## Where the twig starts and ends, as shares of the texture (0 top, 1 bottom).
const TWIG_BOTTOM := 0.98
const TWIG_TOP := 0.22
const TWIG_WIDTH := 0.012
const TWIG_VALUE := 0.35
## Leaves angle away from the twig by an angle between these, in degrees.
const LEAF_ANGLE_DEGREES := Vector2(30.0, 60.0)
const LEAF_LENGTH_SPREAD := Vector2(0.8, 1.1)
const LEAF_VALUE_SPREAD := Vector2(0.82, 1.0)
const MIDRIB_WIDTH := 0.08
const MIDRIB_VALUE := 0.7
const EDGE_DARKENING := 0.25
## Lobed leaves: how many lobes per side and how deep they cut, as a share of the width.
const LOBES := 3.0
const LOBE_DEPTH := 0.35
## Needle cards draw this many needles per leaf, much thinner than a leaf.
const NEEDLES_PER_LEAF := 4
const NEEDLE_WIDTH := 0.12
## Grey value behind the leaves, so mipmaps don't bleed a dark fringe into the edges.
const BACKGROUND_VALUE := 0.75
const COVERAGE_SEARCH_STEPS := 10
const MAX_ALPHA_SCALE := 4.0
const TEXTURE_SEED := 4049


static func build(leaves: ArborLeaves) -> ImageTexture:
	var size := leaves.texture_size
	var pixels := PackedByteArray()
	pixels.resize(size * size * BYTES_PER_PIXEL)
	var background := int(BACKGROUND_VALUE * CHANNEL_MAX)
	for index in size * size:
		var offset := index * BYTES_PER_PIXEL
		pixels[offset] = background
		pixels[offset + 1] = background
		pixels[offset + 2] = background
		pixels[offset + 3] = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([TEXTURE_SEED, leaves.shape, leaves.leaves_per_card, leaves.leaf_length, leaves.leaf_width])
	var twig_base := Vector2(0.5, TWIG_BOTTOM) * size
	var twig_tip := Vector2(0.5, TWIG_TOP) * size
	var count := leaves.leaves_per_card
	var length := leaves.leaf_length * size
	var width := leaves.leaf_width
	if leaves.shape == ArborLeaves.Shape.NEEDLES:
		count *= NEEDLES_PER_LEAF
		width *= NEEDLE_WIDTH
	for index in count:
		var along := float(index + 1) / count
		var base := twig_base.lerp(twig_tip, along)
		var side := 1.0 if index % 2 == 0 else -1.0
		# The last leaf continues the twig straight up.
		var angle := 0.0 if index == count - 1 else side * deg_to_rad(rng.randf_range(LEAF_ANGLE_DEGREES.x, LEAF_ANGLE_DEGREES.y))
		var leaf_length := length * rng.randf_range(LEAF_LENGTH_SPREAD.x, LEAF_LENGTH_SPREAD.y)
		var value := rng.randf_range(LEAF_VALUE_SPREAD.x, LEAF_VALUE_SPREAD.y)
		_draw_leaf(pixels, size, base, Vector2.UP.rotated(angle), leaf_length, width, leaves.shape, value)
	_draw_twig(pixels, size, twig_base, twig_tip)
	return ImageTexture.create_from_image(_with_mipmaps(pixels, size))


static func _draw_leaf(pixels: PackedByteArray, size: int, base: Vector2, axis: Vector2, length: float, width: float,
		shape: ArborLeaves.Shape, value: float) -> void:
	var half_width := length * width * 0.5
	var across := Vector2(-axis.y, axis.x)
	var tip := base + axis * length
	var low := base.min(tip) - Vector2.ONE * half_width
	var high := base.max(tip) + Vector2.ONE * half_width
	for y in range(maxi(0, floori(low.y)), mini(size, ceili(high.y))):
		for x in range(maxi(0, floori(low.x)), mini(size, ceili(high.x))):
			var offset := Vector2(x + 0.5, y + 0.5) - base
			var along := offset.dot(axis) / length
			if along < 0.0 or along > 1.0:
				continue
			var profile := _profile(along, shape) * half_width
			var distance := absf(offset.dot(across))
			# One pixel of soft edge.
			var coverage := clampf(profile - distance, 0.0, 1.0)
			if coverage <= 0.0:
				continue
			var share := distance / maxf(profile, 1.0)
			var shade := value * (MIDRIB_VALUE if share < MIDRIB_WIDTH else 1.0 - EDGE_DARKENING * share)
			_blend(pixels, (y * size + x) * BYTES_PER_PIXEL, shade, coverage)


## Half-width of a leaf at a share of its length, from 0 to 1.
static func _profile(along: float, shape: ArborLeaves.Shape) -> float:
	var oval := pow(sin(PI * along), 0.8) * (1.0 - along * 0.3)
	match shape:
		ArborLeaves.Shape.LOBED:
			return oval * (1.0 - LOBE_DEPTH * absf(sin(along * PI * LOBES)))
		ArborLeaves.Shape.NEEDLES:
			return 1.0 - along * 0.5
	return oval


static func _draw_twig(pixels: PackedByteArray, size: int, base: Vector2, tip: Vector2) -> void:
	var half_width := maxf(TWIG_WIDTH * size * 0.5, 0.5)
	for y in range(maxi(0, floori(tip.y)), mini(size, ceili(base.y))):
		for x in range(maxi(0, floori(base.x - half_width - 1.0)), mini(size, ceili(base.x + half_width + 1.0))):
			var taper := inverse_lerp(tip.y, base.y, y + 0.5)
			var coverage := clampf(half_width * lerpf(0.5, 1.0, taper) - absf(x + 0.5 - base.x), 0.0, 1.0)
			if coverage > 0.0:
				_blend(pixels, (y * size + x) * BYTES_PER_PIXEL, TWIG_VALUE, coverage)


static func _blend(pixels: PackedByteArray, offset: int, value: float, coverage: float) -> void:
	var old_alpha := pixels[offset + 3] / CHANNEL_MAX
	var grey := lerpf(pixels[offset] / CHANNEL_MAX, value, coverage if old_alpha > 0.0 else 1.0)
	var byte := int(clampf(grey, 0.0, 1.0) * CHANNEL_MAX)
	pixels[offset] = byte
	pixels[offset + 1] = byte
	pixels[offset + 2] = byte
	pixels[offset + 3] = int(maxf(old_alpha, coverage) * CHANNEL_MAX)


## Full mip chain, each level's alpha scaled so the share of pixels above the cutoff matches
## the top level.
static func _with_mipmaps(pixels: PackedByteArray, size: int) -> Image:
	var level := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, pixels)
	var target := _coverage(level, 1.0)
	var chain := level.get_data()
	var level_size := size
	while level_size > 1:
		level_size = maxi(1, level_size / 2)
		level = level.duplicate()
		level.resize(level_size, level_size, Image.INTERPOLATE_BILINEAR)
		var scaled := level.duplicate()
		_scale_alpha(scaled, _alpha_scale_for(level, target))
		chain.append_array(scaled.get_data())
	return Image.create_from_data(size, size, true, Image.FORMAT_RGBA8, chain)


static func _alpha_scale_for(level: Image, target: float) -> float:
	var low := 0.0
	var high := MAX_ALPHA_SCALE
	for step in COVERAGE_SEARCH_STEPS:
		var middle := (low + high) * 0.5
		if _coverage(level, middle) < target:
			low = middle
		else:
			high = middle
	# The upper bound always reaches the target coverage.
	return high


static func _coverage(level: Image, alpha_scale: float) -> float:
	var data := level.get_data()
	var covered := 0
	# Same rounding as _scale_alpha, so the count matches what is stored.
	for offset in range(3, data.size(), BYTES_PER_PIXEL):
		if _scaled_alpha(data[offset], alpha_scale) >= ALPHA_CUTOFF_BYTE:
			covered += 1
	return float(covered) / (data.size() / BYTES_PER_PIXEL)


static func _scale_alpha(level: Image, alpha_scale: float) -> void:
	var data := level.get_data()
	for offset in range(3, data.size(), BYTES_PER_PIXEL):
		data[offset] = _scaled_alpha(data[offset], alpha_scale)
	level.set_data(level.get_width(), level.get_height(), false, Image.FORMAT_RGBA8, data)


static func _scaled_alpha(alpha: int, alpha_scale: float) -> int:
	return int(minf(alpha * alpha_scale, CHANNEL_MAX))
