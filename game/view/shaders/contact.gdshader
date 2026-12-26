shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float opacity = 1.;
uniform bool alert = false;
void fragment() {
	float r = length(UV - .5);
	float ring = alert ? (1.-smoothstep(.008,.035,abs(r-.40))) : 0.;
	ALBEDO = mix(vec3(.011,.013,.028), vec3(.56,.108,.018), ring);
	ALPHA = opacity * (.64*(1.-smoothstep(.06,.49,r)) + ring*.52);
}
