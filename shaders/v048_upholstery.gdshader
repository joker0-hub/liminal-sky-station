shader_type spatial;
#include "v048_finish_details.gdshaderinc"
#include "v048_microfinish.gdshaderinc"
#include "compat_color.gdshaderinc"

uniform sampler2D original_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local_normal;
varying vec3 local_position;

void vertex() {
	local_normal = NORMAL;
	local_position = VERTEX;
}

void fragment() {
	vec3 base = texture(original_albedo, UV).rgb;
	ALBEDO = base;
	ROUGHNESS = 0.9;
	if (fine_detail) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 pigment = display_to_linear(base);
#else
		vec3 pigment = base;
#endif
		// One authored seat atlas contains orange fabric, navy supports and brass hardware.
		float warmth = pigment.r - pigment.b;
		float gold = smoothstep(0.34, 0.58, pigment.g / max(0.01, pigment.r)) * smoothstep(0.08, 0.36, warmth);
		float fabric = smoothstep(0.055, 0.21, warmth) * (1.0 - gold);
		float frame = smoothstep(0.012, 0.07, pigment.b - pigment.r);
		vec4 sample_height = finish_project(local_position * 4.1, local_normal);
		float thread = sample_height.a * fabric;
		ALBEDO *= 1.0 + 0.34 * thread;
		ROUGHNESS = 0.90 - 0.096 * fabric - 0.115 * thread - 0.54 * gold - 0.48 * frame;
		METALLIC = gold * 0.56 + frame * 0.31;
		RIM = 0.125 * fabric;
		RIM_TINT = 0.84;
		NORMAL = finish_relief(VERTEX, normalize(NORMAL), 0.00042 * thread + 0.0001 * gold * sample_height.r);
	}
}
