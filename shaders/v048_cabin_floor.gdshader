shader_type spatial;
render_mode cull_disabled;

#include "v048_finish_details.gdshaderinc"
#include "compat_color.gdshaderinc"

uniform sampler2D floor_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool aisle = true;
uniform vec4 ceiling_lights[6];

varying vec3 floor_position;

void vertex() {
	floor_position = VERTEX;
}

void fragment() {
	vec3 base = texture(floor_color, UV).rgb;
	vec3 texture_position = floor_position * vec3(91.0, 100.0, 186.0);
	float grain = 0.74 * filtered_finish_noise(texture_position)
		+ 0.26 * filtered_finish_noise(texture_position * 1.7 + 2.1);
	float grain_tone = mix(0.57, 1.43, grain);
	float tone = dot(base, vec3(0.27, 0.60, 0.13));
	vec3 charcoal = vec3(0.252, 0.234, 0.215) + vec3((tone - 0.26) * 0.35);
	float seams = 0.0;
	if (aisle) {
		float cross_distance = abs(fract(floor_position.x / 0.96 + 0.5) - 0.5) * 0.96;
		float cross_joint = 1.0 - smoothstep(0.0005, 0.004 + 0.5 * fwidth(floor_position.x), cross_distance);
		float center_joint = 1.0 - smoothstep(0.0, 0.003 + 0.5 * fwidth(floor_position.z), abs(floor_position.z));
		seams = max(0.16 * cross_joint, 0.105 * center_joint);
	}
	ALBEDO = mix(charcoal, base * vec3(1.02, 0.91, 0.81), aisle ? 0.16 : 0.57) * grain_tone * (1.0 - seams);
	ROUGHNESS = (aisle ? 0.27 : 0.48) + 0.21 * grain + seams * 0.35;
	SPECULAR = aisle ? 0.51 : 0.36;

	vec3 normal = normalize(NORMAL);
	vec3 surface_world = (MODEL_MATRIX * vec4(floor_position, 1.0)).xyz;
	vec3 camera_delta = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - surface_world);
	vec2 ray_slope = -camera_delta.xz / max(camera_delta.y, 0.03);
	float sheen = 0.0;
	// Sample the broad reflected ceiling lights in railcar space as the view moves.
	for (int i = 0; i < 6; i++) {
		vec3 lamp = ceiling_lights[i].xyz - floor_position;
		vec2 spread = (ray_slope * lamp.y - lamp.xz) / vec2(2.35, 0.85);
		float width = dot(spread, spread);
		float nearby = 1.0 - smoothstep(4.8, 10.0, abs(lamp.x));
		sheen += (0.66 * exp2(-1.8 * width) + 0.34 * exp2(-5.0 * width)) * nearby * ceiling_lights[i].w;
	}
	float facing = clamp(normalize(camera_delta).y, 0.0, 1.0);
	float gloss = (0.72 + 0.28 * pow(1.0 - facing, 1.8)) * smoothstep(0.045, 0.15, facing);
	float reflection = sheen * gloss * grain_tone * (1.0 - seams) * (aisle ? 0.36 : 0.055);
	EMISSION = linear_to_display(vec3(1.0, 0.85, 0.68) * reflection);
	NORMAL = finish_relief(VERTEX, normal, 0.00135 * grain);
}
