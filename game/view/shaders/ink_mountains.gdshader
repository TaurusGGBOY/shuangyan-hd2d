shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform float layer_index = 0.;
uniform vec3 haze_color : source_color = vec3(.66, .76, .73);
varying float ridge_x;

void vertex() {
	ridge_x = (MODEL_MATRIX * vec4(VERTEX, 1.)).x;
}

float ink(float x) {
	float h = fract(x * .1031);
	h *= h + 33.33;
	return fract(h * (h + h));
}

float stroke(float x) {
	float i = floor(x);
	return mix(ink(i), ink(i + 1.), smoothstep(0., 1., fract(x)));
}

void fragment() {
	// Finer broken brush marks along the crest, broad wet washes in the valley.
	float x = ridge_x * (.26 - .037 * layer_index) + 13.7 * layer_index;
	float y = 1. - UV.y;
	float slope = stroke(x + .17 * stroke(5. * x));
	float crest = .56 + .177 * slope + .068 * stroke(3.7*x) + .021 * stroke(24.*x);
	float edge = 1. - smoothstep(crest - .009, crest + .005, y);
	float brush = stroke(x * 15. + 2.3 * y + slope * 4.);
	float mist = 1. - smoothstep(.39, .69, y + .048 * stroke(x * 1.5 + .024 * TIME));
	vec3 jade = vec3(.068, .168, .18) * (.89 + .22 * brush);
	float light = clamp(dot(haze_color, vec3(.25, .6, .15)) * 2., .08, 1.);
	ALBEDO = mix(jade * light, haze_color, .16 + .16 * layer_index + .48 * mist);
	ALPHA = edge * smoothstep(.16, .49, y) * (.77 - .11 * layer_index - .28 * mist);
}
