shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Draws a tree's plain colour or its normals, for ArborImpostor to take pictures of.

uniform bool is_leaf = false;
uniform bool shows_normals = false;

uniform vec3 colour : source_color = vec3(1.0);
uniform vec3 colour_variant : source_color = vec3(1.0);
uniform sampler2D leaf_texture : source_color, filter_linear_mipmap, repeat_disable;

uniform vec3 bark_colour : source_color = vec3(1.0);
uniform vec3 ridge_colour : source_color = vec3(1.0);
uniform float ridge_depth = 0.7;
uniform sampler2D bark_noise : hint_default_white, filter_linear_mipmap, repeat_enable;

const float ALPHA_CUTOFF = 0.5;
// The same ridges as arbor_bark.gdshader.
const vec2 RIDGE_STRETCH = vec2(1.0, 0.3);
const float RIDGE_LOW = 0.2;
const float RIDGE_HIGH = 0.6;

varying vec3 model_normal;

void vertex() {
	model_normal = NORMAL;
}

// Undoes the viewport's conversion to sRGB, so the picture holds the numbers themselves.
vec3 as_stored(vec3 value) {
	return mix(pow((value + 0.055) / 1.055, vec3(2.4)), value / 12.92, lessThan(value, vec3(0.04045)));
}

void fragment() {
	vec3 surface;
	if (is_leaf) {
		vec4 leaf = texture(leaf_texture, UV);
		if (leaf.a < ALPHA_CUTOFF) {
			discard;
		}
		surface = mix(colour, colour_variant, COLOR.b) * leaf.rgb;
	} else {
		float ridge = texture(bark_noise, UV * RIDGE_STRETCH).r;
		surface = mix(bark_colour, ridge_colour, (1.0 - smoothstep(RIDGE_LOW, RIDGE_HIGH, ridge)) * ridge_depth);
	}
	ALBEDO = shows_normals ? as_stored(normalize(model_normal) * 0.5 + 0.5) : surface;
}
