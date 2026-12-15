shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

#include "compat_color.gdshaderinc"
#include "v048_platform_wind.gdshaderinc"

// 拱窗斜光束内的双层暖金浮尘微粒（亮金星芯 + 琥珀外晕，纯 GPU 顶点动画）
uniform vec3 sun_from = vec3(-0.69, 0.45, -0.56);
uniform vec3 dust_core_color = vec3(1.0, 0.90, 0.56);
uniform vec3 dust_halo_color = vec3(1.0, 0.62, 0.20);
uniform float brightness = 1.35;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;

varying float mote_alpha;

void vertex() {
	// INSTANCE_CUSTOM: x=初始相位, y=漂浮速度倍率, z=尺寸, w=轨迹半径
	float seed = INSTANCE_CUSTOM.x;
	float speed = INSTANCE_CUSTOM.y;
	float size = INSTANCE_CUSTOM.z;
	float drift_radius = INSTANCE_CUSTOM.w;

	// 以 24 秒为周期缓慢随斜光轻漂并在首尾平滑淡入淡出
	float cycle = fract(TIME * 0.042 * speed + seed);
	float fade = smoothstep(0.0, 0.18, cycle) * (1.0 - smoothstep(0.78, 1.0, cycle));

	vec3 base_pos = MODEL_MATRIX[3].xyz;
	float t = TIME * speed + seed * 62.8318;
	vec3 sway = vec3(
		sin(t * 0.58 + seed * 11.0) * drift_radius + (cycle - 0.5) * 0.55,
		sin(t * 0.41 + seed * 19.0) * (drift_radius * 0.65) + (cycle - 0.5) * 0.32,
		cos(t * 0.51 + seed * 17.0) * drift_radius + (cycle - 0.5) * 0.48
	);
	sway.xz += platform_air(base_pos) * (.34 + .12 * speed);
	vec3 world_pos = base_pos + sway;

	// 距离相机过近或过远时柔和隐去，保证中前月台与拱窗斜光内清晰可见
	float cam_dist = distance(CAMERA_POSITION_WORLD, world_pos);
	if (fine_air) {
		size *= mix(.37, .77, smoothstep(1.5, 10., cam_dist));
		fade *= .76;
	}
	float dist_fade = smoothstep(1.2, 3.2, cam_dist) * (1.0 - smoothstep(24.0, 38.0, cam_dist));

	// 迎向阳光方向时微粒更通透，并伴随轻柔闪烁
	vec3 view_dir = normalize(world_pos - CAMERA_POSITION_WORLD);
	float scatter = 0.58 + 0.42 * smoothstep(-0.25, 0.85, dot(view_dir, normalize(sun_from)));
	float twinkle = 0.57 + 0.17 * sin(TIME * (0.75 + speed * 0.6) + seed * 43.0);
	mote_alpha = fade * dist_fade * scatter * twinkle;

	// 构造始终朝向相机的 Billboard 局部顶点（实例基矩阵为单位阵，局部偏移即世界偏移）
	vec3 cam_right = vec3(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = vec3(INV_VIEW_MATRIX[1].xyz);
	VERTEX = sway + (cam_right * VERTEX.x + cam_up * VERTEX.y) * size;
}

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float r2 = dot(centered, centered);
	if (r2 >= 1.0) discard;
	// 双层光晕：精致亮金核心 + 浓郁琥珀外晕，清晰梦幻且不发白
	float core = exp(-r2 * 7.2);
	float halo = exp(-r2 * 2.35) * (1.0 - r2);
	float shape = core * 0.85 + halo * 0.72;
	float alpha = min(1.0, shape * mote_alpha * brightness * mix(1.0, 1.15, dusk_blend) * mix(1.0, 0.68, night_blend));
	if (alpha < 0.005) discard;
	vec3 core_col = mix(dust_core_color, vec3(1.0, 0.78, 0.42), dusk_blend);
	core_col = mix(core_col, vec3(1.0, 0.86, 0.54), night_blend);
	vec3 halo_col = mix(dust_halo_color, vec3(1.0, 0.44, 0.16), dusk_blend);
	halo_col = mix(halo_col, vec3(1.0, 0.56, 0.18), night_blend);
	vec3 col = mix(halo_col, core_col, clamp(core * 1.10, 0.0, 1.0));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	col = linear_to_display(col);
#endif
	ALBEDO = col;
	ALPHA = alpha;
}
