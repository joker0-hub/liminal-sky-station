shader_type spatial;
render_mode cull_disabled;

#include "v048_finish_details.gdshaderinc"
#include "compat_color.gdshaderinc"

uniform bool fine_detail = false;
varying vec3 wood_position;

void vertex() {
	wood_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// V048 sleepers repeat along X. Each piece of timber runs across the track, along Z.
	float sleeper = floor((wood_position.x + 59.20) / 0.54 + 0.5);
	float seed = finish_hash(vec3(sleeper, 8.7, 3.7));
	float across = wood_position.x - (sleeper * 0.54 - 59.20);
	float above = wood_position.y - 10.511;
	float along = wood_position.z - 5.605;
	vec3 timber = vec3(across, above, along);
	vec3 geometric = normalize(NORMAL);
	vec3 world_normal = normalize(mat3(INV_VIEW_MATRIX) * geometric);
	float end_face = smoothstep(0.48, 0.95, abs(world_normal.z));

	float wander = filtered_finish_noise(timber * vec3(14.0, 12.0, 5.0) + seed * 11.0);
	float weather = smoothstep(0.23, 0.81, filtered_finish_noise(timber * vec3(23.0, 31.0, 17.0) + seed * 3.0));
	vec2 radial = vec2(across + (seed - 0.5) * 0.078, above + 0.064 + seed * 0.046);
	radial.x += (wander - 0.5) * mix(0.032, 0.014, end_face);
	radial.y += (wander - 0.5) * 0.004 + (weather - 0.5) * 0.008 * end_face;
	float ring = length(radial * vec2(1.0, 1.28)) * (133.0 + 34.0 * seed) + (weather - 0.5) * 0.33 * end_face;
	float ring_width = fwidth(ring);
	float latewood = 1.0 - smoothstep(0.09, 0.19 + ring_width * 0.30, abs(fract(ring) - 0.5));
	latewood = mix(latewood, 0.30, smoothstep(0.22, 0.75, ring_width));
	float fibers = filtered_finish_noise(timber * vec3(185.0, 175.0, 9.0) + seed * 27.0);
	float pore = filtered_finish_noise(timber * vec3(305.0, 270.0, 31.0) + 5.1);

	// Drying checks run in from the exposed ends.
	float angle = atan(radial.x, radial.y);
	float end_check = 1.0 - smoothstep(0.020, 0.052, abs(angle - (seed - 0.5) * 0.88));
	end_check *= smoothstep(0.47, 0.57, abs(along)) * smoothstep(0.27, 0.68, weather);
	float dark_fibers = latewood * (0.48 + 0.19 * end_face) + 0.27 * (1.0 - fibers);
	vec3 heartwood = mix(vec3(0.073, 0.038, 0.020), vec3(0.121, 0.064, 0.032), seed);
	vec3 worn_wood = mix(heartwood, vec3(0.135, 0.098, 0.059), 0.46 * weather + 0.16 * end_face);
	float rail_distance = min(abs(wood_position.z - 5.17), abs(wood_position.z - 5.97));
	float oil = (1.0 - smoothstep(0.038, 0.125, rail_distance)) * (0.48 + 0.52 * wander);
	vec3 wood = worn_wood * (1.14 - 0.66 * dark_fibers - 0.46 * end_check) * (1.0 - 0.45 * oil);
	if (fine_detail) {
		float plate = (1.0 - smoothstep(0.088, 0.113, abs(across))) * (1.0 - smoothstep(0.110, 0.143, rail_distance));
		float weathered_end = smoothstep(0.43, 0.58, abs(along));
		wood *= (1.0 - 0.36 * plate) * (1.0 - 0.24 * (1.0 - smoothstep(0.008, 0.058, above)));
		wood = mix(wood, wood * vec3(1.21, 1.24, 1.19), weathered_end * weather);
	}
	ALBEDO = wood;
	ROUGHNESS = clamp(0.64 + 0.13 * latewood + 0.12 * pore - 0.20 * oil, 0.52, 0.86);
	SPECULAR = 0.29 + 0.12 * oil;
	NORMAL = finish_relief(VERTEX, geometric, 0.0018 * fibers + 0.00056 * pore
		- (0.00047 + 0.00053 * end_face) * latewood - 0.00078 * end_check);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(wood);
#endif
}
