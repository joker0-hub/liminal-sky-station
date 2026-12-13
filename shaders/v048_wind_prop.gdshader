shader_type spatial;
render_mode cull_disabled;
#include "v048_foliage.gdshaderinc"

// 旗帜与绣球花盆共用轻风顶点动画着色器，兼容 WebGL 2 与 Forward+。
uniform sampler2D original_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness_base = 0.5;
uniform float metalness = 0.0;
// 1 = 月台悬挂燕尾旗（顶部固定、下摆轻拂）；2 = 绣球花盆（陶盆静止、上方花叶微颤）
uniform int wind_mode = 1;
uniform float wind_strength = 1.0;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	if (wind_mode == 1) {
		// 燕尾旗局部高度范围 [-1.549, -0.115]，顶部挂杆处保持零位移
		float hang = clamp((-0.115 - VERTEX.y) / 1.434, 0.0, 1.0);
		float sway_weight = hang * hang;
		float phase = world_origin.x * 0.43 + world_origin.z * 0.31;
		float wave_main = sin(TIME * 1.45 - hang * 3.1 + phase);
		float wave_flutter = sin(TIME * 3.05 - hang * 6.2 + VERTEX.x * 4.5 + phase * 1.7);
		float gust = 0.72 + 0.28 * sin(TIME * 0.42 + phase * 0.6);
		float disp_z = (wave_main * 0.052 + wave_flutter * 0.015) * sway_weight * gust * wind_strength;
		float disp_x = (0.016 + 0.012 * sin(TIME * 0.95 - hang * 2.2 + phase)) * sway_weight * gust * wind_strength;
		VERTEX.xz += platform_air(world_origin) * (.078 * sway_weight * wind_strength);
		VERTEX.z += disp_z;
		VERTEX.x += disp_x;
		VERTEX.y += abs(disp_z) * 0.14;
		// 随布浪微调法线，保留斜光下的柔软织物明暗起伏
		float slope = (cos(TIME * 1.45 - hang * 3.1 + phase) * 0.18 + cos(TIME * 3.05 - hang * 6.2 + phase * 1.7) * 0.08) * sway_weight;
		NORMAL = normalize(NORMAL + vec3(0.0, slope * 0.35, 0.0));
	} else if (wind_mode == 2) {
		// 绣球花盆局部高度范围 [0.0, 1.0]，0.47 以下陶盆静止，上方花叶随风轻颤
		VERTEX = sway_blossoms(VERTEX, world_origin, wind_strength);
	}
}

void fragment() {
	vec3 color = texture(original_albedo, UV).rgb;
	ALBEDO = color;
	ROUGHNESS = roughness_base;
	METALLIC = metalness;
}
