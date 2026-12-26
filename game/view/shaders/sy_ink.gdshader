shader_type spatial;
render_mode cull_disabled, diffuse_burley, alpha_to_coverage;
uniform sampler2D frame : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D rest : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D profile : source_color, filter_linear_mipmap, repeat_disable;
uniform bool leading;
uniform bool along_x;
uniform vec3 anchor;
uniform float mix_rest;
uniform float foot_phase = 0.;
uniform bool toward = false;
uniform float chest;
uniform float pivot_turn;
uniform bool walking;
uniform bool human = false;
uniform bool flip = false;
uniform float opacity = 1.;
uniform float hit_gain = 1.;

// Joint positions in the 192 x 144 hero_battle_magic relief, measured
// from the lower left. Only that pose receives nonzero joint weights.
uniform vec2 sword_seal = vec2(0.0);
vec2 rotate_limb(vec2 v, float angle) {
	return mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle))) * v;
}

void vertex() {
	vec2 size = vec2(textureSize(frame,0));
	vec2 p = VERTEX.xy-anchor.xy;
	if (sword_seal.x > 0.) {
		vec2 v = VERTEX.xy;
		vec2 shoulder = vec2(110., 56.);
		vec2 elbow = vec2(128., 56.);
		vec2 wrist = vec2(140., 57.);
		float upper = -.79*sword_seal.x + .40*sword_seal.y;
		float lower = 1.96*sword_seal.x - .12*sword_seal.y;
		float hand = .13*sword_seal.x + .14*sword_seal.y;
		vec2 bend = shoulder + rotate_limb(elbow-shoulder, upper);
		vec2 palm = bend + rotate_limb(wrist-elbow, lower);
		vec2 arm = mix(shoulder+rotate_limb(v-shoulder,upper),
			bend+rotate_limb(v-elbow,lower),smoothstep(122.,134.,v.x));
		arm = mix(arm,palm+rotate_limb(v-wrist,hand),smoothstep(136.,144.,v.x));
		float limb = smoothstep(109.,119.,v.x)*smoothstep(43.,51.,v.y)
			* (1.-smoothstep(61.,65.,v.y)*(1.-smoothstep(121.,125.,v.x)));
		p += (arm-v)*limb;
	}
	// Register only the legs. Full-width scanline warping made the belt,
	// sword and shoulders swivel in opposite directions on each contact.
	float h = clamp(p.y/anchor.z,0.,1.);
	float legs = 1.-smoothstep(.21,.38,h);
	p += (UV2-UV)*vec2(size.x,-size.y)*mix_rest*legs;
	p.y += anchor.z*chest*smoothstep(.32,.85,h);
	if (human) {
		// Shorten the crown and lengthen the garment without changing either endpoint.
		p.x *= .91-.075*smoothstep(.53,.68,h);
		p.y += anchor.z*.079*min(h/.56,(1.-h)/.44);
	}
	float turn = -pivot_turn*(.19+.08*smoothstep(.26,.79,h));
	float depth = VERTEX.z*.60*smoothstep(0.,.12,h);
	// Opposite ankle trajectories taper to zero at the hem. Both soles
	// return to ground at each crossing, without any lateral translation.
	float side = smoothstep(-.7,.7,p.x)*2.-1.;
	float ankle = 1.-smoothstep(.075,.235,h);
	float step_height = foot_phase*side;
	p.y += max(0.,step_height)*anchor.z*.064*ankle;
	depth += step_height*anchor.z*.055*ankle*(toward ? 1. : -1.);
	float x = p.x*cos(turn)+depth*sin(turn);
	VERTEX.z = depth*cos(turn)-p.x*sin(turn)*smoothstep(0.,.14,h);
	VERTEX.xy = anchor.xy+vec2(flip ? -x : x,p.y);
	NORMAL = normalize(vec3(NORMAL.x*cos(turn)+NORMAL.z*sin(turn),NORMAL.y,
		NORMAL.z*cos(turn)-NORMAL.x*sin(turn)));
}

vec4 stroke(sampler2D sheet, vec2 uv) {
	// Reconstruct the silhouette independently of the colour blocks.
	vec2 texel = 1. / vec2(textureSize(sheet,0));
	vec4 c = texture(sheet,uv);
	vec4 a = texture(sheet,uv+vec2(texel.x,0.))+texture(sheet,uv-vec2(texel.x,0.))
		   + texture(sheet,uv+vec2(0.,texel.y))+texture(sheet,uv-vec2(0.,texel.y));
	vec4 b = texture(sheet,uv+texel)+texture(sheet,uv-texel)
		   + texture(sheet,uv+vec2(texel.x,-texel.y))+texture(sheet,uv+vec2(-texel.x,texel.y));
	float cover = (a.a*2.+b.a+4.*c.a)/16.;
	if (c.a<.36 && cover>.58) c.rgb = a.rgb*.22;
	c.a = smoothstep(.23,.64,cover);
	return c;
}

void fragment() {
	vec2 size = vec2(textureSize(frame,0));
	vec2 at = UV;
	float phase = abs(pivot_turn)*.63661977;
	float head = smoothstep(.41,.65,1.-UV.y);
	float shift = (.021+.06*head)*sign(pivot_turn);
	if (human) at.x += phase*shift*(along_x ? .39 : 1.);
	vec4 c = stroke(frame,at);
	if (walking) {
		float height = ((1.-UV.y)*size.y-anchor.y)/anchor.z;
		float upper = smoothstep(.29,.44,height);
		vec2 rest_uv = mix(UV2,UV,smoothstep(.21,.38,height));
		vec4 neutral = stroke(rest,rest_uv + (at-UV));
		c = mix(c,neutral,max(upper,smoothstep(.08,.95,mix_rest)));
	}
	if (human && phase>.001) {
		// Adjacent views share a foot pivot. Eyes lead and feet follow the torso.
		float lead = (head-.50)*(leading ? .26 : -.26);
		vec2 other = UV-vec2((1.-phase)*shift*(along_x ? 1. : .39),0.);
		vec4 next = stroke(profile,other);
		// Keep the eyes in one view even when the two silhouettes overlap.
		float width = mix(.215,.035,head);
		float amount = smoothstep(.5-width,.5+width,phase+lead);
		float coverage = mix(c.a,next.a,amount);
		c.rgb = mix(c.rgb,next.rgb,amount*next.a/max(.0001,coverage));
		c.a = coverage;
	}
	// Preserve the ink value and broad painted folds in light and shade.
	vec3 paint = hit_gain*c.rgb*vec3(1.02,.98,.94);
	ALBEDO = paint*.65;
	EMISSION = paint*.54;
	SPECULAR = .03;
	ROUGHNESS = .93;
	ALPHA = c.a*opacity;
	ALPHA_SCISSOR_THRESHOLD = .47;
	ALPHA_ANTIALIASING_EDGE = .14;
	ALPHA_TEXTURE_COORDINATE = UV*size;
}
