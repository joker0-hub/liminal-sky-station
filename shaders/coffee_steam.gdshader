shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "v048_platform_wind.gdshaderinc"

varying vec2 radial;
varying float density;

void vertex() {
	vec3 source = MODEL_MATRIX[3].xyz;
	float strand = UV.y*6.283185;
	float t = fract(UV.x/.263 + TIME*.49 + UV.y*.19);
	float h = .263*t;
	float phase = 9.*t - TIME*3.11 + strand;
	vec2 swirl = vec2(sin(phase),cos(phase*.81))*(.011+.025*t);
	swirl += .026*t*vec2(cos(t*11.-TIME*2.3),sin(t*12.-TIME*2.24));
	vec2 drift = platform_air(source)*(.32*h+.42*h*t);
	vec3 centre = source + vec3(swirl.x+drift.x,h,swirl.y+drift.y);
	radial = (VERTEX.xy-vec2(0.,UV.x))/.045;
	vec2 size = vec2(.012+.026*t,.026+.024*t);
	vec3 particle = centre + INV_VIEW_MATRIX[0].xyz*radial.x*size.x
			+ INV_VIEW_MATRIX[1].xyz*radial.y*size.y;
	VERTEX = particle-source;
	density = smoothstep(.01,.135,t)*(1.-smoothstep(.26,1.,t))*(.079+.039*sin(phase+strand));
}

void fragment() {
	float fog = max(0.,1.-dot(radial,radial));
	ALBEDO = vec3(1.,.944,.849);
	ALPHA = density*fog*fog*fog;
}
