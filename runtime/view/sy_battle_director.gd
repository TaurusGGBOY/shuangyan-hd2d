extends RefCounted
## Owns only presentation state. Times are seconds, positions are in the preview's world.
const FLOOR = preload("res://view/shaders/sy_arena_floor.gdshader")
const SURFACE = preload("res://view/shaders/surface.gdshader")
const RIVER = preload("res://view/shaders/river.gdshader")
const WEATHER = preload("res://view/weather.gd")
const PALETTE := {
	"grove":"725a43", "courtyard":"63757a", "chamber":"975e3d",
	"mist":"748f88", "grotto":"526677", "frost":"427a9e",
	"bank":"734f38", "ember":"49383b", "forge":"64514a"
}
const UNIT := 11.6/350.
const RAY := Vector3(0,13.5,22.4)
const POST = preload("res://view/shaders/sy_hit.gdshader")
const FOES := ["ema_v","emb_v","emc_v"]
const ALLIES := ["qs_img","yh_img"]

var _set: Node3D
var _parts: Dictionary
var _style: String
var _materials := {}

static func ground_point(pixel: Vector2) -> Vector3:
	return Vector3(pixel.x-250.,0,(pixel.y-175.)/RAY.normalized().y)*UNIT

static func build_arena(decor_root: Node3D, parts: Dictionary, row: Dictionary) -> void:
	# Decor is cleared on every region transition. A named child also allows
	# older previews to delegate from battle.gd without building a second set.
	if decor_root.has_node("BattleStage"):
		return
	var builder := new()
	builder._set = Node3D.new()
	builder._set.name = "BattleStage"
	decor_root.add_child(builder._set)
	builder._parts = parts
	builder._style = row.get("style","courtyard")
	var has_weather := false
	for child in decor_root.get_children():
		if child.get_script() == WEATHER:
			has_weather = true
	if not has_weather:
		var weather := WEATHER.new()
		builder._set.add_child(weather)
		weather.scatter(builder._style)
	builder._build()

func _piece(id: String, x: float, z: float, size: float, yaw := 0., y := 0.) -> void:
	var mesh: Mesh = _parts.get(id)
	if not mesh:
		return
	if not _materials.has(id):
		var mat := ShaderMaterial.new()
		mat.shader = SURFACE
		mat.set_shader_parameter("foliage", id in ["Bamboo","Willow","Juniper","Tallow","BushCluster"])
		mat.set_shader_parameter("ember", id in ["PathLight","FireBrazier","Forge","WatersidePavilion","CourtyardHall"])
		mat.set_shader_parameter("dusk", .86 if _style in ["forge","chamber","ember","grotto"] else .35)
		var paint := mesh.surface_get_material(0) as StandardMaterial3D
		if paint and paint.albedo_texture and paint.normal_texture and paint.roughness_texture:
			mat.set_shader_parameter("textured", true)
			mat.set_shader_parameter("pigment", paint.albedo_texture)
			mat.set_shader_parameter("relief", paint.normal_texture)
			mat.set_shader_parameter("finish_map", paint.roughness_texture)
		_materials[id] = mat
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = _materials[id]
	item.position = Vector3(x,y,z)
	item.rotation.y = yaw
	item.scale = Vector3.ONE*size
	_set.add_child(item)

func _slab(size: Vector3, point: Vector3, color: String) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var node := MeshInstance3D.new()
	node.mesh = box
	node.position = point
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = .77
		_materials[color] = mat
	node.material_override = _materials[color]
	_set.add_child(node)
	return node

func _light(point: Vector3, color: String, energy: float, radius: float) -> void:
	var glow := OmniLight3D.new()
	glow.position = point
	glow.light_color = Color(color)
	glow.light_energy = energy
	glow.omni_range = radius
	_set.add_child(glow)

func _floor_material() -> ShaderMaterial:
	var wood := _style in ["chamber","bank"]
	var mat := ShaderMaterial.new()
	mat.shader = FLOOR
	mat.set_shader_parameter("stone", Color(PALETTE[_style]))
	mat.set_shader_parameter("wood", wood)
	mat.set_shader_parameter("dirt", _style == "grove")
	mat.set_shader_parameter("ice", _style == "frost")
	mat.set_shader_parameter("lava", _style == "ember")
	mat.set_shader_parameter("inlay", _style in ["courtyard","mist","chamber"])
	mat.set_shader_parameter("wet", _style in ["bank","frost","grotto","courtyard"])
	var mesh: Mesh = _parts.get("Gneiss")
	if mesh:
		var paint := mesh.surface_get_material(0) as StandardMaterial3D
		if paint and paint.albedo_texture and paint.normal_texture:
			mat.set_shader_parameter("paint", paint.albedo_texture)
			mat.set_shader_parameter("relief", paint.normal_texture)
			mat.set_shader_parameter("textured", true)
	return mat

