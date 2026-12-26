shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Legacy atlas uniforms preserved for fallback compatibility.
uniform sampler2D pigment : source_color, filter_nearest, repeat_enable;
uniform sampler2D relief : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D finish_map : filter_nearest, repeat_enable;
uniform bool indoors = false;
uniform sampler2D cover : filter_linear, repeat_disable;
uniform vec2 cover_size = vec2(1.);
uniform bool wet = false;
uniform bool frost = false;

// V4 seamless pixel-art PBR terrain maps (filter_nearest for crisp unified pixel grid).
uniform sampler2D pbr_albedo : source_color, filter_nearest, repeat_enable;
uniform sampler2D pbr_normal : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D pbr_rough : filter_nearest, repeat_enable;

// Secondary biome PBR map (e.g., courtyard stone / chamber wood / frost snow).
uniform sampler2D alt_albedo : source_color, filter_nearest, repeat_enable;
uniform sampler2D alt_normal : hint_normal, filter_nearest, repeat_enable;
uniform sampler2D alt_rough : filter_nearest, repeat_enable;

// Verge / moss / undergrowth PBR map (grove or mist) for edge dressing.
uniform sampler2D trim_albedo : source_color, filter_nearest, repeat_enable;
uniform sampler2D trim_normal : hint_normal, filter_nearest, repeat_enable;

uniform bool use_pbr = false;
uniform float pbr_scale = 0.30;
uniform float dusk = 0.0;

varying vec3 local_pos;

void vertex() {
	// Join raised terrace cells at shared corners; corners touching walkable ground
	// stay strictly at y=0 so gameplay footing never floats or clips.
	if (VERTEX.y > 0. && cover_size.x > 1. && !indoors) {
		vec2 p = VERTEX.xz / cover_size;
		vec2 d = .5 / vec2(textureSize(cover, 0));
		vec4 h = vec4(
			textureLod(cover, p - d, 0.).g,
			textureLod(cover, p + d, 0.).g,
			textureLod(cover, p + vec2(d.x, -d.y), 0.).g,
			textureLod(cover, p + vec2(-d.x, d.y), 0.).g
		);
		float lo = min(min(h.x, h.y), min(h.z, h.w));
		VERTEX.y = lo < .01 ? 0. : dot(h, vec4(.21));
	}
	local_pos = VERTEX;
}

