shader_type spatial;
render_mode cull_disabled;

#include "v048_finish_details.gdshaderinc"
#include "compat_color.gdshaderinc"
#include "passing_light.gdshaderinc"

uniform bool fine_detail = false;
uniform sampler2D finish_atlas : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dark_pigment;
uniform vec3 light_pigment;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D finish_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool textured = false;
uniform float normal_depth = 1.0;
uniform vec3 interior_tint = vec3(1.0);
uniform vec3 track_face_tint = vec3(1.0);
uniform vec3 north_face_tint = vec3(1.0);
uniform float exposed_metal_scale = 1.0;
uniform float edge_finish = 0.0;
uniform float patina_scale = 3.8;
uniform float grain_scale = 115.0;
uniform float roughness_base;
uniform float metalness;
uniform float coat_weight;
uniform float coat_roughness;
uniform float grain_height;
uniform bool use_arch_radiance = false;
uniform sampler2D arch_radiance : filter_linear_mipmap, repeat_enable;
uniform float radiance_strength = 0.76;
uniform float radiance_steel_mix = 0.43;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
uniform float clock_face = 0.0;
varying vec3 surface_position;
varying vec3 station_position;

void vertex() {
	surface_position = VERTEX;
	station_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 geometric_normal = normalize(NORMAL);
	vec3 world_normal = normalize(mat3(INV_VIEW_MATRIX) * geometric_normal);
	vec3 base;
	if (textured) {
		base = texture(albedo_map, UV, -0.20 * edge_finish).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		base = display_to_linear(base);
#endif
		vec2 finish = texture(finish_map, UV, -0.20 * edge_finish).gb;
		ROUGHNESS = clamp(roughness_base * finish.x, 0.12, 1.0);
		METALLIC = metalness * finish.y;
		NORMAL_MAP = texture(normal_map, UV, -0.12 * edge_finish).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	} else {
		vec3 coordinates = surface_position;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		float patina = filtered_finish_noise(coordinates * patina_scale);
#else
		float patina = finish_patina(coordinates * patina_scale);
#endif
		float grain = filtered_finish_noise(coordinates * grain_scale);
		base = mix(dark_pigment, light_pigment, clamp((patina - 0.20) / 0.61, 0.0, 1.0));
		ROUGHNESS = roughness_base + 0.15 * grain;
		METALLIC = metalness;
		NORMAL = finish_relief(VERTEX, normalize(NORMAL), grain * grain_height);
	}
	// Different exposed faces of the structure retain their own finish.
	float below_deck = 1.0 - smoothstep(10.30, 10.65, station_position.y);
	float outer_roof = smoothstep(12.9, 15.2, station_position.y);
	float rail_side = outer_roof * smoothstep(-3.3, -0.7, station_position.z);
	float north_facade = 1.0 - smoothstep(-4.10, -2.90, station_position.z);
	float track_face = smoothstep(0.03, 0.75, world_normal.z) * max(below_deck, rail_side);
	float north_face = max(smoothstep(0.12, 0.82, -world_normal.z) * max(max(below_deck, outer_roof), north_facade),
		smoothstep(0.28, 0.92, world_normal.y) * outer_roof);
	vec3 tone = mix(interior_tint, track_face_tint, track_face);
	tone = mix(tone, north_face_tint, north_face);
	if (edge_finish > 0.0) {
		// Read the actual bevel and groove normals, and fade subpixel edges.
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 nx = dFdx(geometric_normal);
		vec3 ny = dFdy(geometric_normal);
		float curvature = 0.5 * (dot(nx, dx) / max(dot(dx, dx), 0.0000001)
			+ dot(ny, dy) / max(dot(dy, dy), 0.0000001));
		float resolved = 1.0 - smoothstep(0.16, 0.51, max(length(nx), length(ny)));
		float bevel = smoothstep(7.0, 39.0, curvature) * resolved * edge_finish;
		float groove = smoothstep(6.0, 32.0, -curvature) * resolved * edge_finish;
		tone *= 1.0 + 0.112*bevel - 0.31*groove;
		AO = 1.0 - .47*groove;
		AO_LIGHT_AFFECT = .31;
		ROUGHNESS *= 1.0 - 0.19 * bevel;
	}
	if (fine_detail && clock_face < 0.5) {
		// Broad enamel brushwork on iron. Warm lit edges, cooler deep blue in recesses.
		vec3 p = station_position;
		vec2 wash_uv = vec2(p.x*.38 + p.z*.29, p.y*.91 + p.z*.41);
		vec2 layers = texture(finish_atlas, wash_uv).rb - .5;
		float age = smoothstep(-.24,.22,layers.y + .29*layers.x)-.5;
		float foot = 1.0 - smoothstep(.015,.35,abs(p.y-10.512));
		float blue = smoothstep(.006,.062,base.b-base.r);
		float far_lod = smoothstep(9.0,31.0,length(CAMERA_POSITION_WORLD-p));
		tone *= vec3(1.0) + vec3(.14,.12,.085)*age*blue;
		tone *= 1.0 - foot*(.15+.08*max(0.0,-age));
		tone *= shade_from_cloud(passing_shadow(p,TIME)*(1.-night_blend));
		float overhead = max(0.,-world_normal.y);
		tone *= mix(vec3(1.),vec3(.79,.85,.92),overhead*.58);
		// Broaden highlights as a curved bevel approaches a single pixel.
		vec3 dn_x = dFdx(geometric_normal);
		vec3 dn_y = dFdy(geometric_normal);
		float variance = min(.12, .21 * (dot(dn_x,dn_x) + dot(dn_y,dn_y)));
		float finish = clamp(ROUGHNESS+.039*layers.x+.105*far_lod+.029*foot,.21,1.0);
		ROUGHNESS = sqrt(min(1., finish*finish + variance));
	}
	ALBEDO = min(base * tone, vec3(1.0));
	vec3 extra_emission = vec3(0.0);
	// 大挂钟表盘在暮光与星夜下点亮温润复古暖黄背光
	if (clock_face > 0.5 && (dusk_blend > 0.001 || night_blend > 0.001)) {
		float clock_glow = dusk_blend * 0.32 + night_blend * 1.15;
		extra_emission += base * vec3(1.18, 0.88, 0.48) * clock_glow;
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	if (use_arch_radiance) {
		METALLIC = max(METALLIC, metalness);
		vec3 eye = normalize(VIEW);
		float grazing = 1.0 - abs(dot(eye, geometric_normal));
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-eye, NORMAL);
		vec2 uv = vec2(0.5 + atan(ray.x, -ray.z) / TAU, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
		vec3 radiance = min(textureLod(arch_radiance, uv, 1.0 + 5.0 * ROUGHNESS).rgb, vec3(1.4));
		vec3 env_tint = mix(vec3(1.0), vec3(1.12, 0.70, 0.58), dusk_blend);
		env_tint = mix(env_tint, vec3(0.14, 0.24, 0.48), night_blend);
		radiance *= env_tint;
		vec3 reflection_tint = mix(ALBEDO, vec3(0.23, 0.30, 0.39), radiance_steel_mix);
		EMISSION = radiance_strength * linear_to_display(radiance * reflection_tint * (0.30 + 0.30 * grazing * grazing))
			+ linear_to_display(extra_emission);
	} else if (clock_face > 0.5 && (dusk_blend > 0.001 || night_blend > 0.001)) {
		EMISSION = linear_to_display(extra_emission);
	}
	ALBEDO = linear_to_display(ALBEDO);
#else
	if (clock_face > 0.5 && (dusk_blend > 0.001 || night_blend > 0.001)) {
		EMISSION = extra_emission;
	}
#endif
	METALLIC *= mix(1.0, exposed_metal_scale, track_face);
	CLEARCOAT = coat_weight;
	CLEARCOAT_ROUGHNESS = coat_roughness;
}
