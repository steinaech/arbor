// The wind every Arbor shader reads, set by an ArborWind node.

global uniform vec3 arbor_wind_direction;
global uniform float arbor_wind_strength;
// How far the wind has carried things, as x and z in seconds of travel. An ArborWind adds it up
// frame by frame, so a turn in the wind never moves what already drifted. The third value is 1
// while there is no ArborWind and the wind is steady, else 0.
global uniform vec3 arbor_wind_drift;

// Level wind direction in the model's own space (rotation and uniform scale only). Zero when
// the wind has no level direction.
vec3 arbor_wind_in_model_space(mat4 model) {
	vec3 world_wind = vec3(arbor_wind_direction.x, 0.0, arbor_wind_direction.z);
	if (dot(world_wind, world_wind) < 0.0001) {
		return vec3(0.0);
	}
	return normalize((vec4(normalize(world_wind), 0.0) * model).xyz);
}

// Seconds of travel downwind so far, as x and z. Multiply by a speed to get metres.
vec2 arbor_wind_travel(float time) {
	vec2 steady = normalize(arbor_wind_direction.xz + vec2(0.0001)) * time;
	return arbor_wind_drift.xy + steady * arbor_wind_drift.z;
}
