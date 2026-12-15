shader_type spatial;
render_mode cull_disabled, shadows_disabled;

#include "v048_finish_details.gdshaderinc"
#include "compat_color.gdshaderinc"

uniform sampler2D brushed_finish : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sky_radiance : filter_linear_mipmap, repeat_enable;
uniform sampler2D hall_radiance : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 gold_color;
uniform bool fine_detail = false;
uniform float roughness_base = 0.29;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
varying vec3 station_position;

void vertex() {
	station_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	vec3 world_normal = normalize(mat3(INV_VIEW_MATRIX) * normal);
	vec3 weights = pow(abs(world_normal), vec3(6.0));
	weights /= dot(weights, vec3(1.0));
	// Architectural parts share the same scale of brush marks, regardless of their exported UV layout.
	vec2 scale = vec2(2.05, 3.3);
	vec3 surface = texture(brushed_finish, station_position.zy * scale).rgb * weights.x;
	surface += texture(brushed_finish, station_position.xz * scale).rgb * weights.y;
	surface += texture(brushed_finish, station_position.xy * scale).rgb * weights.z;
	float age = filtered_finish_noise(station_position * vec3(2.7, 4.0, 2.7)) * 0.68;
	age += filtered_finish_noise(station_position * 10.8 + 4.2) * 0.32;
	float oxidation = smoothstep(0.39, 0.80, age);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 nx = dFdx(normal);
	vec3 ny = dFdy(normal);
	float curvature = 0.5 * (dot(nx, dx) / max(dot(dx, dx), 0.0000001)
		+ dot(ny, dy) / max(dot(dy, dy), 0.0000001));
	float resolved = 1.0 - smoothstep(0.20, 0.54, max(length(nx), length(ny)));
	float edge_wear = smoothstep(4.0, 39.0, curvature) * resolved;
	oxidation *= 1.0 - 0.66 * edge_wear;
	vec3 tarnish = mix(vec3(1.0), vec3(0.72, 0.76, 0.80), oxidation * 0.42);
	vec3 metal = gold_color * tarnish * (0.95 + 0.10 * surface.b + 0.12 * edge_wear);
	ALBEDO = metal;
	METALLIC = mix(0.96, 0.84, oxidation);
	ROUGHNESS = clamp(roughness_base + 0.085 * oxidation - 0.055 * edge_wear + (surface.g - 0.5) * 0.10, 0.19, 0.63);
	if (fine_detail) {
		float distance_fade = smoothstep(7.0,26.0,length(CAMERA_POSITION_WORLD-station_position));
		float variance = min(.14, .24 * (dot(nx,nx) + dot(ny,ny)));
		ROUGHNESS = sqrt(min(1., ROUGHNESS * ROUGHNESS + variance)) + .12 * distance_fade;
		METALLIC -= .06*distance_fade;
	}
	SPECULAR = 0.41;
	NORMAL = finish_relief(VERTEX, normal, 0.00012 * surface.r);

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 eye = normalize(VIEW);
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-eye, normalize(mix(normal, NORMAL, 0.24)));
	vec2 sky_uv = vec2(0.5 + atan(ray.x, -ray.z) / TAU, 0.5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
	float lod = 0.56 + 7.1 * ROUGHNESS;
	vec3 sky = min(textureLod(sky_radiance, sky_uv, lod).rgb, vec3(1.30));
	vec3 sky_tint = mix(vec3(1.0), vec3(1.18, 0.72, 0.56), dusk_blend);
	sky_tint = mix(sky_tint, vec3(0.14, 0.26, 0.52), night_blend);
	sky *= sky_tint;
	vec3 hall = display_to_linear(textureLod(hall_radiance, sky_uv, lod).rgb) * 1.46;
	vec3 hall_tint = mix(vec3(1.0), vec3(1.22, 0.82, 0.52), dusk_blend);
	hall_tint = mix(hall_tint, vec3(1.45, 0.86, 0.38), night_blend);
	hall *= hall_tint;
	float shelter = smoothstep(-37.0, -24.0, station_position.x) * (1.0 - smoothstep(37.0, 46.0, station_position.x));
	shelter *= smoothstep(-5.35, -3.4, station_position.z) * (1.0 - smoothstep(2.35, 4.4, station_position.z));
	shelter *= smoothstep(10.55, 11.6, station_position.y);
	vec3 radiance = mix(sky, hall, 0.90 * shelter);
	float brightness = dot(radiance, vec3(0.22, 0.70, 0.08));
	radiance = mix(vec3(brightness), radiance, 0.58);
	float fresnel = pow(1.0 - abs(dot(normal, eye)), 3.0);
	vec3 reflected = metal * (vec3(0.029) + radiance * (0.83 + 0.36 * fresnel));
	EMISSION = linear_to_display(reflected) * 0.91;
	// The reflected surroundings supply most of the light on bare metal in WebGL.
	ALBEDO = linear_to_display(metal * 0.48);
#endif
}
