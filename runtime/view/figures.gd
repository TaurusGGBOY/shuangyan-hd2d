extends Node3D
## Read-only projection of the live display list. Only unknown geometry uses
## the legacy capture path. All actor poses use the lossless sprite atlases.
const Anim = preload("res://view/sy_char_anim.gd")
const Terrain = preload("res://view/sy_map_builder_3d.gd")
const Companion = preload("res://view/sy_companion.gd")
const TINT := {
	"dawn":Vector3(1.12,1.02,.86), "day":Vector3(.98,1.04,1.02),
	"dusk":Vector3(1.24,.91,.74), "interior":Vector3(1.21,.97,.71),
	"cave":Vector3(.66,.96,1.16), "cold":Vector3(.76,1.02,1.29),
	"ember":Vector3(1.42,.74,.56)
}
# The sparring partner is a human sharing Qing Shuang's combat scale.
const BOSS_HEIGHT := {"zy":90.,"vine":142.,"lord":148.,"possessed":136.,
	"dragon":164.,"frost":148.,"flame":154.}
const PARTY_HEIGHT := {"qs":90.,"qs2":90.,"lj":90.,"yh":86.,"wj":86.,"yx":86.,"hh":73.}
const CANONICAL_ADULT_MALE := 58.0
const CANONICAL_ADULT_FEMALE := 55.0
const CANONICAL_CHILD := 47.0
const CANONICAL_SMALL_ANIMAL := 24.0
const CANONICAL_SCOUT := 44.0
const CANONICAL_HEIGHT := {
	# Party
	"qs":CANONICAL_ADULT_MALE, "qs2":CANONICAL_ADULT_MALE, "lj":CANONICAL_ADULT_MALE,
	"yh":CANONICAL_ADULT_FEMALE, "wj":CANONICAL_ADULT_FEMALE, "yx":CANONICAL_ADULT_FEMALE,
	"hh":CANONICAL_CHILD,
	# Zhi Yan's polearm sheet holds a bent-knee fighting stance even at rest.
	# Align eyes and shoulders to the upright party without squeezing the shaft.
	"zy":54.0, "youth":CANONICAL_CHILD,
	# Adult male NPCs
	"apprentice":CANONICAL_ADULT_MALE, "beggar":CANONICAL_ADULT_MALE,
	"boatman":CANONICAL_ADULT_MALE, "court":CANONICAL_ADULT_MALE, "dao":CANONICAL_ADULT_MALE,
	"elder":CANONICAL_ADULT_MALE, "father":CANONICAL_ADULT_MALE,
	"grandpa":CANONICAL_ADULT_MALE, "guard":CANONICAL_ADULT_MALE, "headman":CANONICAL_ADULT_MALE,
	"herbalist":CANONICAL_ADULT_MALE, "judge":CANONICAL_ADULT_MALE, "keeper":CANONICAL_ADULT_MALE,
	"master":CANONICAL_ADULT_MALE, "sage":CANONICAL_ADULT_MALE, "scholar":CANONICAL_ADULT_MALE,
	"scribe":CANONICAL_ADULT_MALE, "smith":CANONICAL_ADULT_MALE, "student":CANONICAL_ADULT_MALE,
	"vendor":CANONICAL_ADULT_MALE, "villager":CANONICAL_ADULT_MALE, "waiter":CANONICAL_ADULT_MALE,
	# Adult/teen female NPCs
	"attendant":CANONICAL_ADULT_FEMALE, "tailor":CANONICAL_ADULT_FEMALE, "deity":CANONICAL_ADULT_FEMALE,
	"florist":CANONICAL_ADULT_FEMALE, "grandma":CANONICAL_ADULT_FEMALE, "lady":CANONICAL_ADULT_FEMALE,
	"maid":CANONICAL_ADULT_FEMALE, "mother":CANONICAL_ADULT_FEMALE, "nuwa":CANONICAL_ADULT_FEMALE,
	"pink":CANONICAL_ADULT_FEMALE, "spirit":CANONICAL_ADULT_FEMALE,
	# Small animals & small non-battle demon
	"hen":CANONICAL_SMALL_ANIMAL, "chick":CANONICAL_SMALL_ANIMAL, "rabbit":CANONICAL_SMALL_ANIMAL,
	"imp":CANONICAL_CHILD,
	# Non-battle giant beasts / bosses
	"possessed":88.0, "vine":94.0, "lord":96.0, "phoenix":98.0,
	"frost":98.0, "flame":100.0, "dragon":108.0, "jade_dragon":108.0
}

