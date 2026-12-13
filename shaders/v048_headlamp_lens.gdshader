shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;

// Transparent optical layer on the original curved glass. The time-of-day
// lighting on the emissive mesh beneath it and the brass bezel stay intact.
varying vec3 lamp;
void vertex() {
	lamp = VERTEX;
}

void fragment() {
	vec2 p = lamp.zy / 0.117;
	float radius = length(p);
	vec2 aa = max(fwidth(p), vec2(0.0001));
	float dr = max(0.0001, fwidth(radius));
	float groove = 0.5 + 0.5 * cos(TAU * 8.0 * radius);
	float ribs = 0.5 + 0.5 * cos(TAU * 13.0 * p.x);
	float side = smoothstep(0.12, 0.68, abs(p.x));
	float profile = mix(groove * (1.0 - smoothstep(0.035, 0.10, dr)),
		ribs * (1.0 - smoothstep(0.017, 0.069, aa.x)), side);
	float rim = smoothstep(0.46, 0.90, radius);
	float ridge = 1.0 - smoothstep(0.007, 0.018 + dr, abs(radius - 0.74));
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	float glint = exp(-dot((p - vec2(0.22, 0.44)) * vec2(4.0, 13.0), (p - vec2(0.22, 0.44)) * vec2(4.0, 13.0)));
	ALBEDO = vec3(0.42, 0.145, 0.025) + vec3(1.35, 0.89, 0.35) * (0.67 * profile + 1.55 * glint + fresnel);
	ALPHA = (0.19 + 0.48 * rim + 0.12 * ridge + 0.24 * glint) *
		smoothstep(0.021, 0.027, lamp.x) * (1.0 - smoothstep(0.91, 0.98, radius));
}
