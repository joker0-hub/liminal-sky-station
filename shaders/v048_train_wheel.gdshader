shader_type spatial;

#include "v048_finish_details.gdshaderinc"
#include "compat_color.gdshaderinc"

// 列车锻钢车轮专用着色器：
// 1. 按 8 根精确轮轴中心实时物理滚转贴图与拉丝磨痕，精准排除门槛板与减震立柱；
// 2. 呈现真实径向车削各向异性金属扫光（Anisotropic Lathe Highlight）+ 冷银/暖金双色环境镜面反射。
uniform sampler2D wheel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D wheel_rmh : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D paint_radiance : filter_linear, repeat_enable;
uniform float train_travel_x = 0.0;
uniform bool dusk = false;
uniform vec3 sun_from = vec3(-0.69, 0.45, -0.56);

const float WHEEL_CENTER_Y = 11.154;
const float WHEEL_CENTER_Z = 5.570;
const float WHEEL_RADIUS = 0.457;
const float ROLL_RADIUS = 0.431;
uniform bool fine_detail = false;
// Measured on the four bogies of the current train-v048 GLB.
const float CENTRES[8] = float[8](-10.950, -9.050, -1.480, 0.420, 4.310, 6.210, 13.780, 15.680);
const float AXLE_X[8] = float[8](-5.070, -3.170, 6.308, 8.208, 10.190, 12.090, 15.980, 17.880);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 sample_sky_env(vec3 reflected) {
	vec2 uv = vec2(0.5 + atan(reflected.x, -reflected.z) / TAU,
		0.5 - asin(clamp(reflected.y, -1.0, 1.0)) / PI);
	vec3 sky = min(texture(paint_radiance, uv).rgb, vec3(1.55));
	if (dusk) {
		sky *= vec3(1.02, 0.88, 0.76);
	}
	return sky;
}

