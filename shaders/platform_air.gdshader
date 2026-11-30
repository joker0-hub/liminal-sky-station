shader_type fog;

#include "platform_sunlight.gdshaderinc"

uniform vec3 sun_from;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;

void fog() {
	float edges = 1.0 - smoothstep(-0.36, 0.0, SDF);
	// 晴昼保持原状；暮光增强暖橘斜光；蓝调星夜大幅衰减太阳体积光柱避免出戏
	float density_scale = mix(1.0, 1.32, dusk_blend) * mix(1.0, 0.06, night_blend);
	DENSITY = 0.038 * density_scale * platform_sunlight(WORLD_POSITION, sun_from, 3.0) * edges;
	vec3 col = mix(vec3(0.96, 0.94, 0.89), vec3(1.12, 0.62, 0.34), dusk_blend);
	col = mix(col, vec3(0.32, 0.48, 0.78), night_blend);
	ALBEDO = col;
}
