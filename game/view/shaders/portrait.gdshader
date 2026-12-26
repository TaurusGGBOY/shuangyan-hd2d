shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform vec3 dye;
uniform vec3 shade;
uniform vec3 silk;
uniform float tilt;
float paper(vec2 p){
	vec3 a=fract(p.xyx*vec3(.1031,.1030,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float tone(vec4 c){
	return dot(c.rgb,vec3(.25,.65,.1))*c.a;
}
void fragment(){
	vec4 src=texture(TEXTURE,UV);
	vec2 dx=vec2(TEXTURE_PIXEL_SIZE.x,0.);
	vec2 dy=vec2(0.,TEXTURE_PIXEL_SIZE.y);
	vec4 w=texture(TEXTURE,UV-dx);
	vec4 e=texture(TEXTURE,UV+dx);
	vec4 n=texture(TEXTURE,UV-dy);
	vec4 s=texture(TEXTURE,UV+dy);
	vec4 wash=.25*(w+e+n+s);
	vec2 slope=vec2(tone(e)-tone(w),tone(s)-tone(n));
	vec2 xy=UV/TEXTURE_PIXEL_SIZE;
	vec2 loom=mat2(vec2(cos(tilt),sin(tilt)),vec2(-sin(tilt),cos(tilt)))*xy;
	float grain=paper(floor(xy));
	float fiber=paper(floor(loom*vec2(.19,.88)));
	float luma=dot(src.rgb,vec3(.25,.65,.1));
	float light=smoothstep(.14,.88,luma);
	float mask=1.-smoothstep(.08,.38,distance(src.rgb,dye));
	float fold=.48+.32*sin(loom.x*.055+sin(loom.y*.018)*1.6)+.1*sin(loom.x*.173);
	float weave=.025*cos(loom.y*2.94)*sin(loom.x*1.52);
	vec3 fabric=mix(shade,silk,clamp(fold*.54+light*.53+weave,0.,1.));
	vec3 pigment=src.rgb*mix(vec3(.65,.83,.98),vec3(1.055,1.01,.93),light);
	pigment=mix(pigment,fabric,.67*mask);
	float shine=exp(-pow(abs((UV.y-.24-.07*cos(UV.x*9.))/.041),2.));
	vec3 dark=vec3(.047,.079,.11)+shine*(.06+.06*fiber)*vec3(.7,.86,1.);
	vec3 ink=mix(dark,pigment,smoothstep(.01,.16,luma));
	ink+=(src.rgb-wash.rgb)*.17+(grain+fiber-1.)*.023*light;
	ink=mix(ink,vec3(.05,.075,.092),.53*smoothstep(.14,.51,length(slope))*(1.-light*.72));
	vec2 rim=vec2(w.a-e.a,n.a-s.a);
	ink+=max(0.,dot(vec2(-.73,-.68),rim))*vec3(.46,.32,.17);
	COLOR=vec4(clamp(ink,vec3(0.),vec3(1.)),src.a);
}