func _deck() -> void:
	var raised := _style in ["bank","mist","courtyard","ember","frost"]
	var wood := _style in ["chamber","bank"]
	var bounds := Vector3(17.6,.65,18.3) if raised else Vector3(40.,.65,40.)
	var base := _slab(bounds,Vector3(-.65,-.325,1.65),"473939")
	base.material_override = _floor_material()
	if not raised:
		return
	var below := _slab(Vector3(55.,.3,55.),Vector3(0,-1.04,0),"535c5e")
	if _style == "bank":
		var water := ShaderMaterial.new()
		water.shader = RIVER
		water.set_shader_parameter("canal", false)
		water.set_shader_parameter("dusk", .64)
		below.material_override = water
	elif _style in ["mist","ember","frost"]:
		var abyss := ShaderMaterial.new()
		abyss.shader = FLOOR
		abyss.set_shader_parameter("clouds", _style != "ember")
		abyss.set_shader_parameter("lava", _style == "ember")
		abyss.set_shader_parameter("stone", Color("773326"))
		below.material_override = abyss
		below.position.y = -2.3
	else:
		var garden := _floor_material()
		garden.set_shader_parameter("inlay",false)
		garden.set_shader_parameter("dirt",true)
		garden.set_shader_parameter("stone",Color("32493e"))
		below.material_override = garden
		for side in [-1,1]:
			for i in 7:
				_piece("BushCluster",side*(11.8+.45*sin(i)),-9.+i*3.3,1.5,i*2.4,-.94)
			_piece("Juniper",side*13.,7.1,1.58,side*.73,-.95)
		for n in 3:
			_slab(Vector3(5.4,.24,.54),Vector3(-.65,-.13-.23*n,-7.73-.53*n),"68777b")
	for side in [-1,1]:
		var x: float = -.65+side*8.65
		_slab(Vector3(.28,.24,18.3),Vector3(x,-.04,1.65),"513830" if wood else "708588")
		if _style in ["bank","courtyard","mist"]:
			var rail := "7a3926" if wood else "859495"
			for n in 7:
				var pt := Vector3(x,.52,-7.1+2.9*n)
				_slab(Vector3(.23,1.05,.23),pt,rail)
				_slab(Vector3(.31,.13,.31),pt+Vector3.UP*.5,"c59754")
			for h in [.34,.81]:
				_slab(Vector3(.14,.13,17.4),Vector3(x,h,1.6),rail)

func _hall() -> void:
	for i in range(-4,5):
		_piece("PaperScreen",i*3.1,-7.9,1.12)
		var x := i*3.1-1.55
		_slab(Vector3(.42,4.8,.42),Vector3(x,2.4,-7.22),"762e22")
		for y in [.19,.43,2.38]:
			_slab(Vector3(.49,.14,.49),Vector3(x,y,-7.22),"c38a43")
	_slab(Vector3(29,.31,.7),Vector3(0,2.64,-7.33),"492725")
	for side in [-1,1]:
		for z in [-4.,1.,6.]:
			_piece("PaperScreen",side*9.55,z,1.58,-side*PI*.5)
			_slab(Vector3(.6,5.,.6),Vector3(side*9.25,2.5,z-2.35),"70261f")
		if _style == "forge":
			_piece("Forge",side*4.5,-6.1,1.45,-side*.4)
			_piece("Forge",side*8.5,4.,1.1,-side*.8)
			_piece("AnvilSwordRack",side*8.4,-1.8,.95,-side*PI*.5)
			_light(Vector3(side*4.5,1.1,-5.5),"ff6323",5.6,5.2)
		else:
			_piece("Bookshelf",side*8.55,-1.4,1.12,-side*PI*.5)
			_piece("Cabinet",side*8.5,3.6,1.18,-side*PI*.5)
			_piece("PathLight",side*2.8,-6.5,.83)
			_light(Vector3(side*2.8,1.5,-6.4),"ffb556",2.7,4.6)

