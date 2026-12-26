extends Node3D
## Presentation only. Never mutate the live display list or its hit regions.
const Builder = preload("res://view/sy_map_builder_3d.gd")
const FOCUS = preload("res://view/shaders/focus.gdshader")
const GODRAYS = preload("res://view/shaders/godrays.gdshader")
const HEIGHT := 11.6
const UNIT := Builder.UNIT
const SIN_ELEVATION := Builder.SIN_ELEVATION
# Haze, sun, sun energy, lamp balance, ambient energy, fog density.
# Tuned for strong warm-gold lantern/key vs cool-indigo shadow contrast.
const LIGHT := {
	"dawn":["6f8fa4","ffd88d",1.78,.42,.86,.0072],
	"day":["6e9bb0","ffe9bc",1.86,.18,.82,.0042],
	"dusk":["35486e","ffae6b",1.42,.98,.84,.0064],
	"interior":["483c52","ffca78",0.94,.96,.82,.0028],
	"cave":["243a56","8fd4e6",.70,1.0,.78,.0082],
	"cold":["6d94b4","dff4ff",1.48,.52,.88,.0068],
	"ember":["261922","c85c34",.76,.78,.58,.0082]
}
var view: Control
var builder := Builder.new()
var lens := Camera3D.new()
var movie := preload("res://view/sy_cutscene_stage.gd").new()
var sunlight := DirectionalLight3D.new()
var sky := Environment.new()
var decor := Node3D.new()
var figures := preload("res://view/figures.gd").new()
var scene_key := ""
var preview_options := {}
var last_region := ""
var seconds := 0.
var last_tick := -1
var arena := false
var anchored: Node3D
var impacts: Array[Node3D]=[]
var _portal_root: Node3D
const Portals = preload("res://view/sy_portal_markers.gd")
var _portal_list := []
var _portal_actors: Array[Rect2]=[]
var portal_areas: Array[Rect2]=[]
var _cutscene_mode := false
var _shot_focus := Vector3.INF
var _shot_size := HEIGHT
var player_focus := Vector4.ZERO
var scroll_target := Vector2.INF
var scroll_visual := Vector2.INF
var scroll_jump := false
var map_transform := Transform2D.IDENTITY
var focus_target := Vector3.INF
const Director = preload("res://view/sy_battle_director.gd")
var parts: Dictionary:
	get: return builder.parts
var records: Dictionary:
	get: return builder.scenes

static func ground_point(p: Vector2) -> Vector3:
	return Vector3((p.x-250.)*UNIT,0.,(p.y-175.)*UNIT/SIN_ELEVATION)

func current_surface_material() -> String:
	if anchored==null or _cutscene_mode or not builder.scenes.has(scene_key):
		return builder.surfaces.get(Builder.GROUND_TYPES.get(builder.style,"s"),"stone")
	var stage: Variant=view.get("stage")
	var rw: Variant=stage.root.named.get("rw")
	var node: Variant=stage.root.named.get("zd_map" if "/field/" in scene_key else "bj_d")
	if node==null or rw==null:
		return "stone"
	var local: Vector2=stage.global_matrix(node).affine_inverse()*stage.global_matrix(rw).origin
	return builder.surface(builder.scenes[scene_key],local)

func track_scroll(target: Vector2) -> void:
	if not scroll_target.is_finite() or scroll_target.distance_to(target)>=36.:
		scroll_visual = target
		scroll_jump = true
	scroll_target = target


func advance_map(dt: float) -> Vector3:
	if _cutscene_mode:
		return Vector3.ZERO
	var previous := scroll_visual
	scroll_visual = scroll_visual.lerp(scroll_target,1.-exp(-dt*22.))
	var visual := map_transform
	visual.origin = scroll_visual
	Builder.align(anchored,builder.scenes[scene_key],visual)
	return ground_point(scroll_visual)-ground_point(previous)


func _portrait_area(actor: Variant) -> Rect2:
	var foot: Vector3=actor.target_anchor
	var point := Vector2(250.+foot.x/UNIT,175.+foot.z*SIN_ELEVATION/UNIT)
	var height: float=actor._height/UNIT
	return Rect2(point.round()-Vector2(11,height),Vector2(22,height-5.))

