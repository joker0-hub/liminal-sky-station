shader_type canvas_item;
render_mode unshaded;

uniform sampler2D recto : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D verso : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D handwriting : filter_linear_mipmap, repeat_disable;
uniform float letter_progress = 0.;
uniform sampler2D landscape : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D seal : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D die : filter_linear_mipmap, repeat_disable;
uniform float span = 640.;
uniform float pitch = 0.;
uniform float bank = 0.;
uniform float bend = 0.;
uniform float turning = 0.;
uniform bool drop = false;
uniform vec2 lean = vec2(0.);
varying float shade;
varying vec2 angle;

const vec2 SHEET = vec2(1920.,816.);

void vertex() {
	vec2 st = UV-.5;
	float turn = sin(3.14159265*turning);
	float a = pitch+3.14159265*turning+turn*st.x*.21+lean.y*.19;
	float yaw = -.228*lean.x;
	vec3 sheet = vec3(st.x, st.y*.425, bend*(.25-st.x*st.x)+.056*turn*st.y*st.y);
	sheet.yz = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*sheet.yz;
	sheet.xz = mat2(vec2(cos(yaw),-sin(yaw)),vec2(sin(yaw),cos(yaw)))*sheet.xz;
	sheet.xy = mat2(vec2(cos(bank),sin(bank)),vec2(-sin(bank),cos(bank)))*sheet.xy;
	VERTEX = (drop ? 1.18 : 1.)*span*sheet.xy/(1.-.51*sheet.z);
	shade = 1.-.235*(1.-abs(cos(a)))+.18*bend*st.x-.06*dot(st,lean);
	// Everything, including the spectral response, is driven by the sheet normal.
	// Once pointer motion settles, the ticket has no clock-driven animation.
	angle = lean + vec2(1.08*pitch+.19*turn-.38*bend*st.x,bank+turn*.65);
}

// A cold foil pushed into warm gold. The order of the interference colours
// varies with viewing angle and the grating direction in each engraved region.
vec3 spectrum(float x) {
	vec3 gold = vec3(1.,.793,.399);
	vec3 mint = vec3(.437,1.,.84);
	vec3 ice = vec3(.438,.828,1.);
	vec3 lilac = vec3(.782,.634,1.);
	vec3 pink = vec3(1.,.719,.69);
	float h = fract(x);
	vec3 col = mix(gold,mint,smoothstep(.015,.21,h));
	col = mix(col,ice,smoothstep(.18,.39,h));
	col = mix(col,lilac,smoothstep(.38,.60,h));
	col = mix(col,pink,smoothstep(.58,.79,h));
	return mix(col,gold,smoothstep(.78,.985,h));
}

float band(float x, float sharpness) {
	return exp2(-x*x*sharpness);
}

