extends Node3D
## One visual instance. All coordinates in this node are presentation only.
const Anim = preload("res://view/sy_char_anim.gd")
const Actor = preload("res://view/shaders/actor.gdshader")
const Outline = preload("res://view/shaders/outline.gdshader")
const Contact = preload("res://view/shaders/contact.gdshader")
const ALIASES := {
	"jizhong":"hit", "gedang":"guard", "shanbi":"dodge", "over":"downed",
	"use_item":"item", "item_act":"item", "slash":"attack", "hurt":"hit",
	"block":"guard", "spell":"cast", "dead":"downed", "win":"victory"
}
const BEARINGS := ["down","left","up","right"]
const TELEPORT := 1.4
const WALK_GRACE := .065
const STRIDE_LENGTH := 2.85
const MAX_WALK_CYCLES_PER_SEC := 1.35
const WEAPON_GAP := .025
const SCOUT_TURN_DWELL := .25
const SCOUT_TURN_DEADZONE := .15
# Maximum Z of sy_cast_relief.glb and the identical fallback in actor.gdshader.
const RELIEF_DEPTH := .052

var body := MeshInstance3D.new()
var front_props: Array[ShaderMaterial] = []
var weapon_node := MeshInstance3D.new()
var _weapon_paint: ShaderMaterial
var _grip_cross: MeshInstance3D
var shade := MeshInstance3D.new()
var paint := ShaderMaterial.new()
var outline := ShaderMaterial.new()
var contact := ShaderMaterial.new()
var animations: Anim
var atlas: Texture2D
var role := ""
var key := ""
var pose := ""
var frame_index := 0
var direction := "down"
var stride := 0.
var walk_grace := 0.
var pivot_turn := 0.
var base_pose := ""
var entry: Dictionary
var padding: int
var anchor := Vector3.ZERO
var target_anchor := Vector3.INF
var visual_anchor := Vector3.ZERO
var fading := false
var opacity := 1.0
var age := 0.0
var flash := Color.WHITE
var shift := Vector3.ZERO
var override_pose := ""
var progress := -1.
var on_contact := false
var phase_seed := 0.
var clock := 0.
var _walking := false
var _start := Vector3.ZERO
var _fraction := 1.
var _starting := false
var _stopping := false
var _turn_goal := 0.
var _rate := 12.
var _angle := 0.
var _height := 1.
var _flip := false
var _lift := 0.
var _cell := {}
var _dirty := true
var _facing_dwell := 1.0
var _pending_facing := ""
var _pending_count := 0


func _init() -> void:
	paint.shader = Actor
	paint.render_priority = 82
	outline.shader = Outline
	outline.render_priority = 81
	paint.next_pass = outline
	body.material_override = paint
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(body)
	weapon_node.name = "Weapon"
	weapon_node.visible = false
	weapon_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(weapon_node)
	contact.shader = Contact
	shade.mesh = PlaneMesh.new()
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.material_override = contact
	shade.position.y = .012
	add_child(shade)


func dress(id: String, texture: Texture2D, data: Dictionary, pad: int, angle: float,
		bank: Anim = null, env_tint := Vector3.ONE) -> void:
	key = id
	entry = data
	atlas = texture
	padding = int(data.get("padding",pad))
	_angle = angle
	_clear_weapon()
	_cell = {}
	animations = bank if bank else Anim.new()
	body.mesh = animations.carrier
	paint.set_shader_parameter("sculpted",true)
	paint.set_shader_parameter("bend_quad",body.mesh is QuadMesh)
	paint.set_shader_parameter("env_tint",env_tint)
	var rim := Vector3(.32,.21,.095)
	if key.begins_with("qs"):
		rim = Vector3(.12,.28,.39)
	elif key == "yh":
		rim = Vector3(.41,.13,.054)
	paint.set_shader_parameter("edge_light",rim)
	contact.set_shader_parameter("alert",entry.group == "scout")
	phase_seed = fposmod(get_index()*.257,1.)
	target_anchor = Vector3.INF
	pose = ""
	_dirty = true


func snap(point: Vector3) -> void:
	_start = point
	target_anchor = point
	visual_anchor = point
	_fraction = 1.
	stride = 0.
	walk_grace = 0.
	pivot_turn = 0.
	_turn_goal = 0.
	_lift = 0.
	shade.scale = Vector3.ONE
	paint.set_shader_parameter("pivot_turn",0.)
	_facing_dwell = 0.0
	_pending_facing = ""
	_pending_count = 0


