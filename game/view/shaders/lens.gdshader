shader_type canvas_item;
uniform sampler2D frame: hint_screen_texture, filter_linear, repeat_disable;
uniform bool fallback = false;
void fragment(){
	vec2 centered = (SCREEN_UV-.5)*vec2(1.18,1.48);
	float vignette = smoothstep(.36,1.,length(centered));
	vec3 c = texture(frame,SCREEN_UV).rgb;
	if (fallback) {
		c = mix(c,vec3(dot(c,vec3(.21,.72,.07))),.18);
		c = pow(max(c,vec3(0.)),vec3(.87))*.95+vec3(.033,.043,.061);
	}
	COLOR = vec4(c*(1.-.58*vignette),1.);
}