static func canonical_height(sprite_key: String, group := "") -> float:
	if group == "scout":
		return CANONICAL_SCOUT
	if CANONICAL_HEIGHT.has(sprite_key):
		return float(CANONICAL_HEIGHT[sprite_key])
	return CANONICAL_ADULT_MALE
const Puppet = preload("res://view/sy_puppet_3d.gd")
const Surface=preload("res://view/stage_surface.gd")
const Actor=preload("res://view/shaders/actor.gdshader")
const Outline=preload("res://view/shaders/outline.gdshader")
const Contact=preload("res://view/shaders/contact.gdshader")
const ARENA := ["ema_v","emb_v","emc_v","qs_img","yh_img"]
const STAGE := Rect2(0,0,500,350)
const DIRECTIONS := ["down","left","up","right"]
const PURSUIT := ["up","right","down","left"]
const HERO_POSES := {
	1:"idle", 2:"idle", 3:"attack", 4:"hit", 5:"guard", 6:"dodge", 7:"downed",
	11:"cast", 12:"cast", 15:"attack", 16:"attack", 17:"attack", 18:"attack", 29:"item"
}
var animations := Anim.new()
var env_tint := Vector3.ONE
var pool := {}
var fragments := {}
var culled := {}
var offsets := {}
var preview_roles := {}
var fixed_local_anchors := {}
const Blocking = preload("res://view/sy_cutscene_blocking.gd")
const Movie = preload("res://view/sy_cutscene_stage.gd")
var catalog: Dictionary
var textures := {}
const Lake=preload("res://view/sy_lake_turtle.gd")
var turtle: Lake
var movie_root: Variant
var movie_tick := -1
var screen: Control
var unit: float
var elevation: float
var _map_layouts: Dictionary = {}

func setup(view: Control, step: float, sine: float, layouts: Dictionary = {}) -> void:
	screen=view
	unit=step
	elevation=asin(sine)
	_map_layouts=layouts
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_sprites.json"))

func material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=shader
	return mat

func surface(rect: Rect2) -> SubViewport:
	var capture := Surface.new()
	add_child(capture)
	capture.configure(screen,Vector2i(rect.size*3))
	return capture

func make_actor(rect: Rect2) -> Dictionary:
	var capture := surface(rect)
	var body := MeshInstance3D.new()
	body.mesh=QuadMesh.new()
	body.rotation.x=-elevation
	var paint := material(Actor)
	paint.set_shader_parameter("actor",capture.get_texture())
	paint.set_shader_parameter("env_tint",env_tint)
	var line := material(Outline)
	line.set_shader_parameter("actor",capture.get_texture())
	line.render_priority=81
	paint.next_pass=line
	body.material_override=paint
	add_child(body)
	var shade := MeshInstance3D.new()
	shade.mesh=PlaneMesh.new()
	shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.material_override=material(Contact)
	add_child(shade)
	return {"capture":capture,"body":body,"shade":shade}

# Deliberately separate the rendered extent from the Flash hitTest extent.
static func painted_bounds(stage: Variant, clip: Variant, base: Transform2D) -> Rect2:
	if not clip.fields.get("_visible",true) or clip.instance.has("mask_to"):
		return Rect2()
	var opacity: float=clip.instance.get("color",{}).get("alphaMultTerm",256)/256.0
	if float(clip.fields.get("_alpha",opacity*100))<=.1:
		return Rect2()
	var pose: Transform2D=base*clip.local_transform()
	var symbol: Dictionary=stage.library.get(str(clip.id),{})
	if symbol.has("rect"):
		return pose*stage.symbol_rect(symbol)
	var extent := Rect2()
	for child in clip.layers.values():
		var piece := painted_bounds(stage,child,pose)
		if piece.has_area():
			extent=extent.merge(piece) if extent.has_area() else piece
	return extent