func _refresh_portals(stage: Variant, node: Variant) -> void:
	if anchored==null or not builder.scenes.has(scene_key) or not stage.root.named.has("rw"):
		return
	var row: Dictionary=builder.scenes[scene_key]
	var found := Portals.collect(stage,node,row)
	# A fixed NPC can appear after the map has already been built.
	var reserved: Array[Rect2]=[]
	for actor in figures.pool.values():
		if not actor.role.ends_with("_shw") and actor.entry.get("group")!="scout":
			reserved.append(_portrait_area(actor))
	if found==_portal_list and _portal_actors==reserved:
		return
	_portal_list=found
	_portal_actors=reserved.duplicate()
	portal_areas.clear()
	if is_instance_valid(_portal_root):
		anchored.remove_child(_portal_root)
		_portal_root.queue_free()
		_portal_root=null
	builder.clear_beacons()
	if found.is_empty():
		return
	_portal_root=Node3D.new()
	_portal_root.name="PortalBeacons"
	anchored.add_child(_portal_root)
	var body: Rect2=stage.bounds(stage.root.named.rw)
	body.position-=stage.global_matrix(stage.root.named.rw).origin
	# Consider party silhouettes once at entry, but never chase a moving
	# player or enemy with a door marker.
	for actor in figures.pool.values():
		if actor.role.ends_with("_shw"):
			reserved.append(_portrait_area(actor))
	for door in found:
		var locked: bool=door.state=="locked"
		var pos := Portals.anchor(door.box,body,map_transform,row,reserved)
		if not pos.is_finite():
			# An explicit refusal can be a solid gate with no floor.
			# Keep its seal on the gate. Never float a ring over a wall.
			if not locked:
				continue
			pos=map_transform.affine_inverse()*door.box.get_center().clamp(Portals.MARGIN,Portals.PLAY_AREA.end-Portals.MARGIN)
		var dir := Portals.direction(door.box.get_center())
		var marker := builder.build_portal_beacon(_portal_root,pos,row,dir,door.depth,builder.beacon_lights.size()<4,locked)
		marker.set_meta("depth",door.depth)
		marker.set_meta("status",door.state)
		var padding := Vector2(12,13) if locked else Vector2(23,15)
		portal_areas.append(Rect2(map_transform*pos-padding,padding*2.))
		reserved.append(portal_areas.back())

func refresh_map(stage: Variant) -> void:
	var field := "/field/" in scene_key
	var node: Variant=stage.root.named["zd_map" if field else "bj_d"]
	# Only rebuild the display list on a logic tick. The map, focus and
	# puppet positions are advanced independently on every rendered frame.
	if last_tick==stage.tick and view.get("projected").has(node):
		return
	if last_tick!=-1 and (stage.tick<last_tick or stage.tick-last_tick>2):
		# A seek skips the motion samples that interpolation would require.
		scroll_target=Vector2.INF
	last_tick=stage.tick
	map_transform=stage.global_matrix(node)
	track_scroll(map_transform.origin)
	if field:
		for id in ["wp1","wp2","wp3"]:
			var marker := anchored.get_node_or_null(NodePath(id))
			if marker:
				marker.visible=node.named.has(id) and node.named[id].fields.get("_visible",true)
	var projected := {"ground":true}
	for key in ["bj_d","bj_u","zd_map"]:
		if stage.root.named.has(key):
			projected[stage.root.named[key]]=true
	if field and stage.root.layers.has(1) and stage.root.layers[1].id==1296:
		projected[stage.root.layers[1]]=true
	# Both advertising strips are independent root clips, outside bj_u.
	var banner: Variant=stage.root.layers.get(215) if stage.part=="part1" else stage.root.named.get("ggl")
	if banner!=null and banner.id in [652,1165]:
		projected[banner]=true
	# The original overscan matte leaves a one-pixel black seam at the
	# 500px cut. Restrict this to the known exploration display depths.
	var matte: Variant=stage.root.layers.get(228 if stage.part=="part1" else (99 if field else 498))
	if matte!=null and matte.id==(40 if stage.part=="part1" else 34):
		projected[matte]=true
	# Figures walks the original subtrees including both rw_layer slots;
	# projected only suppresses their duplicate in the source canvas.
	figures.refresh(stage,projected)
	_refresh_portals(stage,node)
	if stage.root.named.has("rw"):
		var p := ground_point(stage.global_matrix(stage.root.named.rw).origin)+Vector3.UP*.84
		if not focus_target.is_finite() or focus_target.distance_to(p)>=1.4 or scroll_jump:
			player_focus=Vector4(p.x,p.y,p.z,1.)
		focus_target=p
	view.set("projected",projected)
	view.queue_redraw()