func _build() -> void:
	_deck()
	match _style:
		"chamber","forge":
			_hall()
		"grove":
			for i in 17:
				_piece("Bamboo",i*1.5-12.,-9.6+1.3*sin(i*4.),1.14+.33*sin(i*7.),i*1.7)
			for i in 10:
				_piece("Gneiss",i*2.7-12.,-7.9,.48+.34*cos(i*1.7),i*.73,-.2)
			_piece("Juniper",4.3,-7.5,1.22,-.5)
			_piece("Footbridge",-1.,-8.6,1.16)
		"bank":
			_piece("WatersidePavilion",-3.,-11.5,1.19,.21,-.75)
			_piece("Footbridge",-1.9,-8.6,1.06,.15,-.36)
			_piece("Willow",6.3,-9.5,1.3,.7,-.84)
		"courtyard":
			_piece("CourtyardHall",-.65,-11.5,1.14,0.,-.82)
			for side in [-1,1]:
				_piece("Tallow",side*6.3,-9.7,1.05,.65*side,-.8)
				_piece("Juniper",side*9.,-8.6,.89,-side*.45,-.86)
		"mist":
			for i in 9:
				_piece("Gneiss",i*3.-12.,-12.6+sin(i)*2.,1.52+.54*sin(i*5.),i*1.24,-2.4)
			_piece("WatersidePavilion",4.8,-11.,.86,-.54,-1.38)
			_piece("Juniper",-6.1,-8.4,1.06,.29,-.88)
		"grotto","frost","ember":
			var rim := "SnowShelf" if _style == "frost" else "Gneiss"
			var gem := "Cinnabar" if _style == "ember" else "FrostCluster"
			for i in 12:
				_piece(rim,i*2.4-13.,-9.4+1.2*sin(i*1.7),1.9+sin(i*5.)*.72,i*2.,-1.1)
			for i in 5:
				_piece(gem,i*4.3-8.5,-7.35,1.+.4*sin(i*4.),i*.87,-.24)
			for side in [-1,1]:
				_light(Vector3(side*4.,1.,-6.5),"ff4816" if _style == "ember" else "49cbff",4.,5.)
	if _style in ["mist","bank","courtyard","grove"]:
		for side in [-1,1]:
			var x: float = side*3.2
			_piece("PathLight",x,-7.,.69,side*.22)
			_light(Vector3(x,1.2,-6.8),"ffb74e",1.9,3.7)
			if _style in ["bank","mist","courtyard"]:
				var color := "794329" if _style == "bank" else "849695"
				for j in 4:
					var pt := Vector3(side*(2.9+j*1.64),.35,-7.34)
					_slab(Vector3(.22,.74,.22),pt,color)
					_slab(Vector3(.31,.14,.31),pt+Vector3.UP*.38,"bd925b")
				_slab(Vector3(5.1,.11,.16),Vector3(side*5.34,.56,-7.34),color)
	var wings := {"grove":"Bamboo","courtyard":"Tallow","bank":"Willow","mist":"Juniper",
		"frost":"SnowShelf","ember":"Cinnabar","grotto":"FrostCluster"}
	for side in [-1,1]:
		if wings.has(_style):
			for i in 5:
				var z := -5.+i*3.71
				var x: float = side*(10.95+.45*cos(i*3.))
				_piece("SnowShelf" if _style == "frost" else "Gneiss",x,z,1.25,i*1.84,-.49)
				_piece(wings[_style],x,z+.52,1.04+.28*sin(i*4.),-side*.59+i,-.18)
		for z in [-5.9,6.1]:
			var x: float = side*8.23
			var fire := _style in ["ember","forge"] and _parts.has("FireBrazier")
			_piece("FireBrazier" if fire else "PathLight",x,z,.84,side*.45)
			_light(Vector3(x,1.45,z+.15),"ffab51",3.35,4.25)

var _post: MeshInstance3D
var _original_post: Material
var _battle_post: ShaderMaterial

func focus_lens(lens: Camera3D) -> void:
	if is_instance_valid(_post):
		return
	for child in lens.get_children():
		if child is MeshInstance3D and child.material_override is ShaderMaterial:
			var shader: Shader = child.material_override.shader
			if shader and shader.resource_path.ends_with("/focus.gdshader"):
				_post = child
				_original_post = child.material_override
				_battle_post = ShaderMaterial.new()
				_battle_post.shader = POST
				_battle_post.render_priority = 80
				_battle_post.set_shader_parameter("lightweight",OS.has_feature("web"))
				_post.material_override = _battle_post
				break

func restore_lens() -> void:
	if is_instance_valid(_post) and _post.material_override == _battle_post:
		_post.material_override = _original_post
	_post = null
	_original_post = null
	_battle_post = null

