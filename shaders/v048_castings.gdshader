shader_type spatial;
#include "compat_color.gdshaderinc"
#include "v048_foliage.gdshaderinc"
uniform bool blossom = false;

uniform sampler2D microfinish : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local_position;
varying vec3 local_normal;

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	if (blossom) {
		VERTEX = sway_blossoms(VERTEX, MODEL_MATRIX[3].xyz, 1.0);
	}
}

void fragment() {
	// Variations in blue enamel and burnished bronze are part of each cast profile.
	vec3 weight = abs(local_normal);
	vec2 uv = weight.y > max(weight.x, weight.z) ? local_position.xz :
		(weight.x > weight.z ? local_position.zy : local_position.xy);
	vec2 grain = texture(microfinish, uv * vec2(2.1, 3.7)).rb - 0.5;
	float brass = smoothstep(0.03, 0.20, COLOR.r - COLOR.b);
	float polish = mix(grain.g, grain.r, brass);
	vec3 paint = COLOR.rgb * mix(vec3(1.04, 1.03, 1.12), vec3(1.16, 1.03, 0.94), brass);
	ALBEDO = paint * (1.0 + polish * 0.16);
	// Only the desk indicator and reading-lamp glass use the low roughness flag.
	EMISSION = paint * (1.0 - step(0.12, UV.y)) * 1.65;
	METALLIC = UV.x;
	ROUGHNESS = clamp(UV.y + 0.085 * polish, 0.23, 0.81);
	CLEARCOAT = 0.13 - 0.06 * brass;
	CLEARCOAT_ROUGHNESS = 0.26;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(ALBEDO);
	EMISSION = linear_to_display(EMISSION);
#endif
}
