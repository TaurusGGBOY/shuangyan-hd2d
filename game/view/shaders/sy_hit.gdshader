shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;
uniform float pulse = 0.;
uniform bool lightweight = false;
void vertex() {
	POSITION = vec4(VERTEX.xy,1.,1.);
}
void fragment() {
	float z = texture(depths,SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV,z)*2.-1.;
	#else
	vec3 ndc = vec3(SCREEN_UV*2.-1.,z);
	#endif
	vec4 view = INV_PROJECTION_MATRIX*vec4(ndc,1.);
	float d = -view.z/view.w;
	// Both front and back ranks must stay sharp, even during a close-up.
	float blur = max(1.-smoothstep(14.,17.6,d),smoothstep(31.8,36.5,d));
	vec3 c = texture(scene,SCREEN_UV).rgb;
	if (blur>.02) {
		vec2 r = vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.)*.0055*blur;
		int count = lightweight ? 4 : 10;
		for (int i=0; i<count; i++) {
			float a = float(i)*2.399963;
			vec2 delta = r*vec2(cos(a),sin(a))*sqrt((float(i)+.5)/float(count));
			c += texture(scene,SCREEN_UV+delta).rgb;
		}
		c /= float(count+1);
	}
	float vignette = smoothstep(.25,.74,length((SCREEN_UV-.5)*vec2(1.12,1.)));
	ALBEDO = c*(1.-.36*vignette)+pulse*vec3(.072,.058,.04)*(1.-vignette);
	ALPHA = 1.;
}