# The front half of an action can occupy the same root frame for many ticks.
# Choose a move only in execution frames, never while navigating the menu.
const WINDUP := {
	"part1": {574:"qs",575:"qs",694:"qs",695:"qs",696:"qs",751:"qs",752:"qs",753:"qs",761:"emb",762:"emb",763:"emb",588:"qs",595:"yh",596:"yh",605:"yh",608:"yh",
		615:"ema",616:"ema",625:"emb",626:"emb",635:"emc",636:"emc"},
	"part2": {394:"qs",395:"qs",405:"qs",408:"qs",415:"yh",416:"yh",417:"yh",
		426:"yh",429:"yh",436:"ema",437:"ema",446:"emb",447:"emb",456:"emc",457:"emc"}
}
const SWORDS := {1:"slash_frost_basic",2:"banyue_crescent",3:"huanying_barrage",
	4:"chongtian_pillar",5:"tianzhu_judgement",11:"ningshuang_crystal",12:"bingjing_barrier"}
const SUPPORT := {11:"tiliao_emerald",12:"lingshen_lotus",21:"tiliao_emerald",
	22:"lingshen_lotus",23:"tiliao_emerald"}
const ITEMS := {21:"止血草",22:"还灵丹",23:"天浴符"}
const SPECIAL := ["chongtian_pillar","tianzhu_judgement","huofu_inferno","fengfu_tempest"]
# Measured from the wind-up to the HP write at the native AS frame rate.
# Only used to choreograph anticipation. A real write always wins.
const LEAD_TICKS := {"slash_frost_basic":18,"banyue_crescent":24,"huanying_barrage":22,
	"chongtian_pillar":38,"tianzhu_judgement":46,"slash_flame_basic":29,
	"huofu_inferno":27,"fengfu_tempest":27,"ningshuang_crystal":12,"bingjing_barrier":12,
	"tiliao_emerald":19,"lingshen_lotus":19}
# Native ticks to the HP write for enemy slot numbers 2..14. The middle
# slot's #2 in the lower episode is the vine, not the wolf.
const FOE_LEAD := [0,0,13,12,18,13,13,14,13,13,12,12,13,30,28]
const CONTACT_HOLD := .095
const RECOVER := .39
const FX = preload("res://view/arena_fx.gd")
var shot := {}
var _window := ""
var _clock := 0.
var _contact := -10.
var _strength := 0.
var _moves := {}
var _rage := {}
var rage_actor := ""
var rage_progress := 1.
var _casts: Array[Node3D] = []
var _charge: Node3D
var _echoes: Array[MeshInstance3D] = []
var _saved_pose := {}
var _actors: Node3D
var enabled := true
var native_hud := false
var duel_view := false

static func action(stage: Variant, actor: String) -> Dictionary:
	var f: Dictionary = stage.root.fields
	var act := int(f.get(actor+"_act",1))
	var obj := int(f.get(actor+"_obj",1))
	var enemy := actor.begins_with("em") or actor=="boss"
	var effect := "enemy_demon_claw"
	var support := not enemy and act>=11
	var boss: bool = enemy and stage.part=="part2" and int(f.get(actor+"_n",0))==13
	var powered: bool = not enemy and stage.number(f.get(actor+"_pow_fn"))>0
	if not enemy:
		if actor=="qs" and SWORDS.has(act):
			effect = SWORDS[act]
		elif SUPPORT.has(act):
			effect = SUPPORT[act]
		elif actor=="yh":
			# Button 2045 writes act=1 in part 2, also the basic attack
			# number in part 1. Button 2049 writes act=2 for wind.
			if stage.part=="part1":
				effect = "slash_flame_basic"
			else:
				effect = "huofu_inferno" if act==1 else "fengfu_tempest"
		else:
			effect = "slash_frost_basic"
	var duel: bool = stage.part=="part1" and stage.root.frame in range(688,772)
	var wide: bool = (obj==4 or boss) and not duel
	var roles := ALLIES if enemy or support else FOES
	var target: String = roles[clampi(obj-1,0,roles.size()-1)]
	var cutin := ""
	if duel:
		target = "qs_img" if enemy else "boss_v"
	if boss or (enemy and duel):
		cutin = "boss"
	elif powered or effect in SPECIAL:
		cutin = actor
		if actor=="qs" and stage.part=="part2" and int(f.get("scen_e",1))==0:
			cutin = "qs2"
	var title: String = ITEMS.get(act,"") if not enemy else ""
	if title.is_empty():
		title = FX.spec(effect).get("name","")
	return {"effect":effect, "title":title, "item":not enemy and ITEMS.has(act), "wide":wide, "powered":powered, "cutin":cutin,
		"role":"boss_v" if (duel and enemy) or actor=="boss" else actor+("_v" if enemy else "_img"),"target":target, "support":support,
		"melee":enemy or not wide and effect in ["slash_frost_basic","slash_flame_basic","banyue_crescent","chongtian_pillar","enemy_demon_claw"]}

