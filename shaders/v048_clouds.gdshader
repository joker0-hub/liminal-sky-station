shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

#include "cloud_palette.gdshaderinc"
#include "volume_rays.gdshaderinc"
#include "compat_color.gdshaderinc"

uniform sampler3D billow_field : filter_linear, repeat_enable;
uniform bool fine_detail = false;
uniform sampler3D cloud_field : filter_linear, repeat_disable;
uniform sampler2D depth_buffer : hint_depth_texture, filter_nearest;
uniform vec3 cloud_min;
uniform vec3 cloud_max;
uniform float authored_density_max = 1.2;
uniform float extinction = 1.31;
uniform float brightness = 1.0;
uniform int march_steps = 124;
uniform bool dusk = false;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
varying vec3 box_world_position;

vec3 dusk_cloud_color(float tone) {
	const vec3 shade = vec3(0.055, 0.062, 0.205);
	const vec3 violet = vec3(0.165, 0.105, 0.285);
	const vec3 rose = vec3(0.520, 0.205, 0.275);
	const vec3 coral = vec3(0.980, 0.390, 0.195);
	const vec3 amber = vec3(1.260, 0.680, 0.255);
	const vec3 gold = vec3(1.380, 0.940, 0.500);
	vec3 c = mix(shade, violet, smoothstep(0.00, 0.26, tone));
	c = mix(c, rose, smoothstep(0.20, 0.46, tone));
	c = mix(c, coral, smoothstep(0.40, 0.66, tone));
	c = mix(c, amber, smoothstep(0.58, 0.84, tone));
	return mix(c, gold, smoothstep(0.78, 1.00, tone));
}

vec3 night_cloud_color(float tone) {
	// 蓝调星夜月光云海：压深深海靛蓝暗部 -> 薰衣草蓝中调 -> 清冷银蓝亮边，大幅凸显车站暖金对比
	const vec3 deep_indigo = vec3(0.010, 0.022, 0.068);
	const vec3 midnight = vec3(0.024, 0.048, 0.118);
	const vec3 lavender_blue = vec3(0.052, 0.088, 0.182);
	const vec3 silver_blue = vec3(0.112, 0.175, 0.300);
	const vec3 moon_rim = vec3(0.195, 0.290, 0.440);
	vec3 c = mix(deep_indigo, midnight, smoothstep(0.00, 0.28, tone));
	c = mix(c, lavender_blue, smoothstep(0.24, 0.54, tone));
	c = mix(c, silver_blue, smoothstep(0.48, 0.80, tone));
	return mix(c, moon_rim, smoothstep(0.74, 1.00, tone));
}

