// Arbor wind, shared by the bark and leaf shaders. The whole tree bends away from the wind,
// branches sway on their own and leaves flutter. Wind direction and strength are global
// shader parameters (set by an ArborWind node); how much each tree responds comes from its
// material. Per-vertex data, written by ArborMesher:
//   UV2.x   height up the tree, 0 at the base and 1 at the top
//   UV2.y   branch sway weight, in levels
//   COLOR.r sway phase, COLOR.g leaf flutter weight

global uniform vec3 arbor_wind_direction;
global uniform float arbor_wind_strength;

uniform float tree_height = 9.0;
uniform float wind_bend = 0.6;
uniform float wind_sway = 0.4;
uniform float wind_flutter = 0.5;

// Top of the tree moves this share of the tree's height per unit of bend at full strength.
const float BEND_REACH = 0.08;
// A branch tip moves this share of the tree's height per level of sway at full strength.
const float SWAY_REACH = 0.012;
// Leaf edges move this far, in metres, at full flutter and strength.
const float FLUTTER_REACH = 0.05;
const float GUST_SPEED = 0.7;
const float GUST_DEPTH = 0.35;
const float SWAY_SPEED = 1.9;
const float FLUTTER_SPEED = 9.0;
// How much sway lifts and drops a branch compared with pushing it along the wind.
const float SWAY_LIFT = 0.4;
// How much world position shifts the phase, so neighbouring trees move out of step.
const vec2 TREE_PHASE_SCALE = vec2(0.13, 0.17);

vec3 arbor_wind(vec3 vertex, vec3 normal, vec2 weights, vec4 data, mat4 model, vec3 tree_position, float time) {
	float strength = arbor_wind_strength;
	if (strength <= 0.0) {
		return vertex;
	}
	vec3 world_wind = vec3(arbor_wind_direction.x, 0.0, arbor_wind_direction.z);
	if (dot(world_wind, world_wind) < 0.0001) {
		return vertex;
	}
	// World direction into the tree's own space (rotation and uniform scale only).
	vec3 wind = normalize((vec4(normalize(world_wind), 0.0) * model).xyz);
	float tree_phase = dot(tree_position.xz, TREE_PHASE_SCALE);
	float gust = 1.0 - GUST_DEPTH + GUST_DEPTH * sin(time * GUST_SPEED + tree_phase) * sin(time * GUST_SPEED * 0.43 + tree_phase * 1.7);

	// Whole-tree bend, kept to the same distance from the base so the trunk arcs instead of shearing.
	float bend = weights.x * weights.x * wind_bend * strength * gust * BEND_REACH * tree_height;
	float reach = length(vertex);
	vec3 bent = vertex + wind * bend;
	bent = reach > 0.0001 ? normalize(bent) * reach : bent;

	// Branch sway: a push along the wind that pulses, plus some lift and drop.
	float phase = data.r * 6.2831853 + tree_phase;
	float swing = sin(time * SWAY_SPEED + phase);
	float sway = weights.y * wind_sway * strength * SWAY_REACH * tree_height;
	bent += wind * sway * (0.5 + 0.5 * swing) * gust;
	bent.y += sway * SWAY_LIFT * cos(time * SWAY_SPEED * 1.3 + phase);

	// Leaf flutter, across the card.
	float flutter = data.g * wind_flutter * strength * FLUTTER_REACH;
	bent += normal * flutter * sin(time * FLUTTER_SPEED + phase * 13.0 + vertex.x * 3.0);
	return bent;
}