func aim(point: Vector3, facing: String, rate: float) -> void:
	_rate = rate
	var snapped := not target_anchor.is_finite() or target_anchor.distance_to(point)>=TELEPORT
	if snapped:
		snap(point)
		if facing in BEARINGS:
			direction = facing
	elif facing in BEARINGS and facing!=direction:
		var delta_idx := posmod(BEARINGS.find(facing)-BEARINGS.find(direction),4)
		var is_reversal := delta_idx == 2
		var is_scout: bool = entry.get("group","") == "scout"
		var step_dist := target_anchor.distance_to(point)
		# Prevent autonomous scouts from rapidly flipping L/R when aligned
		# near the player (the source's gw_con steps +/-3px across dx=0).
		if is_scout and is_reversal and step_dist < SCOUT_TURN_DEADZONE:
			if _pending_facing == facing:
				_pending_count += 1
			else:
				_pending_facing = facing
				_pending_count = 1
			if _facing_dwell < SCOUT_TURN_DWELL or _pending_count < 3:
				facing = direction
		if facing != direction:
			var turn := angle_difference(BEARINGS.find(direction)*PI*.5,BEARINGS.find(facing)*PI*.5)
			_turn_goal = signf(turn)*.26
			direction = facing
			_facing_dwell = 0.0
			_pending_facing = ""
			_pending_count = 0
	else:
		_pending_facing = ""
		_pending_count = 0
	_stopping = point==target_anchor and visual_anchor!=point
	_start = visual_anchor if _stopping else target_anchor
	target_anchor = point
	_starting = walk_grace<=0.
	_fraction = 0.


func walk_pose() -> String:
	if walk_grace<=0.:
		return direction
	var cycle: Array = entry.get("walk_cycles",{}).get(direction,[])
	if cycle.size()==6:
		return cycle[posmod(floori(stride*6.),6)]
	return direction + ["_1","","_2",""][posmod(floori(stride*4.),4)]


func travel(delta: float, tick_fraction: float, scroll: Vector3) -> void:
	# The source can step at 12 or 13 Hz. Interpolate the last two samples
	# without extrapolating through a collision. Offline captures supply dt.
	_fraction = tick_fraction if tick_fraction>=0. else minf(1.,_fraction+delta*_rate)
	var t := _fraction
	if _stopping:
		t = 1.-pow(1.-minf(1.,t*2.5),2.)
	elif _starting:
		t = t*t*(2.-t)
	var previous := visual_anchor
	visual_anchor = _start.lerp(target_anchor,t)
	var step := visual_anchor-previous-scroll
	var distance := Vector2(step.x,step.z*sin(_angle)).length()
	if distance>.00001 and distance<TELEPORT:
		var stride_step := minf(distance/STRIDE_LENGTH,maxf(0.,delta)*MAX_WALK_CYCLES_PER_SEC)
		stride = fposmod(stride+stride_step,1.)
		walk_grace = WALK_GRACE
	else:
		walk_grace = maxf(0.,walk_grace-delta)
	pivot_turn = lerpf(pivot_turn,_turn_goal,1.-exp(-delta*40.))
	_turn_goal *= exp(-delta*17.)
	paint.set_shader_parameter("pivot_turn",pivot_turn)
	var weight := sin(stride*TAU)
	var lift := weight*weight*smoothstep(0.,WALK_GRACE,walk_grace)
	_lift = .006 * lift
	shade.scale = Vector3(1.-.06*lift,1.,1.-.06*lift)
	base_pose = walk_pose()


func place(point: Vector3, height: float, action: String, alpha: float, flip: bool, defeated: bool,
		walking := false, rate := 12.) -> void:
	anchor = point
	opacity = alpha
	_walking = walking
	if walking:
		aim(point,action,rate)
	else:
		snap(point)
	_dirty = _dirty or _height!=height or _flip!=flip
	_height = height
	_flip = flip
	var width := height * (.70 if entry.group in ["scout","enemy"] else (.54 if height < 1.5 else .47))
	shade.mesh.size = Vector2(width,width*.65)
	if defeated!=fading:
		age = 0.
	fading = defeated
	base_pose = walk_pose() if walking else action
	apply_pose()


