shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 ink : source_color;
uniform float strength;
uniform float spin;

void fragment() {
	vec2 p = (UV-.5)*2.;
	float a = atan(p.y,p.x+.00001)+spin;
	float d = length(p);
	float circles = min(abs(d-.85),abs(d-.77));
	float petals = abs(d-.52-.15*cos(a*8.));
	float ray = smoothstep(.76,1.,cos(a*32.))*smoothstep(.65,.78,d)*(1.-smoothstep(.8,.92,d));
	float gilt = exp(-96.*circles)+.66*exp(-87.*petals)+ray;
	ALBEDO = ink*1.8;
	ALPHA = strength*(gilt+.26*exp(-3.7*d*d));
}