void fragment() {
	// Surface IDs ride in COLOR.r * 16:
	// 0:stone(s) 1:loam(d) 2:grass(g) 3:wood(w) 4:snow(n)
	// 5:rock(r)  6:ember(e) 7:water(b) 8:jade(j) 9:stairs(t) 10:foundation(f)
	int kind = int(round(COLOR.r * 16.));
	bool is_wall = COLOR.g > .5;
	vec2 p = local_pos.xz;
	// On vertical cliff/terrace risers, unwrap along wall tangent + height to prevent stretching.
	vec2 uv = is_wall ? vec2(p.x + p.y, local_pos.y * 1.15) * pbr_scale : p * pbr_scale;

	bool is_wood = kind == 3;
	bool is_grass = kind == 2;
	bool is_loam = kind == 1;
	bool is_snow = kind == 4;
	bool is_rock = kind == 5 || kind == 6;
	bool is_jade = kind == 8;
	bool is_stairs = kind == 9;
	bool is_found = kind == 10;

	vec3 base;
	vec3 nrm;
	float rough;

	if (use_pbr) {
		// Rotated/shifted secondary scale from the same AI PBR tile breaks up repetition.
		vec2 uv2 = vec2(uv.y * 0.47 - uv.x * 0.21, uv.x * 0.47 + uv.y * 0.21) + vec2(0.37, 0.61);

		vec3 pri_a = texture(pbr_albedo, uv).rgb;
		vec3 pri_n = texture(pbr_normal, uv).rgb;
		float pri_r = texture(pbr_rough, uv).r;

		vec3 alt_a = texture(alt_albedo, uv).rgb;
		vec3 alt_n = texture(alt_normal, uv).rgb;
		float alt_r = texture(alt_rough, uv).r;

		vec3 trim_a = texture(trim_albedo, uv).rgb;
		vec3 trim_n = texture(trim_normal, uv).rgb;

		base = pri_a;
		nrm = pri_n;
		rough = pri_r;

		if (wet && !is_wall && !is_wood) {
			// Soften repetitive dark pebble corners on bank paving using same-tile macro blend.
			vec3 bank_macro = texture(pbr_albedo, uv2).rgb;
			base = mix(pri_a, bank_macro, 0.34);
			base = mix(vec3(dot(base, vec3(.2126, .7152, .0722))), base, 0.88);
		}

		if (is_grass) {
			// Soften grove moss-vs-pebble binary contrast for a harmonious painterly pixel bed.
			vec3 trim_macro = texture(trim_albedo, uv2).rgb;
			vec3 moss_mix = mix(trim_a, trim_macro, 0.28);
			float mg = dot(moss_mix, vec3(.2126, .7152, .0722));
			moss_mix = mix(vec3(mg), moss_mix, 0.78) * 0.88 + 0.045;
			base = mix(moss_mix * vec3(.88, 1.04, .86), pri_a, .34);
			nrm = trim_n;
			rough = max(pri_r, .86);
		} else if (is_loam) {
			// Packed earth path tinted warmly from primary PBR without harsh contrast.
			vec3 loam_mix = mix(pri_a, texture(pbr_albedo, uv2).rgb, 0.24);
			float lg = dot(loam_mix, vec3(.2126, .7152, .0722));
			base = (mix(vec3(lg), loam_mix, 0.84) * 0.90 + 0.03) * vec3(1.04, .95, .81);
			rough = clamp(pri_r + .08, .72, .98);
		} else if (is_wood || is_found) {
			base = alt_a;
			nrm = alt_n;
			rough = alt_r;
		} else if (is_snow) {
			base = mix(pri_a, alt_a * vec3(1.02, 1.06, 1.12), .65);
			nrm = alt_n;
			rough = clamp(alt_r * .85, .42, .92);
		} else if (is_jade) {
			base = mix(pri_a, alt_a, .45) * vec3(.86, 1.10, 1.06);
			rough = clamp(pri_r * .72, .36, .82);
		} else if (is_stairs) {
			base = mix(pri_a, alt_a, .55) * vec3(1.06, 1.04, .98);
			nrm = alt_n;
		} else if (kind == 6) {
			// Keep volcanic basalt grounded and dark so only true crimson cracks smolder.
			vec3 ember_macro = texture(pbr_albedo, uv2).rgb;
			base = mix(pri_a, ember_macro, 0.22) * vec3(0.68, 0.62, 0.70);
			rough = clamp(pri_r + 0.06, 0.70, 0.98);
		} else if (is_rock) {
			base = pri_a * vec3(.88, .92, 1.02);
		}

		// Vertical terrace walls pick up cool indigo-slate shade (softened on ember basalt).
		if (is_wall) {
			float band = smoothstep(-.25, .45, local_pos.y);
			vec3 wall_tint = (kind == 6)
				? mix(vec3(.48, .44, .54), vec3(.68, .60, .66), band)
				: mix(vec3(.42, .49, .65), vec3(.65, .71, .82), band);
			base = mix(pri_a, trim_a * vec3(.68, .80, .68), is_grass ? .42 : .10) * wall_tint;
		}
	} else {
		base = texture(pigment, fract(uv)).rgb * vec3(.42, .48, .50);
		nrm = texture(relief, fract(uv)).rgb;
		rough = texture(finish_map, fract(uv)).g;
	}

	float lum = dot(base, vec3(.2126, .7152, .0722));

	// Lava fissures glow ONLY along genuine recessed crimson cracks (never blowing out stone).
	if (kind == 6 && !is_wall) {
		float red_crack = smoothstep(0.05, 0.16, base.r - base.b);
		float dark_recess = smoothstep(0.16, 0.04, lum);
		float fissure = red_crack * dark_recess;
		float pulse = .74 + .22 * sin(TIME * 1.45 + p.x * .62 + p.y * .48);
		EMISSION = vec3(0.88, 0.16, 0.025) * fissure * pulse;
	}

	// Frost biome gathers crisp snow from alt_albedo across upper horizontal outcrops.
	if (frost && !is_wall && !is_snow && use_pbr) {
		vec3 snow_tex = texture(alt_albedo, uv * .85).rgb;
		float ridge = smoothstep(.28, .68, .5 + .35 * sin(p.x * .58 + p.y * .41) + .22 * cos(p.y * .73 - p.x * .34));
		base = mix(base, snow_tex * vec3(.96, 1.04, 1.12), is_rock ? (.48 + .35 * ridge) : .38 * ridge);
	} else if (!indoors && !frost && !is_wall && cover_size.x > 1. && use_pbr && (is_grass || is_loam || kind == 0 || is_rock || is_stairs)) {
		// Soft grass/moss border transition between walkable path and adjacent blocked verge.
		vec2 uv_mask = p / cover_size;
		vec2 texel = 1. / vec2(textureSize(cover, 0));
		float mask = texture(cover, uv_mask).r * 4.;
		mask += texture(cover, uv_mask + vec2(texel.x, 0.)).r;
		mask += texture(cover, uv_mask - vec2(texel.x, 0.)).r;
		mask += texture(cover, uv_mask + vec2(0., texel.y)).r;
		mask += texture(cover, uv_mask - vec2(0., texel.y)).r;
		mask *= .125;
		float edge = smoothstep(.10, .52, is_grass ? 1. - mask : mask);
		vec3 verge = texture(trim_albedo, uv).rgb * vec3(.84, .93, .80);
		base = mix(base, verge, edge * .50);
	}

	// Warm sunlit pools vs cool indigo-slate canopy shadows (master_style_ref.png lighting lock).
	if (!indoors) {
		float dapple = .5 + .29 * sin(.42 * p.x + .63 * p.y + .14 * sin(TIME * .35))
			+ .21 * sin(1.04 * p.y - .38 * p.x + .08 * TIME);
		vec3 cool_indigo = mix(vec3(.66, .74, .91), vec3(.52, .60, .82), dusk);
		vec3 warm_key = mix(vec3(1.08, 1.02, .91), vec3(1.04, .90, .76), dusk);
		base *= mix(cool_indigo, warm_key, smoothstep(.24, .82, dapple));
	} else {
		// Interior contrast: restrained warm center falling gently into cool indigo corners.
		float lift = smoothstep(.15, .85, .5 + .5 * sin(p.x * .38 + p.y * .29));
		vec3 in_lo = (kind == 6) ? vec3(.72, .68, .80) : vec3(.78, .76, .90);
		vec3 in_hi = (kind == 6) ? vec3(.96, .84, .76) : vec3(1.04, .98, .88);
		base *= mix(in_lo, in_hi, lift);
	}

	// Inaccessible banks and the widescreen apron live in cool shade.
	// This projects the authored walking surface even over snowy outcrops,
	// where snow and traversable snow otherwise share the same tile.
	if (cover_size.x > 1. && !is_wall) {
		vec2 location = p / cover_size;
		float ground = texture(cover, location).b;
		if (any(lessThan(location, vec2(0.))) || any(greaterThan(location, vec2(1.)))) {
			ground = 0.;
		}
		base *= mix(vec3(.48, .54, .62), vec3(1.10, 1.055, 1.0), ground);
		// Red ambient light leaves black basalt paths almost indistinguishable
		// from walls. Lift the floor without brightening ledges or solid props.
		if (kind == 6) {
			EMISSION += vec3(.027, .012, .009) * ground;
		}
	}
	ALBEDO = base;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = wet ? .42 : (is_rock ? .74 : (is_wood || is_grass ? .38 : .62));
	ROUGHNESS = clamp(wet ? rough * .72 : rough, .34, .99);
	SPECULAR = wet ? .24 : .14;
}
