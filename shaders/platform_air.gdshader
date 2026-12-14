shader_type fog;
#include "passing_light.gdshaderinc"

uniform vec3 sun_from;
uniform float dusk_blend = 0.;
uniform float night_blend = 0.;

void fog() {
	// Sunlight is injected by the shadowed directional light. Only change
	// the aerosol density here, so opaque ribs and passing cars cut the beam.
	vec3 p = WORLD_POSITION;
	float edge = 1.-smoothstep(-.78,0.,SDF);
	float height = smoothstep(10.28,12.46,p.y);
	float arch = 1.-smoothstep(6.4,11.2,abs(p.x-16.38));
	float ceiling = 1.-smoothstep(14.02+arch*3.83,15.18+arch*3.94,p.y);
	float veil = .72+.18*sin(p.x*.41+p.z*.34-TIME*.062)+.10*sin(p.y*1.7-p.z*.53);
	// Dry air near the floor. More scattering on the sunward side of the vault.
	float grazing = smoothstep(-1.9,3.9,-p.z);
	float bay = .5+.5*sin(p.x*1.671+p.z*2.02+.16);
	float density = (.00065+.0023*height+.00054*arch)*veil*(.47+.72*grazing+.37*bay);
	float shadow = passing_shadow(p,TIME);
	DENSITY = density*edge*ceiling*(1.+.07*dusk_blend)*(1.-.93*night_blend);
	ALBEDO = mix(vec3(.92,.946,.995),vec3(.99,.865,.78),dusk_blend)*(1.-.69*shadow);
}