func setup(source_view: Control) -> void:
	view=source_view
	view.set("environment_preview",self)
	builder.setup()
	add_child(decor)
	add_child(figures)
	figures.setup(view,UNIT,SIN_ELEVATION,builder.scenes)
	var world := WorldEnvironment.new()
	sky.background_mode=Environment.BG_COLOR
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.tonemap_mode=Environment.TONE_MAPPER_ACES
	sky.tonemap_exposure=1.1
	sky.tonemap_white=4.
	sky.fog_enabled=true
	sky.fog_height=-1.2
	sky.fog_height_density=.16
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		sky.ssao_enabled=true
		sky.ssao_radius=.56
		sky.ssao_intensity=1.52
		sky.ssao_power=1.27
		sky.glow_enabled=true
		sky.glow_intensity=.41
		sky.glow_bloom=.035
	world.environment=sky
	add_child(world)
	sunlight.rotation_degrees=Vector3(-47,-39,0)
	sunlight.shadow_enabled=true
	sunlight.shadow_bias=.029
	sunlight.shadow_normal_bias=.84
	sunlight.shadow_blur=1.24
	sunlight.light_angular_distance=.62 if not OS.has_feature("web") else 0.
	sunlight.directional_shadow_max_distance=58.
	add_child(sunlight)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.size=HEIGHT
	lens.far=100
	add_child(lens)
	lens.make_current()
	lens.add_child(movie)
	var post := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size=Vector2(2,2)
	post.mesh=quad
	post.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	post.extra_cull_margin=128.
	var focus := ShaderMaterial.new()
	focus.shader=FOCUS
	focus.set_shader_parameter("lightweight",OS.has_feature("web"))
	focus.render_priority=80
	post.material_override=focus
	lens.add_child(post)
	post.position.z=-1
	sync()

func title_scene(lower: bool) -> void:
	builder.water(decor,Vector3.ZERO,Vector2(52,60))
	for i in 11:
		var x := -13.+i*2.6
		builder.piece(decor,"SnowShelf" if lower else "CliffWall",Vector3(x,-1.7,-9.-sin(i)*2.1),i*1.4,1.18+.41*cos(i*1.6))
	for side in [-1.,1.]:
		for i in 5:
			builder.piece(decor,"SnowShelf" if lower else "Gneiss",Vector3(side*(5.6+i*1.8),-1.2,-3+i*1.6),i*2.8,1.75)
		builder.piece(decor,"SnowPine" if lower else "Juniper",Vector3(side*8.7,0,-3.9),side*.8,1.15)
		builder.piece(decor,"Bamboo" if lower else "Tallow",Vector3(side*9.1,-.1,5.6),side*1.1,1.47)
		builder.piece(decor,"Willow" if not lower else "SnowPine",Vector3(side*8.8,0,14.7),side*.88,1.82)
	builder.piece(decor,"WatersidePavilion",Vector3(-6.2,.09,-2.6),.34,.96)
	for i in 3:
		builder.piece(decor,"Footbridge",Vector3(-5.4+1.15*i,-.19,-.24+3.21*i),.34,1.24)
	builder.piece(decor,"PathLight",Vector3(6.2,.43,.6),-.45,1.22)
	builder.piece(decor,"FrostCluster" if lower else "Willow",Vector3(6.4,0,-1.1),-.3,1.31)
	builder.piece(decor,"WoodenBoat",Vector3(5.44,-.31,6.89),-.36,1.12)
	if not lower:
		for i in 7:
			builder.piece(decor,"LotusCluster",Vector3(-8.7+i*.75,-.31,6.5+sin(i)*1.58),i*1.12,.78)