func draw_fragment(stage: Variant, clip: Variant, active: Dictionary) -> void:
	var owner: Variant=clip.parent.get_ref()
	if not owner.fields.get("_visible",true):
		return
	var base: Transform2D=stage.global_matrix(owner)
	var bounds := painted_bounds(stage,clip,base)
	var window := bounds.intersection(STAGE)
	if not window.has_area():
		return
	var corner := window.position.floor()-Vector2(2,2)
	var rect := Rect2(corner,window.end.ceil()+Vector2(2,2)-corner)
	if not fragments.has(clip):
		fragments[clip]=make_actor(rect)
	var slot: Dictionary=fragments[clip]
	var edge := Vector3(.31,.21,.098)
	var role: String=clip.instance.get("name","")
	if role.begins_with("qs"):
		edge=Vector3(.13,.31,.42)
	elif role.begins_with("yh"):
		edge=Vector3(.43,.15,.064)
	slot.body.material_override.set_shader_parameter("edge_light",edge)
	slot.capture.size=Vector2i(rect.size*3)
	slot.capture.refresh(clip,base.translated(-rect.position).scaled(Vector2.ONE*3))
	var foot := Vector3((bounds.get_center().x-250)*unit,0,(bounds.end.y-175)*unit/sin(elevation))
	var up := Vector3(0,cos(elevation),-sin(elevation))
	slot.body.position=foot+up*(bounds.end.y-rect.get_center().y)*unit+Vector3.RIGHT*(rect.get_center().x-bounds.get_center().x)*unit
	slot.body.mesh.size=rect.size*unit
	slot.shade.position=foot+Vector3.UP*.012
	slot.shade.mesh.size=Vector2(clampf(bounds.size.x*.85,10,46),10)*unit
	active[clip]=true

func retire(slot: Dictionary) -> void:
	slot.body.visible=false
	slot.shade.visible=false
	slot.capture.clip=null
	for node in slot.values():
		node.queue_free()


func set_fighter_offset(role_name: String, world_offset: Vector3, flash_tint := Color.WHITE, pose_override := "",
		progress := -1., contact := false) -> void:
	offsets[role_name] = [world_offset,flash_tint,pose_override,progress,contact]
	for actor: Puppet in pool.values():
		if actor.role == role_name:
			actor.offset(world_offset,flash_tint,pose_override,progress,contact)


func clear_fighter_offsets() -> void:
	offsets.clear()
	for actor: Puppet in pool.values():
		actor.offset(Vector3.ZERO,Color.WHITE,"")


func advance(delta: float, tick_fraction: float, scroll: Vector3, jump: bool) -> void:
	if turtle:
		turtle.animate(delta)
		turtle.glide(tick_fraction)
		if Lake.on_back(turtle.row) and pool.has("yh"):
			pool.yh.snap(turtle.deck())
	for actor: Puppet in pool.values():
		if jump:
			actor.snap(actor.anchor)
		actor.advance(delta,tick_fraction,scroll)


# Reserve one depth step on either side of a body for its own weapon.
# .002 m also exceeds one 16-bit depth step across the 100 m camera range.
const LAYER_GAP := .002

func sort_at_feet(lens: Camera3D) -> void:
	if pool.is_empty() and fragments.is_empty():
		return
	var to_view := lens.get_camera_transform().affine_inverse()*global_transform
	var layers := []
	for actor: Puppet in pool.values():
		# Use the interpolated ground point, including terrain elevation but
		# excluding the walk cycle's lift, the relief and the weapon pivot.
		var z := (to_view*(actor.visual_anchor+actor.shift)).z
		var leader := actor.role in ["qs_shw","qs2_shw"]
		layers.append({"z":z, "order":actor.get_index(), "leader":leader,
				"body":actor.paint, "props":actor.front_props,
				"weapon":actor.weapon_node.material_override if actor.weapon_node.visible else null})
	for slot: Dictionary in fragments.values():
		var foot: Vector3 = slot.shade.position-Vector3.UP*.012
		layers.append({"z":(to_view*foot).z, "order":slot.body.get_index(), "leader":false,
				"body":slot.body.material_override, "props":[], "weapon":null})
	layers.sort_custom(func(a, b):
		if a.z != b.z:
			return a.z < b.z
		# The original follower is behind the leader at equal Y.
		if a.leader != b.leader:
			return b.leader
		return a.order < b.order)
	var previous := -INF
	for layer in layers:
		var z := maxf(layer.z, previous+3.*LAYER_GAP)
		layer.body.set_shader_parameter("sole_z",z)
		if layer.weapon:
			var front: bool = layer.weapon.render_priority > layer.body.render_priority
			layer.weapon.set_shader_parameter("sole_z",z+(LAYER_GAP if front else -LAYER_GAP))
		previous = z
		for material: ShaderMaterial in layer.props:
			previous += LAYER_GAP
			material.set_shader_parameter("sole_z",previous+LAYER_GAP)