func offset(world_offset: Vector3, tint: Color, action: String, at := -1., lock_contact := false) -> void:
	shift = world_offset
	flash = tint
	override_pose = ALIASES.get(action,action)
	progress = at
	on_contact = lock_contact
	apply_pose()


func _clear_weapon() -> void:
	weapon_node.visible = false
	if _weapon_paint:
		_weapon_paint.set_shader_parameter("actor",null)
	if _grip_cross:
		_grip_cross.visible = false


func _bind_grip(cell: Dictionary) -> void:
	# Use the very same relief surface and transient turn as the character
	# shader. A flat card offset along local Z drifts under an orbiting lens.
	var size: Vector2 = cell.texture.get_size()
	var uv: Vector2 = cell.weapon.hand_pivot_px / size
	var x := uv.x-.5
	var foot := smoothstep(0.,.13,(size.y*(1.-uv.y)-cell.pad)/cell.fit)
	var depth := RELIEF_DEPTH*(1.-4.*x*x)*4.*uv.y*(1.-uv.y)*foot
	var surface := Vector3(x,.5-uv.y,depth).rotated(Vector3.UP,pivot_turn*foot)
	weapon_node.position = body.transform*surface
	var thickness := body.transform.basis.z.length()
	var front: bool = cell.weapon.z_order=="in_front"
	var bias := WEAPON_GAP + thickness*((RELIEF_DEPTH-surface.z) if front else surface.z)
	# Move only in view depth. Keep the central wrap behind the fingers but
	# leave the pommel and guard visible on opposite sides of the hand.
	var grip: Vector2 = cell.grip_px
	var radius := minf(4.,3.6/cell.weapon_scale) if front else 0.
	_weapon_paint.set_shader_parameter("grasp",Vector4(grip.x,grip.y,radius,bias if front else -bias))


func _display_weapon(cell: Dictionary, axes: Basis, unit: float, mirror: float) -> void:
	if not cell.has("weapon"):
		_clear_weapon()
		return
	if not _weapon_paint:
		# The same nearest, alpha-scissored shader, without the body's relief.
		_weapon_paint = ShaderMaterial.new()
		_weapon_paint.shader = Actor
		weapon_node.material_override = _weapon_paint
		weapon_node.mesh = QuadMesh.new()
	var weapon: Dictionary = cell.weapon
	var front: bool = weapon.z_order=="in_front"
	# Screen +Y points down. Reflect the entire rotated image (including
	# its off-centre grip) in X, then apply the same pitch as the body.
	var rotation_z := Basis(Vector3.BACK,-deg_to_rad(weapon.angle_deg)*mirror)
	var pixel: float = unit*cell.weapon_scale
	var up := -1. if cell.get("weapon_reflected",false) else 1.
	var basis_weapon := axes*rotation_z*Basis.from_scale(Vector3(mirror,up,1.)*pixel)
	weapon_node.basis = basis_weapon
	_bind_grip(cell)
	var quad := weapon_node.mesh as QuadMesh
	quad.size = weapon.texture.get_size()
	var center: Vector2 = quad.size*.5-cell.grip_px
	quad.center_offset = Vector3(center.x,-center.y,0.)
	_weapon_paint.render_priority = 83 if front else 80
	_weapon_paint.set_shader_parameter("actor",weapon.texture)
	_weapon_paint.set_shader_parameter("env_tint",paint.get_shader_parameter("env_tint"))
	_weapon_paint.set_shader_parameter("edge_light",paint.get_shader_parameter("edge_light"))
	weapon_node.visible = weapon.visible


func _debug_grip() -> void:
	# F10 -> 剧情与资产直览 -> 挂点. Figures.screen is the SourceView.
	var screen: Variant = get_parent().get("screen") if get_parent() else null
	var inspector: Variant = screen.get("debug_layer") if screen else null
	var enabled: bool = inspector!=null and inspector.visible and inspector.assets!=null \
			and inspector.assets.cross.button_pressed
	if enabled and not _grip_cross:
		var lines := ImmediateMesh.new()
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.no_depth_test = true
		ink.albedo_color = Color("ffca58")
		ink.render_priority = 84
		lines.surface_begin(Mesh.PRIMITIVE_LINES,ink)
		for axis in [Vector3.RIGHT,Vector3.UP]:
			lines.surface_add_vertex(-axis)
			lines.surface_add_vertex(axis)
		lines.surface_end()
		_grip_cross = MeshInstance3D.new()
		_grip_cross.mesh = lines
		_grip_cross.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_grip_cross)
	if _grip_cross:
		_grip_cross.visible = enabled
		_grip_cross.position = weapon_node.position
		_grip_cross.rotation.x = -_angle
		_grip_cross.scale = Vector3.ONE*_height*.045


