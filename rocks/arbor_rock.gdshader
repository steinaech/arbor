shader_type spatial;

uniform vec3 colour : source_color = vec3(0.44, 0.42, 0.39);
uniform vec3 colour_variant : source_color = vec3(0.34, 0.33, 0.32);
uniform vec3 crevice_colour : source_color = vec3(0.15, 0.14, 0.13);
uniform vec3 cover_colour : source_color = vec3(0.2, 0.27, 0.09);
uniform float cover : hint_range(0.0, 1.0) = 0.25;
uniform float grain : hint_range(0.0, 1.0) = 0.6;
uniform float grain_tile = 1.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform sampler2D grain_noise : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// Higher blends the three texture directions over a narrower band.
const float PROJECTION_SHARPNESS = 4.0;
// Broad colour patches repeat this many times slower than the grain.
const float PATCH_SCALE = 0.23;
// A second, finer layer of grain keeps rocks sharp up close.
const float FINE_SCALE = 5.3;
const float FINE_SHARE = 0.45;
// Grain values between these blend from crevice to rock.
const float CREVICE_LOW = 0.3;
const float CREVICE_HIGH = 0.52;
const float DENT_LOW = 0.2;
const float DENT_HIGH = 0.5;
const float DENT_DARKNESS = 0.45;
// How far grain breaks up the edge of the cover, and how soft that edge is.
const float COVER_BREAKUP = 0.7;
const float COVER_SOFTNESS = 0.12;
const float COVER_ROUGHNESS = 1.0;
const float ROCK_SPECULAR = 0.35;

// Rock-space position in metres and normal, so the grain is fixed to the rock at any scale.
varying vec3 rock_position;
varying vec3 rock_normal;
varying flat vec3 rock_x;
varying flat vec3 rock_y;
varying flat vec3 rock_z;
varying flat float variant;

void vertex() {
	float scale = length(MODEL_MATRIX[1].xyz);
	vec3 place = MODEL_MATRIX[3].xyz;
	variant = fract(sin(dot(place.xz, vec2(12.9898, 78.233))) * 43758.5453);
	// Each rock reads a different part of the texture.
	rock_position = VERTEX * scale + variant * 10.0;
	rock_normal = NORMAL;
	rock_x = normalize(MODEL_MATRIX[0].xyz);
	rock_y = normalize(MODEL_MATRIX[1].xyz);
	rock_z = normalize(MODEL_MATRIX[2].xyz);
}

float sample_noise(vec3 at, vec3 weights) {
	return texture(grain_noise, at.zy).r * weights.x + texture(grain_noise, at.xz).r * weights.y + texture(grain_noise, at.xy).r * weights.z;
}

vec2 sample_slope(vec2 at) {
	vec2 coarse = texture(grain_normal, at).rg * 2.0 - 1.0;
	vec2 fine = texture(grain_normal, at * FINE_SCALE).rg * 2.0 - 1.0;
	return (coarse + fine) * grain;
}

void fragment() {
	vec3 normal = normalize(rock_normal);
	vec3 weights = pow(abs(normal), vec3(PROJECTION_SHARPNESS));
	weights /= weights.x + weights.y + weights.z;
	vec3 at = rock_position / grain_tile;

	float fine = mix(sample_noise(at, weights), sample_noise(at * FINE_SCALE, weights), FINE_SHARE);
	float broad = sample_noise(at * PATCH_SCALE, weights);
	vec3 rock = mix(colour, colour_variant, clamp(broad * 0.6 + variant * 0.6 - 0.1, 0.0, 1.0));
	rock = mix(rock, crevice_colour, (1.0 - smoothstep(CREVICE_LOW, CREVICE_HIGH, fine)) * grain);
	rock = mix(rock, crevice_colour, (1.0 - smoothstep(DENT_LOW, DENT_HIGH, COLOR.r)) * DENT_DARKNESS);

	// Each projection's bumps push the normal along the two axes it is drawn across.
	vec3 bumps = vec3(0.0);
	bumps.zy += sample_slope(at.zy) * weights.x;
	bumps.xz += sample_slope(at.xz) * weights.y;
	bumps.xy += sample_slope(at.xy) * weights.z;
	vec3 bumped = normalize(normal + bumps);
	mat3 rock_to_world = mat3(normalize(rock_x), normalize(rock_y), normalize(rock_z));
	vec3 world_normal = rock_to_world * bumped;

	float upward = (rock_to_world * normal).y + (broad - 0.5) * COVER_BREAKUP + (fine - 0.5) * COVER_BREAKUP * 0.5;
	float edge = 1.0 - cover * 1.6;
	float covered = cover > 0.0 ? smoothstep(edge - COVER_SOFTNESS, edge + COVER_SOFTNESS, upward) : 0.0;

	ALBEDO = mix(rock, cover_colour * mix(0.6, 1.2, fine), covered);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);
	ROUGHNESS = mix(roughness, COVER_ROUGHNESS, covered);
	SPECULAR = ROCK_SPECULAR;
}
