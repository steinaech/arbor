shader_type spatial;
render_mode cull_back;

#include "res://addons/arbor/shaders/arbor_wind.gdshaderinc"

uniform vec3 bark_colour : source_color = vec3(0.33, 0.25, 0.19);
uniform vec3 ridge_colour : source_color = vec3(0.16, 0.12, 0.09);
uniform float ridge_depth : hint_range(0.0, 1.0) = 0.7;
uniform sampler2D bark_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap, repeat_enable;

// Squashes the noise along the branch so it reads as vertical ridges.
const vec2 RIDGE_STRETCH = vec2(1.0, 0.3);
const float NORMAL_DEPTH = 2.0;
const float BARK_ROUGHNESS = 0.9;
// Noise values between these blend from ridge colour to bark colour.
const float RIDGE_LOW = 0.2;
const float RIDGE_HIGH = 0.6;

void vertex() {
	VERTEX = arbor_wind(VERTEX, NORMAL, UV2, COLOR, MODEL_MATRIX, NODE_POSITION_WORLD, TIME);
}

void fragment() {
	vec2 uv = UV * RIDGE_STRETCH;
	float ridge = texture(bark_noise, uv).r;
	ALBEDO = mix(bark_colour, ridge_colour, (1.0 - smoothstep(RIDGE_LOW, RIDGE_HIGH, ridge)) * ridge_depth);
	NORMAL_MAP = texture(bark_normal, uv).rgb;
	NORMAL_MAP_DEPTH = NORMAL_DEPTH * ridge_depth;
	ROUGHNESS = BARK_ROUGHNESS;
}
