shader_type canvas_item;
render_mode unshaded;
uniform sampler2D atlas : filter_linear, repeat_disable;
uniform sampler2D draw_data : filter_nearest, repeat_disable;
varying flat float record_id;
varying vec2 point;

void vertex(){
	record_id=-1.;
	point=VERTEX;
	if(UV.x<=-1.){
		record_id=floor(-UV.x)-1.;
		UV.x=2.*fract(-UV.x);
	}
}

void fragment(){
	if(record_id>=0.){
		int row=int(record_id);
		vec4 mul=texelFetch(draw_data,ivec2(0,row),0);
		vec4 bias=texelFetch(draw_data,ivec2(1,row),0);
		vec4 texel=texture(TEXTURE,UV);
		float coverage=1.;
		float group=0.;
		int count=int(bias.a);
		for(int i=0;i<count;i++){
			int col=2+i*3;
			vec4 a=texelFetch(draw_data,ivec2(col,row),0);
			vec4 b=texelFetch(draw_data,ivec2(col+1,row),0);
			vec4 region=texelFetch(draw_data,ivec2(col+2,row),0);
			if(i>0 && a.w>.5){
				coverage*=group;
				group=0.;
			}
			vec3 p=vec3(point,1.);
			vec2 uv=vec2(dot(a.xyz,p),dot(b.xyz,p));
			if(all(greaterThanEqual(uv,vec2(0.))) && all(lessThanEqual(uv,vec2(1.)))){
				group=max(group,texture(atlas,region.xy+uv*region.zw).a);
			}
		}
		if(count>0){coverage*=group;}
		COLOR=vec4(clamp(texel.rgb*mul.rgb+bias.rgb,vec3(0.),vec3(1.)),texel.a*mul.a*coverage);
	}
}
