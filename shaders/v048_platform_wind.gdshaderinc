// x = train origin in metres, y = signed, low-pass filtered wake.
// The fronts pass each plant in sequence. Both fade as the train stops.
uniform vec2 train_wake = vec2(0.0);
uniform bool fine_air = false;
vec2 platform_air(vec3 world) {
	if (!fine_air) return vec2(0.);
	float x = world.x - train_wake.x;
	float along = smoothstep(-24., -9., x) * (1.-smoothstep(15., 28., x));
	float side = smoothstep(-5.2, 4.0, world.z);
	float wave = (.24+.76*side) * along * train_wake.y;
	float breeze = .48 + .23*sin(.44*TIME - world.x*.21 + world.z*.14) +
		.16*sin(.79*TIME-world.x*.33);
	return vec2(.52*breeze + 1.24*wave, -.23*breeze - .85*abs(wave));
}
