shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, depth_test_disabled;
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform vec2 grid = vec2(4.,2.);
uniform float frame = 0.;
uniform float intensity = 1.;
uniform float black_floor = 0.04;
uniform float edge_feather = 0.10;
uniform float edge_feather_top = 0.10;

void vertex() {
	// Face the lens without tilting the foot ring or the point light.
	// Replacing the basis below also removes the mesh instance scale.
	VERTEX.xy*=vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}

void fragment() {
	vec2 tile = vec2(mod(frame,grid.x),floor(frame/grid.x));
	vec2 cell_size = max(vec2(textureSize(atlas,0))/grid,vec2(1.0));
	vec2 inset = 0.5/cell_size;
	vec2 local_uv = clamp(UV,vec2(0.0),vec2(1.0));
	vec2 cell_uv = mix(inset,vec2(1.0)-inset,local_uv);
	vec3 light = texture(atlas,(tile+cell_uv)/grid).rgb;
	vec3 clean = max(vec3(0.0),(light-black_floor)/max(1.0-black_floor,0.001));
	float fe = max(edge_feather,0.001);
	float ft = max(edge_feather_top,0.001);
	float mask = smoothstep(0.0,fe,local_uv.x)
		* smoothstep(0.0,fe,1.0-local_uv.x)
		* smoothstep(0.0,ft,local_uv.y)
		* smoothstep(0.0,fe,1.0-local_uv.y);
	ALBEDO = clean*2.45*mask;
	ALPHA = intensity*mask;
}
