shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
#include "compat_color.gdshaderinc"

// Very thin curved watch glass. Model the two window reflections as broad soft
// bands instead of capturing an extra scene viewport for a 20 cm dial.
void fragment() {
	vec2 p = 2. * UV - 1.;
	float radial = dot(p,p);
	float edge = smoothstep(.60, 1., radial);
	float grazing = pow(1. - max(dot(VIEW, NORMAL),.0), 2.);
	vec2 incident = reflect(-VIEW, NORMAL).xy;
	float t = p.y + .24*p.x - .24*radial + .35*incident.y;
	float arch = smoothstep(.23, .34, t) * (1. - smoothstep(.79, .9, t));
	float bead = 1. - smoothstep(.012, .035, abs(t-.34));
	float pane = smoothstep(.04,.11,abs(p.x + .24 * incident.x + .15 * p.y));
	float gloss = (arch*.075 + bead*.070)*pane;
	ALBEDO = mix(vec3(.53,.73,.96),vec3(.91,.89,.70),smoothstep(-.9,.65,p.x));
	ALPHA = clamp(.013+gloss+edge*.087 + .22*grazing, .0,.39);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = linear_to_display(ALBEDO);
#endif
}