func actor_alpha(clip: Variant) -> float:
	var value := 1.0
	var cursor: Variant = clip
	while cursor != null:
		if not cursor.fields.get("_visible",true):
			return 0.0
		var mul := float(cursor.instance.get("color",{}).get("alphaMultTerm",256))/256.
		value *= float(cursor.fields.get("_alpha",mul*100.))*.01
		cursor = cursor.parent.get_ref() if cursor.parent != null else null
	return clampf(value,0.,1.)


func atlas(key: String) -> Texture2D:
	if not textures.has(key):
		var path := "res://assets/hd2d/sprites/%s.png" % key
		if not ResourceLoader.exists(path):
			return null
		textures[key] = load(path)
	return textures[key]


func on_ground(pixel: Vector2) -> Vector3:
	return Vector3((pixel.x-250.)*unit,0,(pixel.y-175.)*unit/sin(elevation))


func fixed_floor(stage: Variant, foot: Vector2) -> float:
	# Several stationary NPCs stand on raised, non-walkable scenery. The
	# player and followers walk on the continuous zero plane between cells.
	var map: Variant = stage.root.named.get("bj_d")
	if map == null:
		return 0.
	var row: Dictionary = _map_layouts.get("%s/map/%d"%[stage.part,map.frame],{})
	if row.is_empty():
		return 0.
	var local: Vector2 = stage.global_matrix(map).affine_inverse()*foot - Vector2(row.origin[0],row.origin[1])
	return maxf(0., Terrain.level(row,floori(local.x/row.cell),floori(local.y/row.cell)))


func stable_fixed_foot(stage: Variant, clip: Variant, transform_2d: Transform2D, fallback: Vector2) -> Vector2:
	var cid := str(clip.id)
	var tl: Dictionary = stage.timelines.get(cid, {})
	if tl.is_empty() or int(tl.get("length", 1)) <= 1:
		return fallback
	var cache_key := "%s:%s" % [stage.part, cid]
	if not fixed_local_anchors.has(cache_key):
		var changes: Dictionary = tl.get("changes", {})
		var frame_keys := changes.keys()
		frame_keys.sort_custom(func(a, b): return int(a) < int(b))
		# Track depths placed on frame 1 that are never removed or replaced.
		var persistent := {}
		var swapped := {}
		var frame_centers_x: Array[float] = []
		var max_end_y := -INF
		for fk in frame_keys:
			var pair: Array = changes[fk]
			var rem: Array = pair[0]
			var add: Array = pair[1]
			for d in rem:
				swapped[int(d)] = true
				persistent.erase(int(d))
			if int(fk) == 1:
				for item in add:
					var d := int(item.depth)
					var sym: Dictionary = stage.library.get(str(int(item.id)), {})
					if sym.has("rect"):
						var mat := Transform2D.IDENTITY
						var m: Array = item.get("matrix", [])
						if m.size() == 6:
							mat = Transform2D(Vector2(m[0], m[1]), Vector2(m[2], m[3]), Vector2(m[4], m[5]))
						persistent[d] = mat * stage.symbol_rect(sym)
			else:
				for item in add:
					var d := int(item.depth)
					swapped[d] = true
					persistent.erase(d)
			var frame_rect := Rect2()
			for item in add:
				var sym: Dictionary = stage.library.get(str(int(item.id)), {})
				if sym.has("rect"):
					var mat := Transform2D.IDENTITY
					var m: Array = item.get("matrix", [])
					if m.size() == 6:
						mat = Transform2D(Vector2(m[0], m[1]), Vector2(m[2], m[3]), Vector2(m[4], m[5]))
					var r: Rect2 = mat * stage.symbol_rect(sym)
					frame_rect = frame_rect.merge(r) if frame_rect.has_area() else r
			if frame_rect.has_area():
				frame_centers_x.append(frame_rect.get_center().x)
				max_end_y = maxf(max_end_y, frame_rect.end.y)
		var local_rect := Rect2()
		for r: Rect2 in persistent.values():
			local_rect = local_rect.merge(r) if local_rect.has_area() else r
		var local_foot := Vector2.ZERO
		if local_rect.has_area():
			local_foot = Vector2(local_rect.get_center().x, local_rect.end.y)
		elif not frame_centers_x.is_empty():
			var avg_x := 0.0
			for cx in frame_centers_x:
				avg_x += cx
			local_foot = Vector2(avg_x / float(frame_centers_x.size()), max_end_y)
		else:
			fixed_local_anchors[cache_key] = Vector2.INF
			return fallback
		fixed_local_anchors[cache_key] = local_foot
	var cached: Vector2 = fixed_local_anchors[cache_key]
	if not cached.is_finite():
		return fallback
	return transform_2d * cached


