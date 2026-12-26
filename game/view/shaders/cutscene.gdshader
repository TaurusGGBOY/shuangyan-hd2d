shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D painting : source_color, filter_linear, repeat_disable;
uniform bool opening = false;
uniform float framing = 1.;
uniform float seconds = 0.0;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float mist(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash21(i), hash21(i + vec2(1,0)), f.x),
		mix(hash21(i + vec2(0,1)), hash21(i + vec2(1,1)), f.x), f.y);
}

void fragment() {
	vec2 ratio = vec2(textureSize(painting, 0)) / VIEWPORT_SIZE;
	vec2 cover = min(ratio.x, ratio.y) / ratio;
	float t = seconds;
	vec2 drift = vec2(.012*sin(.13*t), .008*cos(.19*t));
	vec2 uv = .5 + cover*((UV-.5)/ (1.046+.018*sin(.21*t)) + drift)/framing;
	vec3 ink = texture(painting, uv).rgb;
	vec2 p = UV*vec2(4.,12.) - vec2(.077*t,.3*sin(.2*t));
	float cloud = mist(p) * .7 + mist(p*2.2 + vec2(.15*t,0.)) * .3;
	float veil = smoothstep(.35,.87,cloud) * (1.-smoothstep(.0,.22,abs(UV.y-.69)));
	ink = mix(ink,vec3(.55,.64,.68),.16*veil);
	vec2 field = UV*vec2(21.,12.) + vec2(.09*t,-.33*t);
	float seed = hash21(floor(field));
	float dust = length(fract(field)-.5-.27*sin(vec2(42.,23.)*seed+t*.42));
	float glow = (.8*exp(-dust*65.)+.08*exp(-dust*12.))*smoothstep(.74,1.,seed);
	ink += vec3(1.,.72,.32)*glow*(.65+.35*cos(seed*8.+t*1.3));
	ink *= 1.-.52*smoothstep(.68,1.,UV.y)-.19*smoothstep(.25,.72,length(UV-.5));
	if (opening) {
		float wash = smoothstep(.19,.56,length((UV-vec2(.26,.28))*vec2(1.3,.9)));
		ink = mix(vec3(.008,.022,.035),ink,.075+.925*wash);
	}
	ALBEDO = ink;
}
