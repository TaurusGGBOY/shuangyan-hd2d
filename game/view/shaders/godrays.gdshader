shader_type spatial;
// Warm golden diagonal Tyndall volumetric god-ray shafts.
// Compatible with both Forward+ and Web gl_compatibility (no depth/screen texture sampling).
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.87, 0.56, 1.0);
uniform float intensity = 0.16;
uniform float speed = 0.18;
uniform float beam_density = 3.2;

void fragment() {
	// UV.x runs across the shaft ribbon; UV.y runs from top (0 = source) to bottom (1 = ground).
	float u = UV.x;
	float v = UV.y;

	// Soft vertical fade so shafts emerge from canopy/mist and dissipate before hitting the floor.
	float vert_fade = smoothstep(0.0, 0.22, v) * (1.0 - smoothstep(0.48, 1.0, v));
	// Soft horizontal envelope to avoid hard quad edges.
	float edge_fade = smoothstep(0.0, 0.20, u) * (1.0 - smoothstep(0.80, 1.0, u));

	// Multiple softly drifting volumetric sub-rays.
	float t = TIME * speed;
	float r1 = 0.5 + 0.5 * sin(u * 6.28318 * beam_density + t + sin(v * 2.1 - t * 0.4) * 0.35);
	float r2 = 0.5 + 0.5 * cos(u * 6.28318 * (beam_density * 1.7 + 0.5) - t * 0.72 + v * 1.2);
	float rays = pow(clamp(r1 * 0.62 + r2 * 0.38, 0.0, 1.0), 1.65);

	// Grazing angle fade keeps intersecting camera rays invisible on thin ribbons.
	float facing = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 0.75);

	float alpha = vert_fade * edge_fade * (0.28 + 0.72 * rays) * facing * intensity;
	// Slight warm-to-cool color shift from upper sun canopy to lower mist.
	vec3 col = mix(tint.rgb * 1.12, tint.rgb * vec3(0.82, 0.88, 0.96), v * 0.42);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.65);
}