void fragment() {
	// 还原到列车静止基准坐标系，用于精确匹配 8 根轮轴圆心
	vec3 local_pos = world_pos - vec3(train_travel_x, 0.0, 0.0);
	float nearest_cx = fine_detail ? CENTRES[0] : AXLE_X[0];
	float best_dx = abs(local_pos.x - AXLE_X[0]);
	for (int i = 1; i < 8; i++) {
		float centre = fine_detail ? CENTRES[i] : AXLE_X[i];
		float d = abs(local_pos.x - centre);
		if (d < best_dx) {
			best_dx = d;
			nearest_cx = centre;
		}
	}

	vec2 dp = vec2(local_pos.x - nearest_cx, local_pos.y - WHEEL_CENTER_Y);
	float radial_dist = length(dp);
	// 精准锁定 16 只真正钢轮（半径 <= 0.475 且靠近轮对 Z 范围），门槛与弹簧立柱走静钢分支
	bool is_wheel = radial_dist < 0.478 && abs(local_pos.z - WHEEL_CENTER_Z) < 0.46;

	vec3 world_normal = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	float ndotv = clamp(dot(world_normal, eye), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 3.2);
	vec3 sun_dir = normalize(sun_from);

	if (is_wheel) {
		// 物理纯滚动旋转角：列车向 +X 进站时轮顶向 +X 顺时针滚转
		float wheel_angle = -train_travel_x / ROLL_RADIUS;
		// 为不同轮轴增加固定相位偏移，避免 8 组轮子螺栓和减重孔整齐同相
		float axle_phase = fract(abs(nearest_cx) * 0.371) * TAU;
		float a = -wheel_angle + axle_phase;
		float ca = cos(a);
		float sa = sin(a);
		vec2 rot_dp = vec2(dp.x * ca - dp.y * sa, dp.x * sa + dp.y * ca);

		// 判断轮盘侧面 vs 外圈抛光踏面（轮轴沿 Z 方向）
		float tread_mask = 1.0 - smoothstep(0.22, 0.74, abs(world_normal.z));
		vec2 disc_uv = clamp(rot_dp / (WHEEL_RADIUS * 1.015) * 0.5 + 0.5, vec2(0.002), vec2(0.998));

		vec3 map_alb = texture(wheel_albedo, disc_uv).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		map_alb = display_to_linear(map_alb);
#endif
		vec3 map_rmh = texture(wheel_rmh, disc_uv).rgb;
		float map_rough = map_rmh.r;
		float map_metal = map_rmh.g;
		float map_height = map_rmh.b;

		// 踏面周向磨亮车削纹与滚转擦痕（随车轮同步卷动）
		float rot_theta = atan(rot_dp.y, rot_dp.x);
		float tread_streak = sin(rot_theta * 18.0) * 0.5 + 0.5;
		float tread_scuff = filtered_finish_noise(vec3(rot_dp * 28.0, local_pos.z * 32.0));
		float lathe_fine = filtered_finish_noise(vec3(radial_dist * 190.0, rot_theta * 3.0, local_pos.z * 24.0));

		// 踏面呈高亮镜面冷银淬火钢，带细腻滚转磨痕
		vec3 tread_steel = mix(vec3(0.46, 0.52, 0.60), vec3(0.76, 0.80, 0.86), 0.45 + 0.35 * tread_scuff + 0.20 * tread_streak);
		vec3 base_albedo = mix(map_alb, tread_steel, tread_mask);
		float roughness = mix(map_rough, 0.14 + 0.10 * tread_scuff, tread_mask);
		float metallic = mix(map_metal, 0.96, tread_mask);

		// 轮盘切向各向异性金属扫光（车削同心圆独有的“蝴蝶结”流光！）
		vec3 radial_dir = normalize(vec3(dp.x, dp.y, 0.0001));
		vec3 tangent_dir = normalize(vec3(-radial_dir.y, radial_dir.x, 0.0));
		// 主光源（北侧暮光）+ 南侧冷蓝天光的双方向各向异性高光
		vec3 half_sun = normalize(sun_dir + eye);
		vec3 sky_key = normalize(vec3(0.32, 0.65, 0.68));
		vec3 half_sky = normalize(sky_key + eye);
		float t_sun = dot(tangent_dir, half_sun);
		float t_sky = dot(tangent_dir, half_sky);
		float aniso_sun = pow(sqrt(max(0.0, 1.0 - t_sun * t_sun)), mix(14.0, 34.0, 1.0 - roughness));
		float aniso_sky = pow(sqrt(max(0.0, 1.0 - t_sky * t_sky)), mix(10.0, 26.0, 1.0 - roughness));
		// 随旋转的轮盘加强筋、螺栓与车削纹动态调制扫光强度
		float aniso_mask = (1.0 - tread_mask) * smoothstep(0.18, 0.92, map_metal) * (0.45 + 0.55 * map_height);

		// 浮雕法线凹凸（让减重孔、辐筋、黄铜螺栓与同心车刀纹呈现真实立体折光）
		float relief = mix(map_height * 0.0038 + lathe_fine * 0.0005, tread_scuff * 0.0006, tread_mask);
		NORMAL = finish_relief(VERTEX, normalize(NORMAL), relief);
		vec3 detailed_normal = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);

		// 环境镜面反射：冷蓝天光 + 暖金暮光金属反光
		vec3 refl_ray = reflect(-eye, detailed_normal);
		vec3 env_sky = sample_sky_env(refl_ray);
		vec3 metal_tint = mix(vec3(0.84, 0.90, 1.0), base_albedo * 1.45, 0.65);
		vec3 env_spec = env_sky * metal_tint * mix(0.28, 0.95, fresnel) * metallic;
		// 踏面与轮缘额外叠加一道锐利冷银/暖金掠射反射带
		float rim_sheen = smoothstep(0.76, 0.95, radial_dist / WHEEL_RADIUS) + tread_mask * 0.85;
		vec3 warm_rim = vec3(1.0, 0.72, 0.42) * pow(max(0.0, dot(refl_ray, sun_dir)), 16.0) * (0.35 + 0.85 * rim_sheen);
		vec3 cold_rim = vec3(0.58, 0.78, 1.0) * pow(max(0.0, dot(refl_ray, sky_key)), 12.0) * (0.22 + 0.55 * rim_sheen);

		vec3 aniso_glow = (vec3(1.0, 0.78, 0.52) * aniso_sun * 0.48 + vec3(0.68, 0.84, 1.0) * aniso_sky * 0.36) * aniso_mask * (0.55 + 0.45 * fresnel);
		vec3 spec_emission = env_spec * (0.36 + 0.64 * (1.0 - roughness)) + aniso_glow + warm_rim * 0.55 + cold_rim * 0.42;

		ALBEDO = base_albedo;
		METALLIC = metallic;
		ROUGHNESS = clamp(roughness, 0.12, 0.78);
		SPECULAR = 0.62;
		CLEARCOAT = mix(0.18, 0.42, tread_mask);
		CLEARCOAT_ROUGHNESS = mix(0.22, 0.12, tread_mask);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		ALBEDO = linear_to_display(ALBEDO);
		EMISSION = linear_to_display(spec_emission + base_albedo * 0.045);
#else
		EMISSION = spec_emission * 0.45;
#endif
	} else {
		// 共用材质的非车轮精钢配件（门槛板与减震立柱）：拉丝精钢质感，保持静止
		float brush = filtered_finish_noise(local_pos * vec3(45.0, 140.0, 90.0));
		float patina = finish_patina(local_pos * 7.5);
		vec3 steel = mix(vec3(0.22, 0.27, 0.34), vec3(0.48, 0.54, 0.62), patina * 0.65 + brush * 0.35);
		vec3 refl_ray = reflect(-eye, world_normal);
		vec3 env_sky = sample_sky_env(refl_ray);
		ALBEDO = steel;
		METALLIC = 0.86;
		ROUGHNESS = mix(0.24, 0.40, brush);
		CLEARCOAT = 0.15;
		CLEARCOAT_ROUGHNESS = 0.20;
		NORMAL = finish_relief(VERTEX, normalize(NORMAL), brush * 0.0007);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		ALBEDO = linear_to_display(ALBEDO);
		EMISSION = linear_to_display(steel * (0.06 + env_sky * (0.18 + 0.34 * fresnel)));
#else
		EMISSION = steel * env_sky * 0.12;
#endif
	}
}
