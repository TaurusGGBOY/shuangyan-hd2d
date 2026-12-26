shader_type spatial;
render_mode depth_draw_always, cull_disabled, diffuse_burley;
// Mark only visible body/weapon pixels. Roof outlines must skip them.
stencil_mode write, compare_always, 1;

uniform float sole_z = 0.;
uniform sampler2D actor : source_color, filter_nearest, repeat_disable;
// Linear RGB normals and an independent thickness channel. Do not import as RG normals.
uniform sampler2D relief_map : filter_nearest, repeat_disable;
uniform bool sculpted = false;
uniform bool bend_quad = false;
// Weapon only. xy is the wrapped grip in texture pixels, z is the portion
// under the knuckles, w is the depth shift along the orthographic view ray.
uniform vec4 grasp = vec4(0.);
uniform vec3 env_tint = vec3(1.0);
uniform float env_mix = 0.15;
uniform float pivot_turn = 0.0;
uniform vec2 sole_fit = vec2(0.,1.);
uniform vec3 edge_light = vec3(.31,.21,.098);
uniform vec4 tint : source_color = vec4(1.);
uniform float hit = 0.;
uniform float opacity = 1.;

float height_at(float v) {
	return clamp((1.0-v-sole_fit.x)/sole_fit.y,0.,1.);
}

void vertex() {
	if (sculpted) {
		float h = height_at(UV.y);
		float foot = smoothstep(0.,.13,h);
		float depth = VERTEX.z;
		if (bend_quad) {
			depth = .052*(1.-4.*VERTEX.x*VERTEX.x)*4.*UV.y*(1.-UV.y);
		}
		float turn = pivot_turn*foot;
		mat2 yaw = mat2(vec2(cos(turn),-sin(turn)),vec2(sin(turn),cos(turn)));
		VERTEX.xz = yaw * vec2(VERTEX.x,depth*foot);
		NORMAL.xz = yaw * NORMAL.xz;
		TANGENT.xz = yaw * TANGENT.xz;
	}
	// Keep the sculpted shape, lighting and shadow pass. Only the camera's
	// depth buffer treats each 2.5D layer as one plane through its feet.
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	view.z += grasp.w;
	if (sole_z < 0. && !IN_SHADOW_PASS) {
		view.z = sole_z;
	}
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	vec2 grid = vec2(textureSize(actor,0));
	vec2 at = (floor(UV*grid)+.5)/grid;
	vec4 texel = texture(actor,at);
	if (texel.a < .5) { discard; }
	if (grasp.z > 0. && distance(at*grid,grasp.xy) < grasp.z) { discard; }
	float body_h = height_at(at.y);
	vec4 relief = sculpted ? texture(relief_map,at) : vec4(.5,.5,1.,0.);
	NORMAL_MAP = relief.rgb;
	NORMAL_MAP_DEPTH = mix(.46,.90,relief.a);
	float rim = max(0.,texel.a-texture(actor,at-1./grid).a);
	float glint = max(0.,dot(texel.rgb-texture(actor,at+vec2(0.,1.)/grid).rgb,
		vec3(.2126,.7152,.0722)));
	vec3 base = texel.rgb*min(tint.rgb,vec3(1.))*mix(vec3(1.),env_tint,env_mix);
	base *= mix(0.86, 1.04, body_h);
	ALBEDO = mix(base,vec3(1.),hit*.052);
	EMISSION = base*.26 + edge_light*(rim*.49+glint*.14)
		+ max(tint.rgb-vec3(1.),vec3(0.)) + vec3(.060,.035,.019)*hit;
	SPECULAR = .08+.28*glint;
	ROUGHNESS = .94-.42*glint;
	ALPHA = texel.a*opacity*tint.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