float grain(vec2 pos) {
	vec3 p = fract(vec3(pos.xyx)*vec3(.1031,.1030,.0973));
	p += dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

// The five plates have a 32 px lateral bleed and at least 16 px above
// and below. Sample in print coordinates, so mipmaps stay in registration.
vec4 plate(vec2 p,float row,vec2 travel) {
	vec2 local = p-vec2(28.,456.)-travel;
	return texture(landscape,(local+vec2(0.,row*304.))/vec2(1440.,1520.));
}

float sparkle(vec2 p, float scale) {
	vec2 q = abs(p)/scale;
	float d = dot(q,q);
	float beams = (band(q.x,135.)+band(q.y,135.))*band(sqrt(d),2.4);
	return .58*beams+exp(-d*29.);
}

vec3 view_through_ticket(vec2 p,vec2 look,vec3 tint,float light,float phase) {
	vec2 drift = clamp(look,vec2(-1.),vec2(1.));
	vec4 sky = plate(p,0.,drift*vec2(-26.,-11.));
	vec4 cloud = plate(p,1.,drift*vec2(-14.,-6.));
	vec4 station = plate(p,2.,drift*vec2(3.,2.));
	vec4 train = plate(p,3.,drift*vec2(16.,2.));
	vec4 mist = plate(p,4.,drift*vec2(23.,9.));
	vec3 air = mix(sky.rgb,cloud.rgb,cloud.a);
	float crest = smoothstep(.64,.95,air.g);
	float fleck = grain(floor(p*.42));
	// Foil touches the cloud rims, not the full sky.
	air = mix(air,air*tint*1.04 + .055*tint,crest*(.24+.51*light));
	air += crest*light*band(fleck-.74,382.)*.34*tint;

	vec2 dome = p-vec2(420.,589.)-drift*vec2(3.,2.);
	float rib = atan(dome.y,dome.x+.00001);
	float arc = 1.-smoothstep(94.,103.,length(dome));
	vec3 panes = spectrum(.96*phase+.21*look.x+.22*look.y+rib*.41);
	float clock = smoothstep(28.,34.,length(dome+vec2(0.,40.)));
	float glass = arc*clock*(1.-step(0.,dome.y))*smoothstep(.45,.65,station.g);
	station.rgb = mix(station.rgb,panes*(.77+.27*light),glass*.94);
	vec3 silk = mix(air,station.rgb,station.a);
	float windows = smoothstep(.53,.87,train.g)*train.a;
	train.rgb = mix(train.rgb,tint,windows*(.28+.54*light));
	silk = mix(silk,train.rgb,train.a);
	silk = mix(silk,mist.rgb,mist.a);
	float etch = smoothstep(.39,.86,silk.g)*max(max(station.a,train.a),mist.a);
	silk += tint*light*etch*(.26+.18*fleck);
	silk += tint*arc*light*.09;

	// Small fixed glints on the canopy finials, the train and the rising sun.
	vec2 pier = p-drift*vec2(3.,2.);
	float pin = sparkle(pier-vec2(312.,527.),22.) + sparkle(pier-vec2(528.,527.),22.);
	pin += sparkle(pier-vec2(420.,491.),16.);
	pin += sparkle(p+drift*vec2(26.,11.)-vec2(824.,519.),21.);
	pin += sparkle(p-drift*vec2(16.,2.)-vec2(964.,567.),17.);
	silk += mix(tint,vec3(1.),.68)*pin*(.24+light*1.45);
	// Postmark sits on top of the lenticular artwork and does not wander.
	vec2 mark = (p-vec2(1216.,484.))/200.;
	vec4 stamp = texture(seal,mark);
	return mix(silk,stamp.rgb,stamp.a);
}

vec3 illuminate(vec3 base,vec2 uv,vec2 look) {
	vec2 p = uv*SHEET;
	float axis = uv.x+.213*(uv.y-.5)-.419-.504*look.x-.227*look.y;
	float light = .61*band(axis,55.)+.31*band(axis,910.)+.38*band(axis-.49,154.);
	float phase = 1.24*uv.x+.27*uv.y-.53*look.x+.57*look.y+.058*sin(uv.y*7.+look.x);
	vec3 tint = spectrum(phase);
	vec2 edge = min(p-vec2(62.,475.),vec2(1434.,742.)-p);
	if (min(edge.x,edge.y)>0.) {
		return view_through_ticket(p,look,tint,light,phase);
	}
	float raised = texture(die,uv).r;
	vec2 shift = vec2(1.5,1.75)/SHEET;
	float relief = texture(die,uv+shift).r-texture(die,uv-shift).r;
	float finish = smoothstep(.42,.97,raised);
	float ink = smoothstep(.0,.26,raised);
	float flakes = grain(floor(p*.34));
	float facets = sin(uv.y*151.+uv.x*51.+look.y*7.);
	vec3 burnish = mix(vec3(1.,.78,.41),tint,.50+.45*light);
	float shine = clamp(.31+.62*light+.045*facets,0.,.96)*finish;
	base = mix(base,burnish,shine);
	base += (.082+.088*light)*relief*vec3(1.,.894,.69);
	base += (.094*ink+.31*finish*flakes)*light*tint;
	// Restrained micro-engraving on the dark stub. Keep the station names readable.
	if (p.x>1502.) {
		float diamond = abs(fract((p.x+p.y)*.006)-.5)+abs(fract((p.x-p.y)*.006)-.5);
		float mesh = 1.-smoothstep(.005,.023,abs(diamond-.47));
		float speck = smoothstep(.945,.993,flakes);
		vec2 q = (p-vec2(1707.,423.))/vec2(153.,103.);
		float r = length(q);
		float t = atan(q.y,q.x+.00001);
		float rosette = abs(r-.78-.145*sin(t*16.));
		float tracery = 1.-smoothstep(.003,.041,rosette);
		tracery += .71*(1.-smoothstep(.0,.022,abs(r-.964)));
		float foil = .056+.24*light;
		base += spectrum(phase+.23*sin(t*4.))*tracery*foil*(1.-ink);
		base += tint*(.11+.124*mesh+.14*speck)*light*(1.-ink);
	} else if (p.y<390.) {
		// Brushed highlights on the pressed number and winged monogram.
		float gilded = smoothstep(.53,.7,raised)*ink;
		base += mix(tint,vec3(1.,.94,.70),.6)*.13*gilded*light;
	}
	float star = sparkle(p-vec2(1707.,107.),27.) + sparkle(p-vec2(183.,107.),25.);
	star += sparkle(p-vec2(1707.,728.),18.)+sparkle(p-vec2(480.,444.),15.);
	base += star*(.12+1.5*light)*mix(tint,vec3(1.),.7);
	return base;
}

void fragment() {
	if (drop) {
		vec2 e = (abs(UV-.5)*1.18-.5)*vec2(1.,.425)+vec2(.024);
		float dist = length(max(e,vec2(0.)))+min(max(e.x,e.y),0.)-.024;
		float soft = 1.-smoothstep(-.023,.038,dist);
		COLOR = vec4(.032,.019,.011,soft*.51*COLOR.a);
	} else {
		vec4 stock;
		if (turning>.5) {
			vec2 paper_uv = vec2(UV.x,1.-UV.y);
			stock = texture(verso,paper_uv);
			vec3 glyph = texture(handwriting,paper_uv).rgb;
			float opacity = glyph.r*smoothstep(0.,.008,letter_progress-glyph.g);
			vec3 ink = mix(vec3(.098,.235,.231),vec3(.137,.314,.302),step(.25,glyph.b));
			ink = mix(ink,vec3(.60,.251,.169),step(.75,glyph.b));
			stock.rgb = mix(stock.rgb,ink,opacity);
		} else {
			stock = texture(recto,UV);
			stock.rgb = illuminate(stock.rgb,UV,angle);
		}
		COLOR = vec4(stock.rgb*shade,stock.a*COLOR.a);
	}
}
