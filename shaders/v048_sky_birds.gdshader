shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "compat_color.gdshaderinc"

// 远空云海滑翔飞鸟（纯 GPU 椭圆航线 + 拍翅与滑翔节奏）
uniform vec3 sun_from = vec3(-0.69, 0.45, -0.56);
uniform vec3 bird_lit = vec3(1.0, 0.94, 0.86);
uniform vec3 bird_shadow = vec3(0.42, 0.54, 0.72);
uniform vec3 sky_haze = vec3(0.58, 0.72, 0.90);
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;

varying float wing_light;
varying float distance_haze;

vec3 orbit_point(float angle, float radius_x, float radius_z, float bob_amp, float seed) {
	return vec3(
		cos(angle) * radius_x,
		sin(angle * 2.0 + seed * 6.2831) * bob_amp + sin(angle * 0.5 + seed * 3.1) * (bob_amp * 0.55),
		sin(angle) * radius_z
	);
}

void vertex() {
	// INSTANCE_CUSTOM: x=初始相位(0~1), y=角速度(rad/s), z=椭圆长半轴, w=缩放
	float seed = INSTANCE_CUSTOM.x;
	float angular_speed = INSTANCE_CUSTOM.y;
	float radius_x = INSTANCE_CUSTOM.z;
	float radius_z = radius_x * (0.62 + 0.24 * fract(seed * 7.31));
	float scale_bird = INSTANCE_CUSTOM.w;
	float bob_amp = 1.35 + 1.15 * fract(seed * 13.7);

	float angle = TIME * angular_speed + seed * 6.2831853;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 local_pos = orbit_point(angle, radius_x, radius_z, bob_amp, seed);
	vec3 next_pos = orbit_point(angle + 0.045, radius_x, radius_z, bob_amp, seed);

	vec3 forward = normalize(next_pos - local_pos);
	vec3 right = normalize(cross(forward, vec3(0.0, 1.0, 0.0)));
	vec3 up = normalize(cross(right, forward));

	// 模拟海鸥“轻拍几下 → 展开滑翔”的自然节奏
	float glide_cycle = fract(TIME * 0.145 + seed * 3.7);
	float flap_envelope = smoothstep(0.0, 0.07, glide_cycle) * (1.0 - smoothstep(0.32, 0.44, glide_cycle));
	float flap_phase = TIME * (5.2 + fract(seed * 5.1) * 1.4) + seed * 19.0;
	float span = abs(VERTEX.x);
	float flap_y = sin(flap_phase - span * 0.85) * 0.34 * flap_envelope * span;
	// 滑翔时保持微微上翘的舒展翼弧
	float glide_arch = 0.07 * span * span * (1.0 - flap_envelope * 0.6);

	vec3 bird_vertex = VERTEX;
	bird_vertex.y += flap_y + glide_arch;
	bird_vertex.z += sin(flap_phase) * 0.04 * flap_envelope * span;
	bird_vertex *= scale_bird;

	// 转弯时轻微向内侧压坡度（Banking）
	float bank = -0.22 * sign(angular_speed);
	float cb = cos(bank);
	float sb = sin(bank);
	vec3 banked_right = right * cb + up * sb;
	vec3 banked_up = up * cb - right * sb;

	vec3 local_vertex = local_pos
		+ banked_right * bird_vertex.x
		+ banked_up * bird_vertex.y
		+ forward * bird_vertex.z;
	vec3 world_pos = center + local_vertex;

	vec3 world_normal = normalize(banked_up + banked_right * (VERTEX.x * 0.35));
	wing_light = clamp(dot(world_normal, normalize(sun_from)) * 0.5 + 0.55, 0.0, 1.0);
	float cam_dist = distance(CAMERA_POSITION_WORLD, world_pos);
	distance_haze = smoothstep(42.0, 210.0, cam_dist);

	// 实例基矩阵为单位阵，直接写入局部顶点以完整走引擎原生投影与深度路径
	VERTEX = local_vertex;
}

void fragment() {
	if (night_blend > 0.75) discard;
	vec3 lit_c = mix(bird_lit, vec3(1.12, 0.72, 0.44), dusk_blend);
	lit_c = mix(lit_c, vec3(0.22, 0.32, 0.52), night_blend);
	vec3 shd_c = mix(bird_shadow, vec3(0.24, 0.16, 0.32), dusk_blend);
	shd_c = mix(shd_c, vec3(0.05, 0.09, 0.20), night_blend);
	vec3 haze_c = mix(sky_haze, vec3(0.55, 0.30, 0.34), dusk_blend);
	haze_c = mix(haze_c, vec3(0.04, 0.09, 0.22), night_blend);
	vec3 color = mix(shd_c, lit_c, smoothstep(0.2, 0.85, wing_light));
	color = mix(color, haze_c, distance_haze * 0.52);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	color = linear_to_display(color);
#endif
	ALBEDO = color;
}
