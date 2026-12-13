#include "v048_platform_wind.gdshaderinc"
// Shared by the original pot and the matching, close-up blossoms.
vec3 sway_blossoms(vec3 point, vec3 world_origin, float amplitude) {
	float foliage = smoothstep(0.47, 0.98, point.y);
	if (foliage > 0.001) {
		float phase = world_origin.x * 0.71 + world_origin.z * 1.13 + point.x * 2.6 + point.z * 2.1;
		float gust = 0.65 + 0.35 * sin(TIME * 0.55 + world_origin.x * 0.27);
		float sway_x = sin(TIME * 1.65 + phase) * 0.011 + sin(TIME * 3.3 + phase * 1.9) * 0.004;
		float sway_z = cos(TIME * 1.38 + phase * 0.85) * 0.009;
		point.x += sway_x * foliage * gust * amplitude;
		point.z += sway_z * foliage * gust * amplitude;
		point.xz += platform_air(world_origin) * (.022 * foliage * amplitude);
		point.y += sin(TIME * 2.1 + phase) * 0.003 * foliage * amplitude;
	}
	return point;
}
