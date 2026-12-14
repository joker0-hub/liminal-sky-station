shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

#include "compat_color.gdshaderinc"

uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 balance = vec3(1.0);
uniform float opacity = 1.0;
uniform vec3 matte = vec3(0.42, 0.55, 0.83);
uniform float matte_blend = 0.06;
uniform float side_feather = 0.115;
uniform float bottom_feather = 0.34;
uniform bool sunlit_cloud = true;
uniform bool dusk = false;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
varying float cloud_position_z;
varying vec3 sky_location;

float card_hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sunlit_cloud) {
		// 仅让 E01 云层画片缓慢绕场轻漂与微幅浮沉，E04 远景浮城与远桥保持稳固
		vec3 card_center = MODEL_MATRIX[3].xyz;
		float phase = atan(card_center.z, card_center.x) * 2.0 + card_center.y * 0.09;
		float speed = mix(0.045, 0.095, smoothstep(-10.0, 75.0, card_center.y));
		float sway_angle = sin(TIME * speed + phase) * 0.016;
		float c = cos(sway_angle);
		float s = sin(sway_angle);
		vec3 shifted_world = vec3(
			world_pos.x * c - world_pos.z * s,
			world_pos.y + sin(TIME * (speed * 1.45) + phase * 1.7) * 0.75,
			world_pos.x * s + world_pos.z * c
		);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(shifted_world, 1.0)).xyz;
		world_pos = shifted_world;
	}
	cloud_position_z = world_pos.z;
	sky_location = world_pos;
}

void fragment() {
	vec4 ink = texture(artwork, UV);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ink.rgb = display_to_linear(ink.rgb);
#endif
	float from_bottom = 1.0 - UV2.y;
	float ends = smoothstep(0.0, side_feather, min(UV2.x, 1.0 - UV2.x));
	float base = smoothstep(0.0, bottom_feather, from_bottom);
	float top = 1.0 - smoothstep(0.94, 1.0, from_bottom);
	float coverage = smoothstep(0.065, 0.960, ink.a) * opacity * ends * base * top;
	if (coverage < 0.008) discard;
	vec3 pigment = mix(ink.rgb, matte, matte_blend);
	float luma = dot(pigment, vec3(0.2126, 0.7152, 0.0722));
	if (sunlit_cloud) {
		float facing_sunset = mix(0.22, 0.68, smoothstep(-190.0, 370.0, -cloud_position_z));
		float cloud_edge = smoothstep(0.23, 0.92, luma);
		pigment *= dusk
			? 1.04 * mix(vec3(1.0), vec3(1.02, 0.84, 0.70), cloud_edge * mix(0.46, 0.72, facing_sunset))
			: 1.07 * mix(vec3(1.0), vec3(1.12, 1.01, 0.92), facing_sunset * cloud_edge * 0.40);
	}
	vec3 color = pigment * balance;

	if (dusk_blend > 0.001) {
		vec3 dusk_col;
		if (sunlit_cloud) {
			float facing_sunset = mix(0.22, 0.94, smoothstep(-200.0, 360.0, -cloud_position_z));
			float edge = smoothstep(0.22, 0.90, luma);
			vec3 shadow_col = vec3(0.085, 0.075, 0.225);
			vec3 mid_col = vec3(0.52, 0.22, 0.29);
			vec3 lit_col = mix(vec3(1.02, 0.46, 0.22), vec3(1.38, 0.74, 0.28), facing_sunset);
			dusk_col = mix(shadow_col, mid_col, smoothstep(0.06, 0.50, luma));
			dusk_col = mix(dusk_col, lit_col, edge) * mix(0.84, 1.15, edge);
		} else {
			// 远景天空浮城与跨云长桥：浸入紫金晚霞，微亮初夜灯火
			vec3 city_dusk = mix(vec3(0.10, 0.085, 0.22), vec3(0.56, 0.30, 0.32), smoothstep(0.10, 0.85, luma));
			city_dusk = mix(city_dusk, vec3(0.42, 0.22, 0.28), matte_blend * 1.10);
			vec2 grid = floor(UV * vec2(420.0, 210.0));
			vec2 cell_uv = fract(UV * vec2(420.0, 210.0)) - 0.5;
			float seed = card_hash21(grid);
			float solid_building = smoothstep(0.72, 0.96, ink.a) * smoothstep(0.14, 0.65, from_bottom) * (1.0 - smoothstep(0.68, 0.88, from_bottom));
			float lamp = step(0.962, seed) * exp(-dot(cell_uv, cell_uv) * 26.0) * solid_building;
			dusk_col = city_dusk + vec3(1.5, 0.90, 0.36) * lamp * 0.52;
		}
		color = mix(color, dusk_col, dusk_blend);
	}

	if (night_blend > 0.001) {
		vec3 night_col;
		if (sunlit_cloud) {
			// 蓝调星夜远云画片：更深邃纯粹的午夜钴蓝暗部 + 清冷月光银蓝亮边
			vec3 deep_c = vec3(0.011, 0.026, 0.080);
			vec3 mid_c = vec3(0.032, 0.068, 0.168);
			vec3 rim_c = vec3(0.112, 0.195, 0.355);
			night_col = mix(deep_c, mid_c, smoothstep(0.10, 0.54, luma));
			night_col = mix(night_col, rim_c, smoothstep(0.50, 0.94, luma));
		} else {
			// 远景天空浮城剪影 + 细碎温暖的城窗灯火（呼应蓝调星夜全景参考图）
			vec3 city_night = mix(vec3(0.007, 0.018, 0.052), vec3(0.028, 0.056, 0.125), smoothstep(0.10, 0.85, luma));
			city_night = mix(city_night, vec3(0.015, 0.040, 0.102), matte_blend * 1.15);
			// 双层不同尺度的微光建筑窗灯，仅点亮实心建筑剪影区域
			float solid_building = smoothstep(0.76, 0.97, ink.a) * smoothstep(0.12, 0.34, from_bottom) * (1.0 - smoothstep(0.62, 0.86, from_bottom));
			vec2 g1 = floor(UV * vec2(460.0, 220.0));
			vec2 f1 = fract(UV * vec2(460.0, 220.0)) - 0.5;
			float s1 = card_hash21(g1);
			float w1 = step(0.942, s1) * exp(-dot(f1, f1) * 22.0);
			vec2 g2 = floor(UV * vec2(230.0, 115.0));
			vec2 f2 = fract(UV * vec2(230.0, 115.0)) - 0.5;
			float s2 = card_hash21(g2 + 17.3);
			float w2 = step(0.968, s2) * exp(-dot(f2, f2) * 18.0);
			float twinkle = 0.88 + 0.12 * sin(TIME * 1.4 + s1 * 40.0);
			vec3 city_lights = vec3(1.75, 1.12, 0.46) * (w1 * 1.05 + w2 * 1.40) * solid_building * twinkle;
			night_col = city_night + city_lights;
		}
		color = mix(color, night_col, night_blend);
	}
	vec3 horizon = mix(vec3(.58,.743,1.04),vec3(1.,.495,.324),dusk_blend);
	horizon = mix(horizon,vec3(.047,.10,.222),night_blend);
	float dist = length(sky_location-CAMERA_POSITION_WORLD);
	float air = mix(.055,.182,smoothstep(97.,415.,dist));
	color = mix(color,horizon,air*(sunlit_cloud ? .86 : 1.24));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	color = linear_to_display(color);
#endif
	ALBEDO = color;
	ALPHA = coverage;
}
