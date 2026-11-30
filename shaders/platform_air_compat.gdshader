shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

#include "volume_rays.gdshaderinc"
#include "platform_sunlight.gdshaderinc"
#include "compat_color.gdshaderinc"

uniform sampler2D depth_buffer : hint_depth_texture, filter_nearest;
uniform vec3 volume_min;
uniform vec3 volume_max;
uniform vec3 sun_from;
uniform int march_steps = 20;
uniform bool dusk = false;
uniform float dusk_blend = 0.0;
uniform float night_blend = 0.0;
varying vec3 box_world_position;

void vertex() {
	box_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 origin = CAMERA_POSITION_WORLD;
	vec3 ray = normalize(box_world_position - origin);
	vec2 interval = volume_span(origin, ray, volume_min, volume_max);
	float start = interval.x;
	if (interval.y <= start) discard;
	float end = min(interval.y, opaque_distance(depth_buffer, SCREEN_UV, INV_PROJECTION_MATRIX));
	if (end <= start) discard;
	float stride = (end - start) / float(march_steps);
	float scattering = 0.0;
	for (int i = 0; i < march_steps; i++) {
		float travel = start + (float(i) + 0.5) * stride;
		vec3 point = origin + ray * travel;
		vec3 edge = min(point - volume_min, volume_max - point);
		float inside = smoothstep(0.0, 0.36, min(edge.x, min(edge.y, edge.z)));
		scattering += platform_sunlight(point, sun_from, 5.2) * inside;
	}
	float density = (dusk ? 0.17 : 0.21) * mix(1.0, 1.28, dusk_blend) * mix(1.0, 0.08, night_blend);
	float opacity = min(dusk ? 0.15 : 0.18, 1.0 - exp(-density * scattering * stride)) * mix(1.0, 1.25, dusk_blend);
	if (opacity < 0.003) discard;
	vec3 air_col = dusk ? vec3(1.14, 0.80, 0.54) : vec3(1.28, 1.03, 0.76);
	air_col = mix(air_col, vec3(1.36, 0.68, 0.34), dusk_blend);
	air_col = mix(air_col, vec3(0.28, 0.46, 0.82), night_blend);
	ALBEDO = linear_to_display(air_col);
	ALPHA = opacity;
}