void vertex() {
	box_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 origin = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(box_world_position - origin);
	vec2 interval = volume_span(origin, ray, cloud_min, cloud_max);
	float start = interval.x;
	if (interval.y <= start) discard;
	float end = min(interval.y, opaque_distance(depth_buffer, SCREEN_UV, INV_PROJECTION_MATRIX) - 0.05);
	if (end <= start) discard;

	float stride = max(0.38, (end - start) / float(march_steps));
	// A fixed spatial offset breaks up long parallel steps without temporal noise.
	float dither = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float distance_along_ray = start + stride * (0.17 + 0.66 * dither);
	vec3 inverse_span = 1.0 / (cloud_max - cloud_min);
	vec3 uvw = (origin + distance_along_ray * ray - cloud_min) * inverse_span;
	vec3 uv_step = ray * stride * inverse_span;
	float absorption = authored_density_max * extinction * stride;
	float transmission = 1.0;
	float illumination = 0.0;
	float elevation = 0.0;
	vec3 weighted_pos = vec3(0.0);
	// 在循环外计算时间相位，循环内改用零三角函数的轻量折线波，保障 WebGL 2 高帧率
	float drift_t = TIME * 0.022;
	float gust_t = TIME * 0.014;
	vec3 global_sway = vec3(sin(TIME * 0.09) * 0.008, sin(TIME * 0.065) * 0.005, cos(TIME * 0.08) * 0.007);
	// Advection in the same frame as the VDB, with a slower upper layer.
	vec3 billow_scale = (cloud_max - cloud_min) / vec3(24.0, 33.0, 24.0);
	vec3 billow_wind = vec3(-9.0, 0.0, 4.0) * (TIME / 3600.0);
	for (int step_index = 0; step_index < march_steps; step_index++) {
		if (distance_along_ray > end || transmission < 0.009) break;
		float edge_fade = smoothstep(0.0, 0.10, min(min(uvw.x, 1.0 - uvw.x), min(uvw.z, 1.0 - uvw.z)));
		float wave_x = abs(fract(uvw.z * 1.15 + drift_t) - 0.5) * 4.0 - 1.0;
		float wave_z = abs(fract(uvw.x * 1.05 - gust_t) - 0.5) * 4.0 - 1.0;
		vec3 sample_uvw = uvw + (global_sway + vec3(wave_x * 0.009, (wave_x + wave_z) * 0.003, wave_z * 0.008)) * edge_fade;
		vec2 folds = vec2(0.0);
		if (fine_detail && uvw.y > 0.24) {
			float crest = edge_fade * smoothstep(0.24, 0.60, uvw.y) * (1.0 - smoothstep(0.88, 1.0, uvw.y));
			vec3 coordinates = sample_uvw * billow_scale + billow_wind;
			folds = (textureLod(billow_field, coordinates, 0.0).rg - 0.5) * crest;
			sample_uvw.y -= 0.143 * folds.x;
		}
		vec2 data = textureLod(cloud_field, sample_uvw, 0.0).rg;
		data.r *= 1.0 + 0.28 * folds.x;
		data.g = clamp(data.g + 0.45 * folds.y + 0.18 * folds.x, 0.0, 1.0);
		if (data.r > 0.0) {
			float contribution = transmission * (1.0 - exp(-data.r * absorption));
			illumination += contribution * data.g;
			elevation += contribution * uvw.y;
			weighted_pos += contribution * (origin + distance_along_ray * ray);
			transmission -= contribution;
		}
		distance_along_ray += stride;
		uvw += uv_step;
	}
	float alpha = 1.0 - transmission;
	if (alpha < 0.002) discard;
	float sky_fill = smoothstep(0.27, 0.94, elevation / alpha);
	float tone = clamp(1.28 * illumination / alpha + 0.105 * sky_fill - 0.13, 0.0, 1.0);
	vec3 cloud_pos = weighted_pos / alpha;
	if (fine_detail) {
		// Keep distant clouds quiet. Bring broken light to nearby edges only.
		vec3 surface = (cloud_pos - cloud_min) * inverse_span + global_sway;
		vec3 ripple = surface * billow_scale * 2.3 + 2.0 * billow_wind;
		vec2 highlight = textureLod(billow_field, ripple, 0.0).rg - 0.5;
		float near_field = 1.0 - smoothstep(40.0, 90.0, length(cloud_pos - origin));
		float shade = exp(-0.022 * pow(abs(cloud_pos.z - 2.5), 2.0)) * (1.0 - smoothstep(47.0, 60.0, abs(cloud_pos.x - 4.0)));
		tone = clamp(tone + (0.085 * highlight.y + 0.055 * highlight.x) * near_field - 0.08 * shade * (1.0 - night_blend), 0.0, 1.0);
	}
	vec3 color = cloud_color(tone) * (1.10 + 0.32 * tone) * brightness;
	if (dusk) {
		color *= mix(vec3(0.99, 0.97, 0.96), vec3(0.98, 0.86, 0.74), smoothstep(0.35, 0.92, tone));
	}
	if (dusk_blend > 0.001) {
		vec3 dusk_col = dusk_cloud_color(tone) * (1.02 + 0.24 * tone) * brightness;
		color = mix(color, dusk_col, dusk_blend);
	}
	if (night_blend > 0.001) {
		vec3 night_col = night_cloud_color(tone) * (0.95 + 0.30 * tone) * brightness;
		// 车站穹顶与桥拱暖灯对贴近桥梁下方薄雾云层的柔和琥珀漫反射
		float dx = max(abs(cloud_pos.x - 4.0) - 46.0, 0.0);
		float dz = abs(cloud_pos.z - 0.5);
		float dy = max(10.5 - cloud_pos.y, 0.0);
		float bridge_prox = exp(-(dx * dx * 0.0022 + dz * dz * 0.0085 + dy * dy * 0.011));
		float hall_prox = exp(-((cloud_pos.x - 14.0) * (cloud_pos.x - 14.0) * 0.0018 + dz * dz * 0.012 + dy * dy * 0.014));
		night_col += vec3(0.62, 0.34, 0.11) * (bridge_prox * 0.38 + hall_prox * 0.52);
		color = mix(color, night_col, night_blend);
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	color = linear_to_display(color);
#endif
	ALBEDO = color;
	ALPHA = alpha;
}