func arena_scene(row: Dictionary) -> void:
	Director.build_arena(decor,parts,row)
	var set_root := decor.get_node("BattleStage")
	var biome: String = row.get("style", "courtyard")
	var night: float = builder.dusk
	for mesh in set_root.find_children("*","MeshInstance3D",true,false):
		var id: Variant=parts.find_key(mesh.mesh)
		if id!=null:
			builder.crown(mesh,id)
		var sm := mesh.material_override as ShaderMaterial
		if sm and sm.shader and sm.shader.resource_path.ends_with("/sy_arena_floor.gdshader"):
			Builder.apply_terrain_pbr(sm, biome, true, night)
	var director: Variant=view.get("battle").director
	director.native_hud=true
	director.focus_lens(lens)

# Warm golden diagonal Tyndall light shafts (Forward+ & Web gl_compatibility safe).
func add_godrays(parent: Node3D, style: String, light_key: String) -> void:
	if style in ["ember", "forge"]:
		return
	var group := Node3D.new()
	group.name = "GodRays"
	var tint := Color("ffdf98")
	var strength := 0.14
	if style == "grotto":
		tint = Color("8de8e4")
		strength = 0.09
	elif style == "frost":
		tint = Color("d8f0ff")
		strength = 0.12
	elif style == "chamber":
		tint = Color("ffd388")
		strength = 0.075
	elif light_key == "dusk":
		tint = Color("ffbc73")
		strength = 0.16
	elif style == "mist":
		strength = 0.18
	var mat := ShaderMaterial.new()
	mat.shader = GODRAYS
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("intensity", strength)
	mat.set_shader_parameter("speed", 0.16)
	mat.set_shader_parameter("beam_density", 2.8)
	mat.render_priority = 4
	var shafts := [
		[Vector3(-5.8, 2.8, -0.8), Vector2(5.8, 12.5), -0.48, 0.22],
		[Vector3(-2.4, 3.1, -1.6), Vector2(6.4, 13.0), -0.46, 0.16],
		[Vector3(1.6, 2.7, -1.2), Vector2(5.0, 11.8), -0.49, 0.20],
		[Vector3(-8.2, 2.2, 1.4), Vector2(4.6, 11.2), -0.47, 0.26],
	]
	for spec in shafts:
		var qm := QuadMesh.new()
		qm.size = spec[1]
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = spec[0]
		mi.rotation = Vector3(-0.32, spec[3], spec[2])
		group.add_child(mi)
	parent.add_child(group)

# Distant blue-grey ink-wash mountain silhouettes & aerial perspective bands.
# Placed strictly behind all props along the 30-deg orthographic camera ray.
func add_ink_mountains(parent: Node3D, style: String, haze_color: Color) -> void:
	if style in ["chamber", "forge", "grotto"]:
		return
	var group := Node3D.new()
	group.name = "InkMountains"
	# Camera up = (0, 0.856, -0.516): convert target screen band v -> world Y at z_pos.
	var up_y := 0.856
	var up_z := -0.516
	# [z_pos, v_base, v_amp, width, color, alpha, phase]
	var layers := [
		[-20.0, 2.35, 1.45, 42.0, Color("486375").lerp(haze_color, 0.35), 0.78, 1.3],
		[-25.0, 2.95, 1.85, 50.0, Color("637f90").lerp(haze_color, 0.56), 0.64, 2.9],
		[-30.0, 3.60, 2.15, 58.0, Color("849ea9").lerp(haze_color, 0.76), 0.48, 4.7],
	]
	if style == "frost":
		layers[0][4] = Color("5a7a96").lerp(haze_color, 0.34)
		layers[1][4] = Color("82a2bc").lerp(haze_color, 0.54)
		layers[2][4] = Color("a8c4da").lerp(haze_color, 0.74)
	elif style == "ember":
		layers[0][4] = Color("3c2430").lerp(haze_color, 0.34)
		layers[1][4] = Color("58343d").lerp(haze_color, 0.54)
		layers[2][4] = Color("76484b").lerp(haze_color, 0.74)

	for lyr in layers:
		var z_pos: float = lyr[0]
		var v_base: float = lyr[1]
		var v_amp: float = lyr[2]
		var width: float = lyr[3]
		var col: Color = lyr[4]
		var alpha: float = lyr[5]
		var seed_phase: float = lyr[6]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 48
		for i in segs:
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var x0 := (t0 - 0.5) * width
			var x1 := (t1 - 0.5) * width
			var v_top0 := v_base + v_amp * (0.45 + 0.33 * sin(t0 * 11.4 + seed_phase) + 0.22 * cos(t0 * 22.1 - seed_phase * 1.4))
			var v_top1 := v_base + v_amp * (0.45 + 0.33 * sin(t1 * 11.4 + seed_phase) + 0.22 * cos(t1 * 22.1 - seed_phase * 1.4))
			var y_bot := (0.8 - up_z * z_pos) / up_y
			var y_top0 := (v_top0 - up_z * z_pos) / up_y
			var y_top1 := (v_top1 - up_z * z_pos) / up_y
			var b0 := Vector3(x0, y_bot, z_pos)
			var b1 := Vector3(x1, y_bot, z_pos)
			var p0 := Vector3(x0, y_top0, z_pos)
			var p1 := Vector3(x1, y_top1, z_pos)
			var c_bot := Color(haze_color.r, haze_color.g, haze_color.b, 0.0)
			var c_top := Color(col.r, col.g, col.b, alpha)
			st.set_color(c_bot); st.add_vertex(b0)
			st.set_color(c_bot); st.add_vertex(b1)
			st.set_color(c_top); st.add_vertex(p1)
			st.set_color(c_bot); st.add_vertex(b0)
			st.set_color(c_top); st.add_vertex(p1)
			st.set_color(c_top); st.add_vertex(p0)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.disable_fog = true
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(mi)
	parent.add_child(group)

