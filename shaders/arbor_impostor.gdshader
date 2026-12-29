shader_type spatial;
render_mode cull_disabled;

// A whole tree on one card that turns about the trunk to face the viewer, or the sun while
// drawing shadows. It shows the picture taken from the nearest side; see ArborImpostor.

uniform sampler2D colour_views : source_color, filter_linear_mipmap, repeat_disable;
// The tree's own normals, in model space.
uniform sampler2D normal_views : filter_linear_mipmap, repeat_disable;
uniform ivec2 grid = ivec2(4, 4);
uniform float translucency : hint_range(0.0, 1.0) = 0.5;

const float ALPHA_CUTOFF = 0.5;
// Small mipmaps average the gaps between leaves away or the leaves themselves. Raising the
// alpha a little per level keeps far crowns as full as near ones.
const float ALPHA_PER_MIP = 0.25;
const float IMPOSTOR_ROUGHNESS = 0.8;
const float IMPOSTOR_SPECULAR = 0.3;

varying flat vec2 view_corner;

void vertex() {
	// Orthogonal views (the sun's) have no position to face, only a direction.
	bool is_orthogonal = PROJECTION_MATRIX[3][3] == 1.0;
	vec3 towards = is_orthogonal ? INV_VIEW_MATRIX[2].xyz : INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec2 facing = (vec4(towards, 0.0) * MODEL_MATRIX).xz;
	facing = dot(facing, facing) > 0.0001 ? normalize(facing) : vec2(0.0, 1.0);

	int views = grid.x * grid.y;
	int view = int(round(atan(facing.x, facing.y) / TAU * float(views)) + float(views)) % views;
	view_corner = vec2(float(view % grid.x), float(view / grid.x));

	float reach = abs(VERTEX.x);
	VERTEX = vec3(facing.y * VERTEX.x, VERTEX.y, -facing.x * VERTEX.x);
	if (is_orthogonal) {
		// Behind the whole tree, or the sun's card would cut through the viewer's and shade half of it.
		VERTEX -= normalize((vec4(towards, 0.0) * MODEL_MATRIX).xyz) * reach;
	}
	NORMAL = vec3(facing.x, 0.0, facing.y);
}

void fragment() {
	vec2 atlas_uv = (view_corner + UV) / vec2(grid);
	vec4 picture = texture(colour_views, atlas_uv);
	vec2 texels = atlas_uv * vec2(textureSize(colour_views, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(texels), dFdx(texels)), dot(dFdy(texels), dFdy(texels)))));
	ALBEDO = picture.rgb;
	ALPHA = picture.a * (1.0 + mip * ALPHA_PER_MIP);
	ALPHA_SCISSOR_THRESHOLD = ALPHA_CUTOFF;
	vec3 model_normal = texture(normal_views, atlas_uv).xyz * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(model_normal, 0.0)).xyz);
	ROUGHNESS = IMPOSTOR_ROUGHNESS;
	SPECULAR = IMPOSTOR_SPECULAR;
	BACKLIGHT = picture.rgb * translucency;
}
