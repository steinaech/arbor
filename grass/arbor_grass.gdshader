shader_type spatial;
render_mode cull_disabled;

#include "res://addons/arbor/shaders/arbor_wind_globals.gdshaderinc"

// Per tuft, written by ArborGrass3D:
//   INSTANCE_CUSTOM.r random, .g dry patch noise, .b distance the tuft is gone by, in metres

uniform vec3 root_colour : source_color = vec3(0.12, 0.2, 0.05);
uniform vec3 tip_colour : source_color = vec3(0.36, 0.5, 0.15);
uniform vec3 dry_colour : source_color = vec3(0.58, 0.52, 0.27);
uniform float dryness : hint_range(0.0, 1.0) = 0.25;
uniform float translucency : hint_range(0.0, 1.0) = 0.5;
uniform float ground_shading : hint_range(0.0, 1.0) = 0.7;
uniform float wind_bend = 0.7;
uniform float wind_flutter = 0.4;
uniform sampler2D gust_noise : hint_default_white, filter_linear, repeat_enable;

// One repeat of the gust noise covers 1 / this many metres, and drifts downwind this fast.
const float GUST_SCALE = 0.018;
const float GUST_SPEED = 5.0;
// Lean at full strength between gusts, and what a full gust adds.
const float STEADY_LEAN = 0.25;
const float GUST_LEAN = 1.1;
const float MAX_LEAN = 1.2;
const float FLUTTER_SPEED = 7.0;
const float FLUTTER_REACH = 0.12;
// Tufts shrink away over this share of their last distance.
const float SHRINK_SHARE = 0.25;
const float SHADE_VARIATION = 0.3;
const float ROOT_LIGHT = 0.35;
const float DRY_BLEND = 0.18;
const float GRASS_ROUGHNESS = 0.8;
const float GRASS_SPECULAR = 0.15;

varying vec3 ground_normal;
varying flat vec3 look; // blade shade, dry share, unused

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	// The viewer's camera, also while drawing shadows.
	float distance_away = length(MAIN_CAM_INV_VIEW_MATRIX[3].xyz - root);
	float gone_at = INSTANCE_CUSTOM.b;
	VERTEX *= 1.0 - smoothstep(gone_at * (1.0 - SHRINK_SHARE), gone_at, distance_away);

	vec3 wind = arbor_wind_in_model_space(MODEL_MATRIX);
	vec2 drift = arbor_wind_travel(TIME) * GUST_SPEED;
	float gust = textureLod(gust_noise, (root.xz - drift) * GUST_SCALE, 0.0).r;
	float flutter = sin(TIME * FLUTTER_SPEED + COLOR.g * TAU + INSTANCE_CUSTOM.r * TAU) * FLUTTER_REACH * wind_flutter;
	float strength = arbor_wind_strength;
	float lean = (STEADY_LEAN + GUST_LEAN * gust * gust) * wind_bend * strength + flutter * min(strength, 1.0);
	lean = clamp(lean, -MAX_LEAN, MAX_LEAN);
	// Lower the blade as it leans, so it bends over instead of stretching.
	VERTEX += (wind * sin(lean) - vec3(0.0, 1.0 - cos(lean), 0.0)) * UV2.x;

	ground_normal = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float dry_edge = 1.0 - dryness;
	float dry = smoothstep(dry_edge - DRY_BLEND, dry_edge + DRY_BLEND, INSTANCE_CUSTOM.g + (COLOR.r - 0.5) * DRY_BLEND);
	look = vec3(1.0 - SHADE_VARIATION * COLOR.r, dryness > 0.0 ? dry : 0.0, 0.0);
}

void fragment() {
	vec3 fresh = mix(root_colour, tip_colour, UV.y);
	vec3 dried = dry_colour * mix(ROOT_LIGHT, 1.0, UV.y);
	ALBEDO = mix(fresh, dried, look.y) * look.x;
	// Blades are the same on both sides: undo the engine's back-face flip.
	vec3 blade_normal = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(mix(blade_normal, ground_normal, ground_shading));
	BACKLIGHT = ALBEDO * translucency * UV.y;
	AO = mix(ROOT_LIGHT, 1.0, UV.y);
	ROUGHNESS = GRASS_ROUGHNESS;
	SPECULAR = GRASS_SPECULAR;
}
