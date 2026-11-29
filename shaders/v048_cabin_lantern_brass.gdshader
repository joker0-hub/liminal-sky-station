shader_type spatial;

#include "compat_color.gdshaderinc"

uniform vec4 brass : source_color = vec4(0.682, 0.502, 0.314, 1.0);
uniform vec3 bulb_center;

varying vec3 fixture_position;
varying vec3 fixture_normal;

void vertex() {
	fixture_position = VERTEX;
	fixture_normal = NORMAL;
}

void fragment() {
	vec3 to_bulb = bulb_center - fixture_position;
	float facing = max(dot(normalize(fixture_normal), normalize(to_bulb)), 0.0);
	float falloff = 1.0 / (1.0 + 18.0 * dot(to_bulb, to_bulb));
	// Keep the close bounce in fixture space so each frame catches its own bulb light.
	vec3 bulb_bounce = vec3(1.0, 0.78, 0.50) * (0.21 + 0.96 * facing) * falloff;
	ALBEDO = brass.rgb;
	METALLIC = 0.56;
	ROUGHNESS = 0.43;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	EMISSION = linear_to_display(bulb_bounce);
#else
	EMISSION = bulb_bounce;
#endif
}
