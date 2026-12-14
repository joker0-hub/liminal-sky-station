// A broad, feathered cloud bank, crossing the whole viaduct in world space.
// The 150 s repeat and harmonics wrap continuously at the engine's hour boundary.
float passing_shadow(vec3 p, float seconds) {
	vec2 q = p.xz + vec2(1.05,.62)*(p.y-10.5);
	float phase = dot(q,vec2(.029,-.017))-seconds*.0418879-1.4;
	float edge = .14*sin(q.y*.126+q.x*.042-seconds*.083776)
		+.065*sin(q.x*.18+q.y*.11-seconds*.125664);
	float mask = cos(phase+edge)+.13*cos(3.*phase-q.y*.041);
	return smoothstep(.58,1.12,mask);
}

vec3 shade_from_cloud(float amount) {
	return mix(vec3(1.),vec3(.59,.68,.81),amount);
}
