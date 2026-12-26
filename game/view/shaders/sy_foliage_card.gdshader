shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D leaves : source_color, filter_nearest_mipmap, repeat_disable;
uniform float dusk = 0.;
uniform vec4 player_focus = vec4(0.);

void vertex() {
	// Local wind phase stays attached to the branches as a field scrolls.
	float phase = TIME*1.31 + VERTEX.x*.82 + VERTEX.z*1.17;
	float weight = smoothstep(.14,4.,VERTEX.y)*(.031+.034*UV.y);
	VERTEX.xz += vec2(sin(phase)+.35*sin(phase*2.74),.47*cos(phase*.71))*weight;
}

void fragment() {
	vec4 leaf = texture(leaves,UV);
	if (leaf.a < .42) discard;
	if (player_focus.w > 0.) {
		vec3 focus = (VIEW_MATRIX*vec4(player_focus.xyz,1.)).xyz;
		vec2 d = (VERTEX.xy-focus.xy)*vec2(1.75,1.1);
		float speck = fract(dot(floor(FRAGCOORD.xy*.5),vec2(.75488,.56984)));
		if (VERTEX.z > focus.z && dot(d,d) < .48 + speck*1.22) discard;
	}
	vec3 paint = leaf.rgb * COLOR.rgb * (.57+.48*COLOR.a);
	ALBEDO = paint;
	ROUGHNESS = .92;
	EMISSION = paint * mix(.21,.09,dusk);
}
