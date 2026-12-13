shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform bool fine_detail = false;
uniform float radiance = 1.8;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float diffuse_envelope = smoothstep(0.0, 0.90, facing);
	vec3 honey_edge = vec3(0.68, 0.28, 0.082);
	vec3 warm_core = vec3(1.0, 0.68, 0.34);
	ALBEDO = mix(honey_edge, warm_core, diffuse_envelope) * radiance;
	if (fine_detail) {
		// A soft milk-glass envelope with fine longitudinal fluting near the edges.
		float flute = pow(abs(sin(TAU * 12.0 * UV.x)), 3.0);
		float edge = (1.0 - facing) * (1.0 - smoothstep(0.012, 0.05, fwidth(UV.x)));
		ALBEDO *= (0.92 - flute * edge * 0.4) * mix(vec3(1.0, 0.64, 0.36), vec3(1.0), diffuse_envelope);
	}
}
