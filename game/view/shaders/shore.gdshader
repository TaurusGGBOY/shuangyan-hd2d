shader_type spatial;
render_mode cull_disabled, diffuse_burley;
varying vec3 shore_pos;
void vertex() {
	shore_pos=VERTEX;
}
void fragment() {
	float tide=sin(shore_pos.x*17.+shore_pos.z*12.+TIME*1.42);
	float damp=1.-smoothstep(-.31,-.14,shore_pos.y+.019*tide);
	float foam=1.-smoothstep(.006,.038,abs(shore_pos.y+.292+.014*tide));
	ALBEDO=mix(vec3(.086,.106,.093),vec3(.027,.069,.068),damp);
	EMISSION=foam*vec3(.18,.31,.25);
	ROUGHNESS=.93-.33*damp;
}