func refresh_arena(stage: Variant) -> void:
	if last_tick==stage.tick and view.get("projected").has(stage.root.layers[1]):
		return
	last_tick=stage.tick
	var hidden := {"ground":true}
	hidden[stage.root.layers[1]]=true
	figures.refresh(stage,hidden,true)
	view.set("projected",hidden)
	view.queue_redraw()

func sync() -> void:
	var stage: Variant=view.get("stage")
	var part: String=stage.part
	var key := ""
	var bottom: Variant=stage.root.layers.get(1)
	if view.call("at_title"):
		key=part+"/title"
	elif bottom!=null and bottom.id in ([792,1244,1272] if part=="part1" else [1646]) and view.get("ui").hud.is_battle(stage):
		key=part+"/arena"
	elif stage.root.named.has("zd_map"):
		key=part+"/field/"+str(stage.root.named.zd_map.frame)
	elif stage.root.named.has("bj_d"):
		key=part+"/map/"+str(stage.root.named.bj_d.frame)
	elif movie.active(stage):
		var cs_map := movie.cutscene_scene_key(stage)
		if builder.scenes.has(cs_map):
			key=part+"/cutscene/"+cs_map
	if builder.scenes.has(key):
		last_region=key
	if key==scene_key and (key!="" or not sky.fog_enabled):
		if arena:
			refresh_arena(stage)
		elif _cutscene_mode:
			figures.refresh_movie(stage)
		elif anchored!=null:
			refresh_map(stage)
		return
	if arena:
		view.get("battle").reset()
	if builder.scenes.has(scene_key) and builder.scenes.has(key):
		var rack: Variant=view.get("rack")
		rack.effect(rack.bank.actions.transition)
	impacts.clear()
	figures.clear_actors()
	anchored=null
	_portal_root=null
	_portal_list.clear()
	_portal_actors.clear()
	portal_areas.clear()
	builder.clear_beacons()
	last_tick=-1
	player_focus=Vector4.ZERO
	focus_target=Vector3.INF
	scroll_target=Vector2.INF
	scroll_visual=Vector2.INF
	scroll_jump=false
	figures.env_tint=Vector3.ONE
	view.set("projected",{})
	scene_key=key
	_cutscene_mode="/cutscene/" in key
	_shot_focus=Vector3.INF
	# The cutscene uses the same environmental lighting as its playable map.
	sky.fog_enabled=key!=""
	var title := key.ends_with("/title")
	view.set("preview_title",title)
	view.queue_redraw()
	builder.lamps.clear()
	for child in decor.get_children():
		decor.remove_child(child)
		child.queue_free()
	arena=key.ends_with("/arena")
	var region := last_region if last_region.begins_with(part+"/") else part+"/map/1"
	var map_lookup := key.substr(key.find("/cutscene/")+10) if _cutscene_mode else (region if arena else key)
	var row: Dictionary=builder.scenes.get(map_lookup,{})
	if title:
		row={"style":"frost" if part=="part2" else "grove","light":"cold" if part=="part2" else "dusk"}
	if row.is_empty():
		sky.background_color=Color("08161d")
		sky.fog_light_color=sky.background_color
		sky.ambient_light_color=Color("94aab9")
		sky.ambient_light_energy=1.
		return
	if not preview_options.is_empty():
		row=row.duplicate()
		if preview_options.has("style") and row.has("grid"):
			var before: String=Builder.GROUND_TYPES[row.style]
			var after: String=Builder.GROUND_TYPES[preview_options.style]
			row.grid=row.grid.map(func(line: String): return line.replace(before,after))
		row.style=preview_options.get("style",row.style)
		row.light=preview_options.get("light",row.light)
	var preset: Array=LIGHT[row.light]
	figures.env_tint=figures.TINT[row.light]
	sky.background_color=Color(preset[0])
	sky.fog_light_color=sky.background_color
	sky.fog_density=preset[5]
	sky.ambient_light_color=sky.background_color.lightened(.23)
	sky.ambient_light_energy=preset[4]
	sunlight.light_color=Color(preset[1])
	sunlight.light_energy=preset[2]
	builder.begin(row.style,preset[3])
	var weather := preload("res://view/weather.gd").new()
	decor.add_child(weather)
	weather.scatter(preview_options.get("weather",row.style))
	builder.mist(decor)
	add_godrays(decor, row.style, row.light)
	add_ink_mountains(decor, row.style, sky.background_color)
	if title:
		title_scene(part=="part2")
	elif arena:
		arena_scene(row)
		refresh_arena(stage)
	elif _cutscene_mode:
		# Marks live on the map grid. Map origin and actor feet share one transform.
		anchored=Node3D.new()
		anchored.name="Map"
		decor.add_child(anchored)
		builder.assemble(anchored,row)
		builder.frame(decor,row,false)
		var origin_shift := Vector2(-float(row.origin[0]),-float(row.origin[1]))
		var xform := Transform2D.IDENTITY.translated(origin_shift)
		map_transform=xform
		scroll_target=origin_shift
		scroll_visual=origin_shift
		Builder.align(anchored,row,xform)
		figures.refresh_movie(stage)
	else:
		anchored=Node3D.new()
		anchored.name="Map"
		decor.add_child(anchored)
		builder.assemble(anchored,row)
		if "/field/" in key:
			# wp* are real blocked, interactive pick-ups on the scrolling
			# layer. Give them a three-dimensional marker at their own origin.
			var map: Variant=stage.root.named.zd_map
			for name in ["wp1","wp2","wp3"]:
				if map.named.has(name):
					var offset: Vector2=map.named[name].local_transform().origin-Vector2(row.origin[0],row.origin[1])
					var at := Vector3(offset.x,0,offset.y)*Builder.CM
					var marker := builder.piece(anchored,"PathLight",at,0,.58)
					marker.name=name
		builder.frame(decor,row,"/field/" in key)
		refresh_map(stage)