static func center_for(stage: Variant, role: String) -> Vector2:
	var clip: Variant = stage.root.named.get(role)
	if clip==null and role=="boss_v":
		for node in stage.root.layers.values():
			if node.id in [1251,1261]:
				clip=node
				break
	if clip == null:
		return Vector2(250,175)
	var origin: Vector2 = stage.global_matrix(clip).origin
	var box := preload("res://view/figures.gd").painted_bounds(stage,clip,stage.global_matrix(clip.parent.get_ref()))
	if box.has_area() and Rect2(0,0,500,350).has_point(box.get_center()):
		return box.get_center()
	return origin

static func lead_ticks(stage: Variant, move: Dictionary) -> int:
	var flags: Dictionary = stage.root.fields
	if move.role=="boss_v":
		return 24 if float(flags.get("boss_lif",130))>90. else 34
	if move.role in FOES:
		var n := int(flags.get(move.role.left(3)+"_n",2))
		if stage.part=="part2" and move.role=="emb_v" and n==2:
			return 15
		return FOE_LEAD[n] if n>=2 and n<FOE_LEAD.size() else 13
	if stage.part=="part1" and stage.root.frame in [751,752,753]:
		return 19
	return LEAD_TICKS.get(move.effect,19)


func _fighter(role: String) -> Variant:
	if is_instance_valid(_actors):
		for puppet in _actors.get("pool").values():
			if puppet.role==role:
				return puppet
	return null


func begin(stage: Variant, move: Dictionary) -> void:
	shot = move.duplicate()
	shot.age = 0.
	shot.hit = -1.
	shot.enemy = shot.role in FOES or shot.role=="boss_v"
	shot.lead = float(lead_ticks(stage,shot))/stage.rate
	shot.launch = maxf(0.,shot.lead-.36)
	shot.start = ground_point(center_for(stage,shot.role))
	shot.end = ground_point(center_for(stage,shot.target))
	if shot.wide:
		shot.end = Vector3(-4.8,0,0) if shot.role in ALLIES else Vector3(2.9,0,0)
	# Use sole-to-sole displacement. A tall boss's painted centre can be
	# several units behind the target even with the same projected feet.
	var giver: Variant = _fighter(shot.role)
	var receiver: Variant = _fighter(shot.target)
	var delta: Vector3 = shot.end-shot.start
	if giver:
		shot.anchor = giver.anchor
		if receiver:
			delta = receiver.anchor-giver.anchor
	# Meet along the blade axis. Scaling a diagonal travel vector by a
	# fixed distance used to put the fighter's head inside a tall target.
	var reach := 2.7
	if giver and receiver:
		reach=clampf(giver.body.transform.basis.y.length()*.58+receiver.body.transform.basis.y.length()*.22,2.15,4.6)
	if shot.role=="boss_v":
		reach+=.88  # The halberd extends past the front foot.
	shot.travel = delta-Vector3(clampf(delta.x,-reach,reach),0.,clampf(delta.z,-.52,.52))
	_saved_pose.clear()

func _cast(root: Node3D, effect: String, center: Vector2) -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.position = ground_point(center)+RAY.normalized()*1.15
	fx.play(effect)
	_casts.append(fx)

