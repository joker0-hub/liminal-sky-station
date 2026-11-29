shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

void vertex() {
	// Face the eye's position so looking around cannot swing the halo through the lamp frame.
	vec3 fixture_right = MODELVIEW_MATRIX[0].xyz;
	vec3 fixture_up = normalize(MODELVIEW_MATRIX[1].xyz);
	vec3 to_eye = -MODELVIEW_MATRIX[3].xyz;
	vec3 right = cross(fixture_up, to_eye);
	if (dot(right, right) < 0.000001) {
		right = fixture_right;
	}
	MODELVIEW_MATRIX[0].xyz = normalize(right) * length(fixture_right);
}

void fragment() {
	vec2 offset = UV * 2.0 - 1.0;
	float radius = dot(offset, offset);
	float glow = exp2(-7.0 * radius) * (1.0 - smoothstep(0.42, 1.0, radius));
	ALBEDO = vec3(1.0, 0.73, 0.42);
	ALPHA = 0.28 * glow;
}
