shader_type spatial;
render_mode cull_disabled;

#include "res://addons/arbor/shaders/arbor_wind.gdshaderinc"

uniform vec3 colour : source_color = vec3(0.24, 0.42, 0.12);
uniform vec3 colour_variant : source_color = vec3(0.38, 0.5, 0.14);
uniform float translucency : hint_range(0.0, 1.0) = 0.5;
uniform sampler2D leaf_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

const float ALPHA_CUTOFF = 0.5;
const float LEAF_ROUGHNESS = 0.75;
const float LEAF_SPECULAR = 0.3;

void vertex() {
	VERTEX = arbor_wind(VERTEX, NORMAL, UV2, COLOR, MODEL_MATRIX, NODE_POSITION_WORLD, TIME);
}

void fragment() {
	vec4 leaf = texture(leaf_texture, UV);
	ALBEDO = mix(colour, colour_variant, COLOR.b) * leaf.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = ALPHA_CUTOFF;
	ROUGHNESS = LEAF_ROUGHNESS;
	SPECULAR = LEAF_SPECULAR;
	BACKLIGHT = ALBEDO * translucency;
	// The crown normals already face outward; undo the engine's back-face flip so both
	// sides of a card shade as part of the crown.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