func update(stage: Variant, arena: Node3D, fighters: Node3D, hits: Array, dt: float) -> void:
	duel_view=stage.part=="part1" and stage.root.frame in range(688,772)
	_actors = fighters
	_clock += dt
	rage_progress=minf(1.,rage_progress+dt/.74)
	var actor: String = WINDUP[stage.part].get(stage.root.frame,"")
	if actor != _window:
		_window = actor
		if actor != "":
			var move := action(stage,actor)
			begin(stage,move)
			# HP spells launch on their actual AS write. Other casts have
			# no HP observer (buffs, MP, etc.) and need a separate player.
			if shot.support and shot.effect!="tiliao_emerald":
				_cast(arena,shot.effect,center_for(stage,shot.target))
	for hero in ["qs","yh"]:
		var rage: bool = stage.number(stage.root.fields.get(hero+"_pow_fn"))>0
		if rage and not _rage.get(hero,false):
			_cast(arena,"rage_burst_aura",center_for(stage,hero+"_img"))
			rage_actor=action(stage,hero).cutin
			rage_progress=0.
		_rage[hero] = rage
	for i in range(_casts.size()-1,-1,-1):
		var fx := _casts[i]
		if not is_instance_valid(fx) or not fx.advance(dt):
			_casts.remove_at(i)
	var arrived := false
	for hit in hits:
		if hit.presented:
			continue
		hit.presented = true
		if shot.is_empty() or shot.role!=hit.move.role or shot.hit>=0. and shot.hit_tick!=hit.tick:
			begin(stage,hit.move)
			# A seek can skip the entire wind-up. Catch up in four short
			# beats without delaying the source damage or duplicating FX.
			shot.late = shot.enemy
		# The timeline can swap a clip for an empty cell on contact.
		# Project the retained fighter's chest instead of the empty bounds.
		var victim: Variant = _fighter(hit.role)
		if victim:
			var feet: Vector3 = victim.anchor
			var half_height: float = victim.body.transform.basis.y.length()*.42
			hit.center = Vector2(feet.x,feet.z*RAY.normalized().y-half_height)/UNIT+Vector2(250,175)
		arrived = true
		shot.hit = 0.
		shot.hit_tick = hit.tick
		if not hit.heal:
			_contact = _clock
			_strength = 1.3 if hit.powered else 1.
	if not shot.is_empty():
		shot.age += dt
		if shot.hit>=0.:
			if not arrived:
				shot.hit += dt
		elif actor=="":
			# Miss / evasion / full HP: recover without inventing a hit.
			shot.hit = 0.
			shot.hit_tick = stage.tick
		if shot.hit>=0. and shot.enemy and not shot.has("reactions"):
			shot.reactions = {}
			var flags: Dictionary = stage.root.fields
			for target in ALLIES if shot.wide else [shot.target]:
				var hero: String = target.left(2)
				if stage.number(flags.get(hero+"_sb_fn"))>0:
					shot.reactions[target] = "dodge"
				elif stage.number(flags.get(hero+"_gd_fn"))>0:
					shot.reactions[target] = "guard"
					for hit in hits:
						if hit.role==target and hit.tick==shot.hit_tick:
							hit.guarded=true
							hit.center.x+=21. if duel_view else -21.
		if shot.hit>.62:
			shot.clear()
	_pose(hits)
	if is_instance_valid(_charge):
		_charge.visible = false
	if not shot.is_empty() and not shot.enemy and shot.lead>0. and shot.hit<0.:
		var until: float = shot.launch+.1 if shot.melee else shot.lead
		if shot.age<until:
			if not is_instance_valid(_charge):
				_charge = FX.new()
				arena.add_child(_charge)
			_charge.visible = true
			_charge.position = shot.get("anchor",shot.start+Vector3(0,0,2.57))
			_charge.call("charge",shot.effect,shot.age,shot.age/until)
	if _battle_post:
		_battle_post.set_shader_parameter("pulse",maxf(0.,1.-(_clock-_contact)/.095)*_strength)

func compute_camera(seconds: float, base_focus: Vector3, base_size: float) -> Dictionary:
	var elapsed := _clock-_contact
	var t := seconds-minf(maxf(elapsed,0.),.055)
	var orbit := .027*sin(.42*t)
	var focus := base_focus+Vector3(-.24,0,-.44)
	var zoom := 1.047+.005*sin(t*.93)
	# Keep the near enemy clear of the party plaques in the bottom left.
	if duel_view:
		focus+=Vector3(.1,0,1.65)
		zoom+=.045
	elif native_hud:
		orbit -= .178
		focus += Vector3(-2.55,0,.36)
		zoom += .038
	var blend := 0.
	if not shot.is_empty():
		blend = smoothstep(0.,.35,shot.age)*(1.-smoothstep(.06,.59,shot.hit))
	# Leave the lower quarter to the two command rows while waiting for input.
	# Return to the impact composition only when an attack is in progress.
	if native_hud and not duel_view:
		zoom += .055*(1.-blend)
		focus.z += 1.55*(1.-blend)
	if not shot.is_empty():
		var meet: Vector3 = shot.end if shot.melee else shot.start.lerp(shot.end,.62)
		if shot.lead>0. and shot.hit<0.:
			meet = shot.start.lerp(meet,smoothstep(0.,shot.launch+.22,shot.age))
		if shot.wide:
			zoom += .063*blend
			focus.x -= .45*blend
		else:
			zoom -= (.055 if shot.melee else .040)*blend
			var weight := .105 if native_hud else .19
			focus += Vector3(meet.x*weight,0,clampf(meet.z*.23,-1.3,1.3))*blend
		if shot.enemy and not duel_view:
			focus.z -= 1.55*blend
		orbit += signf(shot.travel.x)*.045*blend
	if enabled and elapsed<.22:
		var damp := exp(-16.*elapsed)*_strength
		focus += Vector3(.082*cos(elapsed*96.),.059*sin(elapsed*137.),0)*damp
		zoom -= .021*damp
	return {"position":focus+RAY.rotated(Vector3.UP,orbit),"focus":focus,"size":base_size*zoom}

