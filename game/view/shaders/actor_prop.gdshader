shader_type spatial;
// Handheld stage props share the owner's depth group and outline exclusion.
stencil_mode write, compare_always, 1;
uniform vec4 tint : source_color = vec4(1.);
uniform float sole_z = 0.;

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	if (sole_z < 0. && !IN_SHADOW_PASS) {
		view.z = sole_z;
	}
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = .65;
}