func show_pose(stage: Variant, clip: Variant, active: Dictionary, key: String, action: String,
		role: String, defeat := false) -> void:
	var alpha := actor_alpha(clip)
	if alpha <= .001:
		return
	var parent: Variant = clip.parent.get_ref()
	var base: Transform2D = stage.global_matrix(parent)
	var transform_2d: Transform2D = base*clip.local_transform()
	var bounds := painted_bounds(stage,clip,base)
	if not bounds.has_area():
		return
	key = preview_roles.get(role,key)
	var data: Dictionary = catalog.sprites.get(key,{})
	if data.is_empty() or atlas(key) == null:
		draw_fragment(stage,clip,active)
		return
	# Some actors (notably a long sword) have changing painted bounds. The
	# source's walking origin is exactly 33 stage pixels above rw/rw2.
	var foot := Vector2(bounds.get_center().x,bounds.end.y)
	var height := canonical_height(key,data.group)
	var moving := role.ends_with("_shw") and action == ""
	var enemy := role in ["ema_v","emb_v","emc_v"]
	var hero := role in ["qs_img","yh_img"]
	var chase: bool = data.group == "scout"
	var facing := ""
	if moving:
		foot = transform_2d.origin+Vector2(0,33)
		facing = DIRECTIONS[(maxi(1,clip.frame)-1)%4]
	elif chase:
		foot = transform_2d.origin+Vector2(0,12)
		var sprite: Variant = clip.named.get("gw_img")
		if sprite != null:
			facing = PURSUIT[(maxi(1,sprite.frame)-1)%4]
	elif hero or enemy:
		height = PARTY_HEIGHT.get(key,90.) if hero else BOSS_HEIGHT.get(key,102. if key in ["bear","tree"] else 78.)
		foot = transform_2d.origin+Vector2(0,40. if hero else 33.)
		# Stagger the flanks so large bosses clear the upper enemy and
		# the lower party plaques at the closest camera position.
		if role=="emb_v" and key in BOSS_HEIGHT:
			foot.x+=36.
		elif role=="emc_v":
			foot.x+=47. if key in BOSS_HEIGHT else 23.
	elif role == "boss_v":
		height = BOSS_HEIGHT.get(key,136.)
		if key == "dragon":
			foot.x = clampf(foot.x,125.,375.)
		if key == "zy":
			foot = transform_2d.origin+Vector2(-5,53)
	var stationary := not moving and not chase and not hero and not enemy and role != "boss_v"
	if stationary:
		# Animated fixed NPCs (e.g. sweeping broom, waving arm) shift their
		# painted bounding box across frames; anchor to their persistent body.
		foot = stable_fixed_foot(stage,clip,transform_2d,foot)
	if stage.part == "part2" and parent.id == 2587:
		# Qing Shuang is thrown to the ground, then gets back up. The source
		# rotates the same drawing about its origin during the fall.
		if key == "qs" and absf(transform_2d.x.y) > absf(transform_2d.x.x):
			action = "downed"
	# Allow edge-entering heroes within 24px past the 500x350 stage while culling
	# off-stage parked Flash clips (e.g. x=-122/-160, y=480) BEFORE framing.
	if not STAGE.grow_individual(24,24,24,height*.8).has_point(foot):
		if bounds.intersects(STAGE):
			culled[clip] = true
		return
	var actor: Puppet = pool.get(clip)
	# Companion depth swaps alternate between two display-list clips at the
	# same logical feet. Carry the stride and interpolation across the swap.
	if not actor and moving and key in Companion.TEAM:
		var other: Variant = stage.root.named.get(Companion.source_role(key)+("_shw" if role.ends_with("2_shw") else "2_shw"))
		if pool.has(other) and not active.has(other) and actor_alpha(other)<=.001:
			actor = pool[other]
			pool.erase(other)
			pool[clip] = actor
	if actor == null:
		actor = Puppet.new()
		add_child(actor)
		pool[clip] = actor
	if actor.key != key:
		actor.dress(key,atlas(key),data,int(catalog.padding),elevation,animations,env_tint)
	actor.role = role
	if moving or chase:
		action = facing if facing!="" else actor.direction
	elif action == "":
		action = DIRECTIONS[(maxi(1,clip.frame)-1)%4]
	var det := transform_2d.determinant()
	var flip := actor._flip if absf(det) < 0.0001 else det < 0.
	if stage.part=="part2" and clip.id==2457 and stage.root.frame in range(919,1186):
		flip = not flip
	var at := on_ground(foot)
	if stationary:
		at.y = fixed_floor(stage,foot)
	actor.place(at,unit*height,action,alpha,flip,defeat,moving or chase,stage.rate)
	var override: Array = offsets.get(role,[Vector3.ZERO,Color.WHITE,"",-1.,false])
	if stage.part == "part1" and clip.id == 1373 and not hero and not enemy:
		# DefineSprite_1373 spans 106 frames (~8.8s) of martial practice; cycle strikes & guard.
		var cycle := fposmod(float(clip.frame) / 28.0, 1.0)
		if cycle < 0.72:
			override = [Vector3.ZERO, Color.WHITE, "attack", cycle / 0.72, false]
		else:
			override = [Vector3.ZERO, Color.WHITE, "guard", (cycle - 0.72) / 0.28, false]
	actor.offset(override[0],override[1],override[2],override[3],override[4])
	active[clip] = true


