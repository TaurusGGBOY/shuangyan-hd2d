shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

// mode: 0 = ground rune ring, 1 = soft rising light pillar, 2 = directional chevron, 3 = sealed passage
uniform int mode = 0;
uniform bool snow = false;
uniform float seconds = 0.0;
uniform vec3 tint_a = vec3(0.055, 0.90, 0.88);
uniform vec3 tint_b = vec3(1.0, 0.67, 0.20);
uniform float intensity = 1.0;

void fragment() {
	float pulse = 0.78 + 0.22 * sin(seconds * 2.8);
	vec3 col = vec3(0.0);
	float alpha = 0.0;

	if (mode == 0) {
		// Ground rune ring: strictly feathered to zero well inside UV border.
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float ang = atan(p.y, p.x);

		// A dark rim and a bright core survive both snow and dark stone.
		float core = 1.0 - smoothstep(.020, .052, abs(r - .62));
		float halo = exp(-pow(abs(r - .62) * 7.5, 2.0));
		float ink = 1.0 - smoothstep(.061, .102, abs(r - .62));
		float gold = 1.0 - smoothstep(.009, .029, abs(r - .39));
		float rays = smoothstep(.56, .81, cos(ang * 8.0 - seconds * 1.1));
		float marks = rays * (1.0 - smoothstep(.018, .045, abs(r - .50)));
		float ripple = fract(seconds * .48);
		float wave = (1.0 - smoothstep(.005, .046, abs(r - ripple * .88))) * (1.0 - ripple);
		float glow = (.53 * halo + wave * .31 + .27) * pulse;
		float trim = max(gold, marks);
		col = mix(tint_a * (.19 + .92 * halo + .54 * wave), vec3(.004, .034, .056), ink);
		// Snow reflects almost as much light as the core. Back the
		// directional strokes with blue ink so they survive on white.
		if (snow) {
			col = mix(col, vec3(.003, .061, .117), .91);
			glow = max(glow, .92 * (1.0 - smoothstep(.67, .78, r)));
		}
		col = mix(col, tint_a * (1.88 + pulse * .48), core);
		col = mix(col, tint_b * (1.35 + pulse * .42), trim);
		alpha = max(max(core, .86 * ink), max(trim * .94, glow)) * (1.0 - smoothstep(.76,.98,r));
	} else if (mode == 1) {
		// Soft rising light pillar: zero hard horizontal/vertical quad edges.
		float dx = abs(UV.x - 0.5) * 2.0;
		float side = (1.0 - smoothstep(0.08, 0.92, dx));
		float core_x = exp(-dx * dx * 9.0);
		// UV.y = 0 at top, 1 at bottom on Godot QuadMesh.
		float h = clamp(1.0 - UV.y, 0.0, 1.0);
		float bot_fade = smoothstep(0.0, 0.16, h);
		float top_fade = 1.0 - smoothstep(0.28, 0.98, h);
		float v_env = bot_fade * top_fade;

		// Rising energy wisps.
		float wisp_phase = UV.y * 4.5 + seconds * 1.35 + sin(UV.x * 12.0 + seconds * 0.9) * 0.25;
		float wisp = 0.55 + 0.45 * sin(wisp_phase * 6.28318);
		float shimmer = 0.72 + 0.28 * sin(UV.y * 16.0 + seconds * 3.2);

		float energy = (core_x * 0.72 + side * 0.26) * v_env * (0.62 + 0.38 * wisp) * shimmer * pulse;
		// Subtle warm gold near the base transitioning to jade-cyan aloft.
		col = mix(tint_b, tint_a, smoothstep(0.05, 0.65, h)) * intensity * 1.18;
		alpha = clamp(energy * intensity * 0.68, 0.0, 1.0);
	} else if (mode == 3) {
		// Closed: a static copper padlock with no pulse, light or arrows.
		vec2 p = UV * 2.0 - 1.0;
		float crest = abs(p.x) + abs(p.y);
		float body = max(abs(p.x) - .324, abs(p.y - .135) - .215);
		vec2 q = vec2(p.x, min(0.0, p.y + .219));
		float bow = max(abs(length(q) - .205) - .047, p.y);
		float cut = min(length(p - vec2(.0, .117)) - .075, max(abs(p.x) - .034, abs(p.y - .202) - .083));
		float shape = max(min(body,bow), -cut);
		float brass = max(1.0 - smoothstep(-.014, .014, shape), 1.0 - smoothstep(.016, .057, abs(crest - .797)));
		col = mix(vec3(.067,.026,.016), vec3(.91,.52,.22), brass);
		alpha = .92 * (1.0 - smoothstep(.863, .95, crest));
	} else {
		// Directional double-chevron pointing along +X (rotated in 3D toward exit edge).
		vec2 p = UV * 2.0 - 1.0;
		float radial = 1.0 - smoothstep(0.70, 0.96, length(p));
		float edge_fade = (1.0 - smoothstep(0.60, 0.96, abs(p.y))) * (1.0 - smoothstep(0.65, 0.96, abs(p.x)));

		// Two crisp feathered V-chevrons pointing right (+X).
		float d1 = abs((p.x + abs(p.y) * 0.95) - 0.20) / 0.095;
		float d2 = abs((p.x + abs(p.y) * 0.95) + 0.26) / 0.085;
		float c1 = exp(-d1 * d1) * (1.0 - smoothstep(0.42, 0.68, abs(p.y)));
		float c2 = exp(-d2 * d2) * (1.0 - smoothstep(0.36, 0.60, abs(p.y)));

		float wave_lead = 0.86 + 0.14 * sin(seconds * 4.2 - 1.1);
		float wave_trail = 0.67 + 0.25 * sin(seconds * 4.2);
		float energy = (c1 * wave_lead + c2 * wave_trail * 0.78) * radial * edge_fade;

		col = mix(tint_a,tint_b,.74 + .22*c1) * intensity * 1.66;
		alpha = clamp(energy * intensity * 1.15, 0.0, 1.0);
	}

	ALBEDO = col;
	ALPHA = alpha;
}
