shader_type canvas_item;
render_mode unshaded;

uniform sampler2D behind : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float focus = 0.;
uniform float cut = 0.;

void fragment() {
	vec3 room = textureLod(behind,SCREEN_UV,focus*2.58).rgb;
	room = mix(room,room*vec3(.47,.50,.52) + vec3(.019,.022,.031),focus);
	COLOR = vec4(mix(room,vec3(.027,.037,.046),cut),1.);
}
