shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,blend_mix;
uniform int kind;
uniform vec4 tint : source_color;
uniform float speed;
varying float strength;

void vertex(){
	float p=INSTANCE_CUSTOM.x*6.283185;
	float t=TIME*(.77+.46*INSTANCE_CUSTOM.y);
	float dir=(kind==2 || kind==0)?1.:-1.;
	vec3 anchor=MODEL_MATRIX[3].xyz;
	float height=mod(anchor.y+dir*t*speed,7.);
	float gust=sin(p+TIME*.58+anchor.z*.23);
	float opacity=.38+.35*INSTANCE_CUSTOM.z;
	float phase=kind==3?.16:p+t*1.8;
	vec2 shape=vec2(1.);
	if (kind==3){
		shape=vec2(.32,9.);
		anchor.x+=height*.16;
		opacity*=.57;
	}else{
		anchor.x+=gust*.81+sin(2.*t+p)*.19;
		anchor.z+=.38*cos(p+t*.53);
		if(kind==1) shape=vec2(.6+.49*gust,2.65);
		if(kind==4){
			shape=vec2(2.35);
			opacity=min(1.,opacity*1.65);
		}
		if(kind==0 || kind==2) opacity*=.65+.35*sin(p+2.1*t);
	}
	anchor.y=height;
	strength=opacity*smoothstep(0.,.55,height)*(1.-smoothstep(6.4,7.,height));
	vec2 offset=VERTEX.xy*shape*length(MODEL_MATRIX[0].xyz);
	offset=mat2(vec2(cos(phase),-sin(phase)),vec2(sin(phase),cos(phase)))*offset;
	POSITION=PROJECTION_MATRIX*(VIEW_MATRIX*vec4(anchor,1.)+vec4(offset,0.,0.));
}
void fragment(){
	vec2 uv=UV*2.-1.;
	if (kind==1) uv.x+=.32*sin(uv.y*3.);
	float fall=1.-smoothstep(kind==1?.41:.08,1.,dot(uv,uv));
	ALBEDO=tint.rgb*(kind==2?2.3:(kind==4?1.8:1.));
	ALPHA=strength*fall;
}
