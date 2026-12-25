@tool
class_name ArborNoise
extends RefCounted

## Seamless noise textures drawn by the engine, shared by the bark, rock and grass materials.


static func fractal(frequency: float, octaves: int, noise_seed := 0) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	noise.seed = noise_seed
	return noise


## bump_strength above 0 makes a normal map of the noise instead of a grey texture.
static func texture(noise: FastNoiseLite, size: int, bump_strength := 0.0) -> NoiseTexture2D:
	var result := NoiseTexture2D.new()
	result.width = size
	result.height = size
	result.seamless = true
	result.generate_mipmaps = true
	result.noise = noise
	result.as_normal_map = bump_strength > 0.0
	if result.as_normal_map:
		result.bump_strength = bump_strength
	return result