func _frame_cast(delta: float, base_size: float) -> Vector3:
	# Use the live, interpolated sole positions. Frame a wide group before
	# tightening on a conversation. Leave the bottom third for subtitles.
	var bounds := AABB()
	var first := true
	var tallest := 0.
	for puppet in figures.pool.values():
		var pt: Vector3=puppet.visual_anchor
		bounds=AABB(pt,Vector3.ZERO) if first else bounds.expand(pt)
		tallest=maxf(tallest,puppet._height)
		first=false
	if first:
		return Vector3.ZERO
	var center := bounds.get_center()
	var width := bounds.size.x
	var size := maxf(base_size*.69, (width+3.)*.76)
	size=maxf(size, (bounds.size.z*SIN_ELEVATION+tallest+1.)*1.45)
	if width<2. and tallest<2.6:
		size=base_size*.62
	# The lens follows feet, not a hull centered halfway up a body.
	# Preserve headroom for the two dragons and space above the dialogue
	# panel for the nearest row of actors.
	var half_depth := bounds.size.z*SIN_ELEVATION*.5
	size=maxf(size,(tallest+half_depth-.12)/.424)
	size=maxf(size,(half_depth+.12)/.135)
	center.y=.14
	var stage: Variant=view.get("stage")
	if stage.root.frame < (41 if stage.part=="part1" else 132):
		# Leave the pre-title calligraphy and episode seal clear.
		center.x-=size*.32
	if _shot_focus.is_finite() and delta>0. and center.distance_to(_shot_focus)<6.:
		var weight := 1.-exp(-delta*4.5)
		_shot_focus=_shot_focus.lerp(center,weight)
		_shot_size=lerpf(_shot_size,size,weight)
	else:
		_shot_focus=center
		_shot_size=size
	# A character can enter on the very first tick of a line. Keep the
	# group inside the gap between the two possible speaker portraits,
	# even while easing the camera to the new center.
	if stage.root.frame >= (114 if stage.part=="part1" else 205):
		var viewport_width := minf(606.,get_viewport().get_visible_rect().size.aspect()*350.)
		var half_gap := maxf(100.,viewport_width*.5-150.)/350.
		_shot_size=maxf(_shot_size,(width*.5+.58)/half_gap)
		var limit := maxf(0.,_shot_size*half_gap-width*.5-.58)
		_shot_focus.x=clampf(_shot_focus.x,center.x-limit,center.x+limit)
	if figures.turtle:
		# Keep the waterline and the small shell above the text panel.
		var shell:Vector3=figures.turtle.position
		var grow:float=figures.turtle.growth
		_shot_size=maxf(_shot_size,8.3+grow*1.6)
		_shot_focus.z=maxf(_shot_focus.z,shell.z-.38)
		_shot_focus.x=lerpf(center.x,shell.x-.42,.4)
	lens.size=_shot_size
	player_focus=Vector4(center.x,center.y+.74,center.z,1.)
	return _shot_focus

