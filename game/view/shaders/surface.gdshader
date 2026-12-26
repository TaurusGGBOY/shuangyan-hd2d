shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D finish_map : filter_linear_mipmap_anisotropic;
uniform bool textured = false;
uniform float dusk = 0.;
uniform bool foliage = false;
uniform bool ember = false;
uniform vec3 shadow_tint : source_color = vec3(.78, .83, .97);

uniform vec4 player_focus = vec4(0.);

void vertex() {
	if (foliage) {
		vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
		float weight = smoothstep(.12, 3.3, VERTEX.y) * .048;
		VERTEX.x += weight * (sin(TIME * 1.45 + p.x * .87) + .34 * sin(TIME * 3.6 + p.z * 2.1));
	}
}

void fragment() {
	// Feather the portion of a prop crossing the line of sight to the player.
	if (player_focus.w > 0.) {
		vec3 target = (VIEW_MATRIX * vec4(player_focus.xyz, 1.)).xyz;
		if (VERTEX.z > target.z && target.z < -.1) {
			vec2 delta = VERTEX.xy - target.xy;
			vec2 ellipse = delta * vec2(1.95, 1.16);
			float grain = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(.06711, .005837))));
			if (dot(ellipse, ellipse) < .38 + grain * 1.18) discard;
		}
	}
	vec3 base = COLOR.rgb;
	float rough = .86;
	float metal = 0.;
	if (textured) {
		base *= texture(pigment, UV).rgb;
		vec3 orm = texture(finish_map, UV).rgb;
		NORMAL_MAP = texture(relief, UV).rgb;
		NORMAL_MAP_DEPTH = foliage ? .36 : .74;
		rough = orm.g;
		metal = orm.b;
	}
	// Push cool indigo tone gently into dusk/shadowed props for warm-lantern vs cool-shade contrast.
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	float sky_bias = clamp(world_n.y * .5 + .5, 0., 1.);
	base *= mix(mix(vec3(1.), shadow_tint, .22 + .28 * dusk), vec3(1.04, 1.01, .95), sky_bias * (1. - .35 * dusk));

	if (foliage) {
		if (!FRONT_FACING) NORMAL = -NORMAL;
		rough = max(.76, rough);
		SPECULAR = .19;
		// Subtle cool-warm transmitted light in shaded leaf folds.
		EMISSION = base * mix(.10, .06, dusk);
	}
	if (ember) {
		float heat = smoothstep(.68, .95, COLOR.r) * (1. - smoothstep(.48, .65, COLOR.g));
		float flicker = .92 + .08 * sin(TIME * 4.8) + .04 * sin(TIME * 11.3);
		EMISSION = vec3(1.48, .32, .06) * heat * (.72 + 1.15 * dusk) * flicker;
	}
	ALBEDO = base;
	ROUGHNESS = clamp(rough, .46, 1.);
	METALLIC = metal;
	SPECULAR = foliage ? .19 : .20;
}