# Sample after the director applies this frame. All cells have local 0..1
# UVs. The mesh transform includes the current strike's individual heel pivot.
func _remember(slot: Variant) -> void:
	if not slot:
		return
	var pose: Transform3D = slot.body.transform
	pose.origin += shot.anchor
	var wpose := Transform3D.IDENTITY
	var wtex: Texture2D = null
	var wcenter := Vector3.ZERO
	var wsize := Vector2.ONE
	var wfront := true
	if slot.weapon_node and slot.weapon_node.visible and slot.weapon_node.mesh is QuadMesh:
		wpose = slot.weapon_node.transform
		# The echo uses a flat QuadMesh, so project its fist in that same
		# flat frame. Copying a sculpted depth offset creates parallax.
		var uv: Vector2 = slot._cell.weapon.hand_pivot_px / slot._cell.texture.get_size()
		wpose.origin = pose * Vector3(uv.x-.5,.5-uv.y,0.)
		var wmat := slot.weapon_node.material_override as ShaderMaterial
		wtex = wmat.get_shader_parameter("actor") if wmat else null
		wcenter = (slot.weapon_node.mesh as QuadMesh).center_offset
		wsize = (slot.weapon_node.mesh as QuadMesh).size
		wfront = wmat != null and wmat.render_priority >= 83
	_saved_pose = {"texture":slot.paint.get_shader_parameter("actor"),"transform":pose,
		"wtex":wtex,"wtransform":wpose,"wcenter":wcenter,"wsize":wsize,"wfront":wfront}


func _echo(i: int, offset: Vector3, alpha: float) -> void:
	if _saved_pose.is_empty() or alpha<=0.:
		return
	while _echoes.size()<=i:
		var echo := MeshInstance3D.new()
		echo.visible = false
		echo.mesh = QuadMesh.new()
		echo.mesh.size = Vector2.ONE
		echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ink := StandardMaterial3D.new()
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.render_priority = 83
		echo.material_override = ink
		_actors.add_child(echo)
		var wecho := MeshInstance3D.new()
		wecho.visible = false
		wecho.mesh = QuadMesh.new()
		wecho.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wink := StandardMaterial3D.new()
		wink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		wink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wink.cull_mode = BaseMaterial3D.CULL_DISABLED
		wink.render_priority = 83
		wecho.material_override = wink
		_actors.add_child(wecho)
		echo.set_meta("wecho", wecho)
		_echoes.append(echo)
	var ghost := _echoes[i]
	ghost.visible = true
	ghost.transform = _saved_pose.transform
	ghost.position += offset
	ghost.material_override.albedo_texture = _saved_pose.texture
	ghost.material_override.albedo_color = Color(Color.WHITE if i==0 else Color("85dbff"),alpha)
	var wecho: MeshInstance3D = ghost.get_meta("wecho", null)
	if is_instance_valid(wecho):
		if _saved_pose.wtex != null:
			wecho.visible = true
			wecho.transform = _saved_pose.wtransform
			wecho.position += offset
			var wq := wecho.mesh as QuadMesh
			wq.size = _saved_pose.wsize
			wq.center_offset = _saved_pose.wcenter
			wecho.material_override.albedo_texture = _saved_pose.wtex
			wecho.material_override.albedo_color = Color(Color.WHITE if i==0 else Color("85dbff"),alpha)
			wecho.material_override.render_priority = 84 if _saved_pose.wfront else 80
		else:
			wecho.visible = false


func _reset_offsets(release := true) -> void:
	if release and is_instance_valid(_actors) and not _moves.is_empty():
		_actors.call("clear_fighter_offsets")
	_moves.clear()
	for echo in _echoes:
		if is_instance_valid(echo):
			echo.visible = false
			var wecho: MeshInstance3D = echo.get_meta("wecho", null)
			if is_instance_valid(wecho):
				wecho.visible = false


func _move(role: String, offset: Vector3, pose: String, progress: float, flash := 0., contact := false) -> void:
	_moves[role] = offset
	var tint := Color(1.+flash*.025,1.+flash*.016,1.+flash*.008)
	_actors.call("set_fighter_offset",role,offset,tint,pose,progress,contact)


static func attack_frame(enemy: bool, age: float, launch: float, hit: float) -> int:
	if hit>=0.:
		if enemy:
			return 2 if hit<CONTACT_HOLD else 3
		return 5 if hit<CONTACT_HOLD else (6 if hit<CONTACT_HOLD+1./22. else 7)
	if enemy:
		return 0 if age<launch else 1
	# Hold anticipation through a long AS wind-up. Run the actual swing at
	# 22 fps and reserve one cel of tolerance for the discrete HP tick.
	return clampi(5+floori((age-launch-.36)*22.),0,4)