func animate_impacts() -> void:
	var used := 0
	for hit in view.get("battle").get("bursts"):
		if hit.age>=.54:
			continue
		if impacts.size()<=used:
			var fx := preload("res://view/arena_fx.gd").new()
			decor.add_child(fx)
			impacts.append(fx)
		var item := impacts[used]
		item.visible=true
		# Lift the origin along the viewing ray, keeping the projected center.
		item.position=ground_point(hit.center)+Vector3(0,13.5,22.4).normalized()*1.15
		item.call("pose",hit)
		used+=1
	for i in range(used,impacts.size()):
		impacts[i].visible=false

func _process(delta: float) -> void:
	advance_frame(delta)

func advance_frame(delta: float, tick_fraction := -1.) -> void:
	sync()
	var dt := 0. if view.get("paused") else delta
	var scroll := Vector3.ZERO
	if anchored!=null:
		scroll=advance_map(dt)
		if tick_fraction<0. and view.is_processing():
			tick_fraction=clampf(float(view.get("elapsed"))/view.tick_seconds(),0.,1.)
		if focus_target.is_finite():
			var aim := Vector4(focus_target.x,focus_target.y,focus_target.z,1.)
			player_focus=player_focus.lerp(aim,1.-exp(-dt*22.))
	figures.advance(dt,tick_fraction,scroll,scroll_jump)
	scroll_jump=false
	seconds+=delta
	builder.animate(seconds,player_focus)
	var orbit := 0.028*sin(seconds*0.16) if scene_key.ends_with("/title") else 0.0
	var screen := get_viewport().get_visible_rect().size
	var base_size := HEIGHT*maxf(1.0,500.0/350.0*screen.y/maxf(1,screen.x))
	lens.size=base_size
	movie.sync(view.get("stage"),lens,screen,0. if view.get("paused") else delta)
	var focus := Vector3(0,1.06,0) if scene_key.ends_with("/title") else Vector3.ZERO
	if _cutscene_mode:
		focus=_frame_cast(dt,base_size)
	if arena:
		var battle: Variant=view.get("battle")
		battle.advance(self,0. if view.get("paused") else delta)
		animate_impacts()
		var camera: Dictionary=battle.director.compute_camera(seconds,focus,lens.size)
		lens.size=camera.size
		lens.position=camera.position
		lens.look_at(camera.focus)
		return
	lens.position=focus+Vector3(22.4*sin(orbit),13.5,22.4*cos(orbit))
	lens.look_at(focus)
	figures.sort_at_feet(lens)
