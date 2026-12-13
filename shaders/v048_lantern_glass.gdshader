shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D sky_radiance : filter_linear_mipmap, repeat_enable;
uniform float warmth = 0.65;
uniform bool fine_detail = false;
uniform bool cabin = false;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;

void fragment() {
	vec3 normal = normalize(NORMAL);
	float facing = clamp(dot(normal, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-normalize(VIEW), normal);
	vec2 ray_uv = vec2(0.5 + atan(ray.x, -ray.z) / TAU, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
	vec3 reflection = min(textureLod(sky_radiance, ray_uv, 2.4).rgb, vec3(0.66));
	vec3 env_tint = mix(vec3(1.0), vec3(1.12, 0.70, 0.56), dusk_blend);
	env_tint = mix(env_tint, vec3(0.12, 0.22, 0.44), night_blend);
	reflection *= env_tint;
	float rim = 1.0 - smoothstep(0.014, 0.072, min(UV.x, 1.0 - UV.x));
	float amber = 0.13 + exp(-5.2 * abs(UV.y - 0.44)) * 0.32;
	float glow_boost = 1.0 + dusk_blend * 0.55 + night_blend * 1.65;
	ALBEDO = mix(vec3(1.0, 0.64, 0.30) * amber * warmth * glow_boost, reflection, (0.38 + 0.30 * fresnel) * mix(1.0, 0.42, night_blend));
	ALBEDO += vec3(0.16, 0.092, 0.044) * rim * glow_boost;
	ALPHA = 0.070 + 0.125 * fresnel + 0.065 * rim + night_blend * (cabin ? 0.10 : 0.24);
	if (fine_detail) {
		// Bevels and a pair of fine etched lines follow the four old panes.
		vec2 e = min(UV, 1.0 - UV);
		vec2 aa = max(fwidth(UV), vec2(0.001));
		vec2 lines = (1.0 - smoothstep(vec2(0.001), aa + 0.004, abs(e - vec2(0.075, 0.072))))
			* (1.0 - smoothstep(vec2(0.012), vec2(0.035), aa));
		float etch = max(lines.x, lines.y) * smoothstep(0.048, 0.066, min(e.x, e.y));
		float glint = pow(max(dot(ray, normalize(vec3(-0.65, 0.54, 0.54))), 0.0), 42.0);
		ALBEDO += vec3(0.78, 0.61, 0.38) * (0.62 * etch + 0.54 * glint);
		ALPHA += 0.22 * etch + 0.10 * glint;
	}
	if (cabin) {
		// The bulb lights the glass edges. Keep the broad pane nearly clear.
		vec2 edge_distance = min(UV, vec2(1.0) - UV);
		float upright = 1.0 - smoothstep(0.030, 0.105, edge_distance.x);
		float crosspiece = 1.0 - smoothstep(0.015, 0.069, edge_distance.y);
		float edge_light = max(upright, 0.55 * crosspiece);
		vec3 warm_glass = vec3(1.28, 1.00, 0.63) * (1.0 + dusk_blend * 0.18 + night_blend * 0.52);
		ALBEDO = mix(ALBEDO, warm_glass, edge_light);
		ALPHA = mix(0.035 + 0.093 * fresnel, 0.72, edge_light);
	}
}