static func cast_frame(age: float, lead: float, hit: float) -> int:
	return 7 if hit>=0. else clampi(7+floori((age-lead)*12.),0,6)


func _strike(origin: Vector3) -> void:
	var hit: float = shot.hit
	var rush: float = shot.age-shot.launch
	var launch: float = shot.launch
	var age: float = shot.age
	if shot.get("late",false):
		launch = .05
		rush = age-launch
		hit = -1. if age<.11 else age-.11
	var duration := .06 if shot.get("late",false) else .36
	var wind := 1. if hit>=0. else smoothstep(0.,duration,rush)
	var back := smoothstep(CONTACT_HOLD,RECOVER,hit)
	var fraction := wind*(1.-back)
	var offset: Vector3 = shot.travel*fraction+Vector3.UP*sin(fraction*PI)*.35
	if hit<0.:
		offset -= shot.travel.normalized()*.26*smoothstep(-.45,0.,rush)*(1.-wind)
	var frame := attack_frame(shot.enemy,age,launch,hit)
	var progress := (frame+.5)/(4. if shot.enemy else 8.)
	_move(shot.role,origin+offset,"attack",progress,0.,hit>=0. and hit<CONTACT_HOLD)
	var slot: Variant = _fighter(shot.role)
	_remember(slot)
	if not slot:
		_echo(0,offset,1.)
	for i in range(1,4):
		var tail := smoothstep(0.,duration,rush-i*.034)*(1.-smoothstep(CONTACT_HOLD,RECOVER,hit-i*.034))
		var opacity := minf(.34,absf(tail-fraction)*2.)*(1.-i*.21)*(1.-back)
		_echo(i,shot.travel*tail+Vector3.UP*.35*sin(PI*tail),opacity)


func _pose(hits: Array) -> void:
	var previous := _moves.keys()
	_reset_offsets(false)
	if not shot.is_empty() and shot.hit<RECOVER+(.11 if shot.get("late",false) else 0.):
		var slot: Variant = _fighter(shot.role)
		var origin := Vector3.ZERO
		if slot:
			if not shot.has("anchor"):
				shot.anchor = slot.anchor
			origin = shot.anchor-slot.anchor
		if shot.melee:
			_strike(origin)
		elif shot.get("item",false):
			_move(shot.role,origin,"item",clampf(shot.age/shot.lead,0.,1.))
		else:
			var lift := .095*sin(PI*minf(1.,shot.age/shot.lead))
			var frame := cast_frame(shot.age,shot.lead,shot.hit)
			_move(shot.role,origin+Vector3.UP*lift,"cast",(frame+.5)/8.)
		if shot.hit<0.:
			# Nested attack clips may set the victim pose well before the HP
			# write. Avoid playing that reaction twice or flashing prematurely.
			var targets: Array = (ALLIES if shot.enemy else FOES) if shot.wide else [shot.target]
			for role in targets:
				var victim: Variant = _fighter(role)
				if victim and victim.base_pose in ["hit","guard","dodge"] and role!=shot.role:
					_move(role,Vector3.ZERO,"idle",0.)
		elif shot.hit<.30:
			for role in shot.get("reactions",{}):
				_move(role,Vector3.ZERO,shot.reactions[role],shot.hit/.30)
	for hit in hits:
		if hit.heal or hit.age>=.235 or _moves.has(hit.role):
			continue
		var sign_x := 1. if hit.role in ALLIES else -1.
		var recoil := (1.-smoothstep(.052,.235,hit.age))*sign_x
		_move(hit.role,Vector3(.22*recoil,.065*absf(recoil),0),"hit",hit.age/.235,1.-smoothstep(.03,.103,hit.age))
	for role in previous:
		if not _moves.has(role):
			_actors.call("set_fighter_offset",role,Vector3.ZERO,Color.WHITE,"")


func reset() -> void:
	_reset_offsets()
	if is_instance_valid(_charge):
		_charge.queue_free()
	_charge = null
	for fx in _casts+_echoes:
		if is_instance_valid(fx):
			if fx.has_meta("wecho"):
				var wecho: Variant = fx.get_meta("wecho")
				if is_instance_valid(wecho):
					wecho.queue_free()
			fx.queue_free()
	_casts.clear()
	_echoes.clear()
	_saved_pose.clear()
	_rage.clear()
	rage_actor=""
	rage_progress=1.
	_actors = null
	_window = ""
	_contact = -10.
	_clock = 0.
	shot.clear()
	restore_lens()
