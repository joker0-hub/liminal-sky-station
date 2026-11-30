shader_type sky;

#include "compat_color.gdshaderinc"

uniform sampler2D world_map : filter_linear_mipmap, repeat_enable;
uniform float sky_energy = 1.0;
uniform vec3 sun_from;
uniform bool dusk = false;

void sky() {
	vec3 ray = EYEDIR;
	vec2 sky_uv = vec2(0.5 + atan(ray.x, -ray.z) / TAU, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
	vec3 balance = mix(vec3(0.84, 0.94, 1.0), vec3(0.52, 0.78, 1.04), smoothstep(-0.08, 0.30, ray.y));
	COLOR = textureLod(world_map, sky_uv, 0.0).rgb * balance * sky_energy;
	float alignment = dot(ray, sun_from);
	// 柔和化太阳轮廓，并叠加密集日冕与宽幅桃金暮霞大气散射，消除硬白点感
	float disc = smoothstep(0.999935, 0.999985, alignment);
	float inner_corona = exp2((alignment - 1.0) * 620.0);
	float wide_glow = exp2((alignment - 1.0) * 42.0);
	float horizon_warmth = smoothstep(-0.12, 0.28, ray.y) * (1.0 - smoothstep(0.16, 0.62, ray.y)) * smoothstep(0.15, 0.95, alignment);
	if (dusk) {
		// 克制太阳硬白点与日冕曝光，让桥拱仰视天空清澈柔和不刺眼
		COLOR += vec3(1.0, 0.84, 0.62) * (0.85 * disc);
		COLOR += vec3(1.0, 0.70, 0.44) * (0.14 * inner_corona + 0.10 * wide_glow);
		COLOR += vec3(1.0, 0.60, 0.40) * (0.09 * horizon_warmth);
	} else {
		COLOR += vec3(1.0, 0.82, 0.58) * (6.2 * disc);
		COLOR += vec3(1.0, 0.70, 0.44) * (0.22 * inner_corona + 0.08 * wide_glow);
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	COLOR = linear_to_display(COLOR);
#endif
}