func retained_strike(clip: Variant, role: String, active: Dictionary) -> bool:
	# The AS timeline swaps the actor for an empty clip during a dash.
	# Keep its last sole anchor while the director selects the animated cells.
	if pool.has(clip) and offsets.has(role) and offsets[role][2] in ["attack","cast"]:
		active[clip]=true
		return true
	return false


func fighter(stage: Variant, clip: Variant, active: Dictionary, rules: Dictionary, role: String) -> void:
	var n: int = clip.frame
	if role == "boss_v":
		show_pose(stage,clip,active,"zy",["idle","guard","attack"][clampi(n-1,0,2)],role)
	elif rules.enemies.has(role):
		var slots: Array = rules.enemies[role]
		if n < 1 or n > slots.size() or slots[n-1] == "":
			return
		var em: Variant = clip.named.get("em")
		var frame: int = em.frame if em != null else 1
		if frame >= 10:
			retained_strike(clip,role,active)
			return
		var pose := "attack" if frame == 3 else ("hit" if frame >= 2 else "idle")
		show_pose(stage,clip,active,slots[n-1],pose,role,frame >= 4)
	elif role in ["qs_img","yh_img"]:
		# Frame 30 is intentionally empty during a strike or when absent.
		if not HERO_POSES.has(n):
			if n==30:
				retained_strike(clip,role,active)
			return
		var key := "yh"
		if role == "qs_img":
			key = "qs2" if stage.part == "part2" and stage.root.fields.get("scen_e",1)==0 else "qs"
		elif stage.part == "part2":
			key = Companion.actor(stage)
			# The fourth traveller is Yao Hong in a different map costume.
			if key == "yx":
				key = "yh"
		var action: String = HERO_POSES[n]
		var won: int = stage.label_frame(0,"my_win")
		if stage.root.frame >= won and stage.root.frame < stage.label_frame(0,"war_end") and n <= 2:
			action = "victory"
		show_pose(stage,clip,active,key,action,role)
	elif role in ["qs_imga","qs_imgb","qs_imgc"] and n > 1:
		if retained_strike(stage.root.named.get("qs_img"),"qs_img",active):
			culled[clip]=true
			return
		var key := "qs2" if stage.part == "part2" and stage.root.fields.get("scen_e",1)==0 else "qs"
		show_pose(stage,clip,active,key,"attack","qs_img")


