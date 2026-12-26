shader_type canvas_item;
render_mode unshaded;
// Vignette behind dialogs, warm reflected light behind painted figures.
uniform int layer = 2;

void fragment() {
	vec2 p = UV - .5;
	if (layer == 2) {
		COLOR *= vec4(.012, .039, .054, .43 + .36 * smoothstep(.0, .36, length(p)));
	} else {
		vec3 rim = mix(vec3(.92, .73, .42), vec3(.24, .64, .55), UV.y);
		COLOR *= vec4(rim, .3 * (1. - smoothstep(.025, .25, dot(p, p))));
	}
}
