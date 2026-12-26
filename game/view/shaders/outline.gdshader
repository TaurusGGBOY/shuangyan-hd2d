shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
// This is an aid behind solid scenery, never an X-ray through other actors.
stencil_mode read, compare_not_equal, 1;
uniform float opacity = 1.;
uniform sampler2D actor : filter_nearest, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
void fragment() {
	float depth = texture(depth_tex,SCREEN_UV).r;
	// Use view-space separation so the same roof covers the whole silhouette
	// as the field camera pulls back. Leave nearby actors and relief unmarked.
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2. - 1.;
	#endif
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., depth, 1.);
	float cover = smoothstep(1.2, 2.2, surface.z / surface.w - VERTEX.z);
	// The foreground depth-of-field pass softens thin lines on the gate tiles.
	float radius = max(1.5, VIEWPORT_SIZE.y / 360.);
	vec2 texel = 1. / vec2(textureSize(actor,0));
	vec2 d = clamp(radius * fwidth(UV), .78 * texel, 3. * texel);
	float a = texture(actor,UV).a;
	float b = a;
	for (int i=-1; i<=1; i++) {
		for (int j=-1; j<=1; j++) {
			b = max(b,texture(actor,UV+d*vec2(float(i),float(j))).a);
		}
	}
	// Some frames touch the quad at the crown and boots. Keep those parts
	// of the rim inside the sprite, where fragments still exist.
	vec2 margin = min(UV, 1. - UV) / d;
	float cap = 1. - smoothstep(.65, 1., min(margin.x, margin.y));
	float edge = max(smoothstep(.06,.81,b-a), cap);
	ALBEDO = mix(vec3(.012,.016,.026),vec3(1.15,.74,.25),edge);
	ALPHA = opacity*cover*b*mix(.65,.98,edge);
}