func project(stage: Variant, clip: Variant, active: Dictionary, rules: Dictionary, arena := false) -> void:
	var role := str(clip.instance.get("name",""))
	var id := str(clip.id)
	if role in ARENA or role in ["boss_v","qs_imga","qs_imgb","qs_imgc"]:
		fighter(stage,clip,active,rules,role)
	elif rules.scouts.has(role):
		var options: Array = rules.scouts[role]
		if clip.frame > 0 and clip.frame <= options.size():
			show_pose(stage,clip,active,options[clip.frame-1],"",role)
	elif rules.actors.has(id):
		var actor_key: String=rules.actors[id]
		if stage.part=="part2" and role in ["yh_shw","yh2_shw"]:
			actor_key="lj"
		# Flash enables a second, foreground copy when the follower passes
		# the leader. Keep just the persistent copy in the 3D presentation.
		if actor_key in Companion.TEAM and stage.root.fields.get("jiaose")==3:
			var slot := Companion.source_role(actor_key)
			var primary := slot+("_shw" if stage.part=="part1" else "2_shw")
			var twin: Variant = stage.root.named.get(primary)
			if role != primary and role in [slot+"_shw",slot+"2_shw"] \
					and twin != null and actor_alpha(twin)>.001 \
					and twin.local_transform().origin.is_equal_approx(clip.local_transform().origin):
				culled[clip]=true
				return
		show_pose(stage,clip,active,actor_key,"",role)
	elif rules.underlays.has(id):
		# A few costumes are split around a separate sword or spell layer.
		for other in clip.parent.get_ref().layers.values():
			if other.id == int(rules.underlays[id]) and actor_alpha(other) > .001:
				culled[clip] = true
				break
	elif rules.fixed.has(id):
		var pair: PackedStringArray = rules.fixed[id].split("/")
		if arena and pair[0] == "dragon":
			role = "boss_v"
		show_pose(stage,clip,active,pair[0],pair[1],role)
	elif rules.map_layers.has(id) or role in ["bj_d","bj_u"] or id in rules.groups:
		# Descend separately: 419 can contain two actors, 1118 also contains
		# furniture and a candle. 483 contains only a glowing sword.
		for child in clip.layers.values():
			project(stage,child,active,rules,arena)
	elif role.ends_with("_shw") or role.begins_with("rw_"):
		draw_fragment(stage,clip,active)


func finish(active: Dictionary, projected: Dictionary) -> void:
	for clip in pool.keys():
		if not active.has(clip):
			pool[clip].hide()
			pool[clip].queue_free()
			pool.erase(clip)
	for clip in fragments.keys():
		if not active.has(clip):
			retire(fragments[clip])
			fragments.erase(clip)
	projected.merge(active)
	projected.merge(culled)
	culled.clear()


func refresh(stage: Variant, projected: Dictionary, arena:=false) -> void:
	var active := {}
	var rules: Dictionary = catalog[stage.part]
	for clip in stage.root.layers.values():
		var role := str(clip.instance.get("name",""))
		if arena and role not in ARENA and role not in ["boss_v","qs_imga","qs_imgb","qs_imgc"] and clip.id not in [1251,1261]:
			continue
		project(stage,clip,active,rules,arena)
	finish(active,projected)


func clear_turtle() -> void:
	if turtle:
		turtle.hide()
		turtle.queue_free()
		turtle=null

func clear_actors() -> void:
	clear_turtle()
	clear_fighter_offsets()
	culled.clear()
	for actor: Puppet in pool.values():
		actor.hide()
		actor.queue_free()
	pool.clear()
	for slot in fragments.values():
		retire(slot)
	fragments.clear()
	fixed_local_anchors.clear()
	movie_root = null
	movie_tick = -1


func refresh_movie(stage: Variant) -> void:
	if movie_root == stage.root and movie_tick == stage.tick:
		return
	movie_root = stage.root
	movie_tick = stage.tick
	var shot := Blocking.Cues.at(stage.part,stage.root.frame)
	Blocking.play(self,stage,shot,Movie.movie_line_entry(stage))