func _display(cell: Dictionary) -> void:
	if _dirty or _cell.get("texture")!=cell.texture or not is_equal_approx(float(_cell.get("fit",0.)),float(cell.fit)):
		_cell = cell
		var size: Vector2 = cell.texture.get_size()
		var unit: float = _height/cell.fit
		var mirror := -1. if _flip else 1.
		var axes := Basis(Vector3.RIGHT,-_angle)
		var center := Vector3((size.x*.5-cell.pivot)*mirror,size.y*.5-cell.pad,0.)
		body.transform = Transform3D(axes*Basis.from_scale(Vector3(size.x*mirror,size.y,size.y)*unit),
				axes*center*unit)
		paint.set_shader_parameter("actor",cell.texture)
		outline.set_shader_parameter("actor",cell.texture)
		paint.set_shader_parameter("relief_map",cell.relief)
		paint.set_shader_parameter("sole_fit",Vector2(cell.pad,cell.fit)/size.y)
		_display_weapon(cell,axes,unit,mirror)
		_dirty = false
	elif weapon_node.visible:
		# A turn continues while the same animation cell is held.
		_bind_grip(cell)


func apply_pose() -> void:
	if entry.is_empty():
		return
	position = visual_anchor+shift+Vector3.UP*_lift
	shade.position.y = .012-_lift
	var next := override_pose if override_pose!="" else base_pose
	if pose!=next:
		pose = next
		age = 0.
	var cell := {}
	var id := key+"_"+pose
	if pose in Anim.PHASES and animations.info.has(id):
		var row: Dictionary = animations.info[id]
		var at := progress if progress>=0. else age*float(row.get("fps",10))/maxf(1.,float(row.frames))
		cell = animations.sample(id,at,clock,phase_seed,padding,entry.fit,on_contact)
		if not cell.is_empty():
			frame_index = cell.index
	if cell.is_empty():
		if role=="yh_img" and key in ["hh","wj"] and not entry.frames.has(next):
			# These two companions only have their own walk and story sheets.
			# Keep the action for timing and flashes, but face the enemy with the
			# same actor instead of selecting frame zero (looking downstage).
			match next:
				"attack": next = "left_3" if progress>=0. and progress<.5 else "point"
				"cast": next = "point" if progress>=.8 else "pray"
				"guard", "victory": next = "pray"
				"item": next = "point"
				"hit": next = "bow"
				"dodge", "downed": next = "kneel"
				_: next = "left"
		if not entry.frames.has(next):
			next = "hit" if next=="downed" and entry.frames.has("hit") else base_pose
		if not entry.frames.has(next):
			next = str(entry.frames.keys()[0])
		frame_index = int(entry.frames[next][0])
		cell = animations.sprite(key,atlas,entry,next,padding)
	_display(cell)
	var alpha := opacity*(1.-clampf(age/.38,0.,1.) if fading else 1.)
	var hit := maxf(0.,1.-age*6.) if pose=="hit" else 0.
	paint.set_shader_parameter("tint",flash)
	paint.set_shader_parameter("opacity",alpha)
	paint.set_shader_parameter("hit",hit)
	if cell.has("weapon"):
		_weapon_paint.set_shader_parameter("tint",flash)
		_weapon_paint.set_shader_parameter("opacity",alpha)
		_weapon_paint.set_shader_parameter("hit",hit)
		_debug_grip()
	outline.set_shader_parameter("opacity",alpha)
	contact.set_shader_parameter("opacity",alpha)


func advance(delta: float, tick_fraction := -1., scroll := Vector3.ZERO) -> void:
	clock += delta
	age += delta
	_facing_dwell += delta
	if _walking:
		travel(delta,tick_fraction,scroll)
	apply_pose()
