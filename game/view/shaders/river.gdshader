shader_type spatial;
render_mode cull_disabled;
uniform float dusk=0.;
uniform bool canal=true;
uniform bool mapped_shore=false;
uniform sampler2D water_map : filter_linear, repeat_disable;
varying vec2 p;
void vertex(){
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
float swell(vec2 q,float t){
	return sin(q.y*7.+t+sin(q.x*4.-t*.37))*.34
		+sin(q.y*18.-t*1.32+sin(q.x*2.4+t*.83)*2.)*.26
		+sin(q.y*30.+q.x*6.+t*.52)*.15+sin(q.y*3.1-q.x*2.2+t)*.22;
}
float drops(vec2 uv, float t){
	vec2 cell = floor(uv);
	float seed = fract(sin(dot(cell,vec2(12.09,57.13)))*2183.);
	float phase = fract(t+seed*12.);
	vec2 at = .28*vec2(sin(seed*57.),cos(seed*82.));
	float radius=length(fract(uv)-.5-at);
	float line=1.-smoothstep(.004,.026,abs(radius-.22*phase));
	return line*(1.-phase);
}
void fragment(){
	vec2 px=floor(p*48.)/48.;
	float wave=swell(px,TIME*1.28);
	float curl=swell(px.yx*1.6+wave*.063,TIME*.64);
	float shore=canal?smoothstep(2.14,3.1,abs(px.x-4.)+.17*wave+.19*curl):0.;
	vec3 water=mix(vec3(.008,.086,.096),vec3(.025,.313,.284),.54+.46*wave+.17*curl);
	vec3 glint=mix(vec3(.43,.88,.8),vec3(.23,.56,.92),dusk);
	float strip=abs(abs(px.x-(canal?4.:0.))-2.7+.49*wave+.18*curl);
	float lanterns=exp(-strip*3.5)*(1.-smoothstep(1.,10.,abs(px.y))) * dusk;
	if (canal) {
		vec2 hull = px-vec2(4.68,4.36);
		float edge = length(vec2(dot(hull,vec2(.973,.233))*.485,dot(hull,vec2(-.233,.973))))+.09*wave;
		water *= .38+.62*smoothstep(.61,1.12,edge);
		shore = max(shore,1.-smoothstep(.015,.16,abs(edge-.76)));
		vec2 reflection = px-vec2(3.37,3.65);
		lanterns += dusk*exp(-abs(reflection.x+.29*wave+.12*curl)*4.-abs(reflection.y)*1.28);
	}
	if (mapped_shore) {
		vec2 size=vec2(textureSize(water_map,0));
		vec2 jitter=vec2(.22*wave+.09*curl,.13*curl);
		vec2 uv=(px+.5+jitter)/size;
		vec4 mask=texture(water_map,uv);
		float upstream=texture(water_map,uv-vec2(.0,1.16)/size).g;
		float bank=1.-smoothstep(.4,.96,mask.g);
		shore=bank;
		// Ink-dark silhouettes of the opposite bank, broken into ripples.
		float reflection=(1.-upstream)*(.58+.26*curl+.19*wave);
		water*=mix(vec3(1.),vec3(.22,.39,.42),clamp(reflection+bank*.64,0.,1.));
		float shallows=smoothstep(-.8,.7,sin(px.x*.89+px.y*.57+.34*curl)+wave*.4);
		water*=mix(vec3(.44,.57,.72),vec3(1.16,1.17,.97),shallows);
		lanterns=mask.b*mask.b*(.46+.6*dusk);
	}
	float ripple=drops(px*.9,TIME*1.44)*dusk;
	float light=smoothstep(.58,.84,wave+curl*.34);
	float foam=shore*step(.26,abs(curl))*smoothstep(-.25,.35,wave);
	if (mapped_shore) {
		light*=.47+.44*smoothstep(-.32,.52,curl);
		ALBEDO=mix(water,vec3(.023,.087,.064),shore*.73);
		ROUGHNESS=.25+.1*curl+.13*shore;
	} else {
		ALBEDO=mix(water,vec3(.19,.31,.24),shore*.65);
		ROUGHNESS=.28;
	}
	EMISSION=glint*(.017+light*.66+foam*.33)*(1.-.82*dusk)
		+vec3(.99,.31,.052)*lanterns*(.24+smoothstep(-.23,.34,wave))
		+vec3(.22,.48,.75)*ripple;
	NORMAL=normalize(NORMAL+vec3(.12*wave,.05,.16*curl));
}
