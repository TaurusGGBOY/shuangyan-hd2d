extends SceneTree
## No imports or writes. Exercise normal slicing and the weapon cache with
## in-memory colour swatches, the shipped hero pivots and the real Blender track.
const Anim = preload("res://view/sy_char_anim.gd")
const Puppet = preload("res://view/sy_puppet_3d.gd")
const Figures = preload("res://view/figures.gd")
const Modifier = preload("res://view/sy_debug_modifier.gd")
const PITCH := .54
const HEIGHT := 2.75
const WEAPON := "qs_frost_sword"
var checks := 0
var errors := 0
var heroes: Dictionary
var tracks: Dictionary


class Swatches extends Anim:
	var available := false
	var reads := 0

	func _image(path: String) -> Image:
		if "/relief/" in path:
			return null
		if path.ends_with("/weapons/qs_frost_sword.png"):
			reads += 1
			if available:
				var tile := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
				tile.fill(Color.CORNFLOWER_BLUE)
				return tile
		elif "/anim/" in path:
			var row: Dictionary = info[path.get_file().get_basename()]
			var sheet := Image.create_empty(int(row.cols*row.cell_w),int(row.rows*row.cell_h),
					false,Image.FORMAT_RGBA8)
			sheet.fill(Color.WHITE)
			return sheet
		return super._image(path)


class Screen extends Control:
	var debug_layer: CanvasLayer


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ",label)


func fixture() -> Swatches:
	var bank := Swatches.new("/tmp/codextmp/sy-v4/weapon-layer-"+str(OS.get_process_id()))
	bank.info = heroes.anims.duplicate(true)
	bank._weapons = {}
	return bank


func fallback() -> void:
	var plain := fixture()
	var missing := fixture()
	var row: Dictionary = missing.info.qs_attack
	row.layered_weapon = true
	row.weapon_id = WEAPON
	plain.info.qs_attack.layered_weapon = false
	plain.info.qs_attack.weapon_id = WEAPON
	plain.available = true
	var actor := Puppet.new()
	root.add_child(actor)
	actor.dress("qs",null,heroes.sprites.qs,4,PITCH,plain)
	actor.place(Vector3.ZERO,HEIGHT,"attack",1.,true,false)
	var baseline := actor.body.transform
	check(plain.reads==0 and not actor._cell.has("weapon"),"opt-in only")
	actor.dress("qs",null,heroes.sprites.qs,4,PITCH,missing)
	actor.place(Vector3.ZERO,HEIGHT,"attack",1.,true,false)
	check(actor.body.transform==baseline and not actor.weapon_node.visible,"missing PNG keeps pose")
	check(actor.weapon_node.mesh==null and missing.reads==1,"cache miss without allocating mesh")
	for i in 8:
		var at := i/8.
		var original := plain.sample("qs_attack",at,0.,0.,4,168.)
		var cell := missing.sample("qs_attack",at,0.,0.,4,168.)
		check(cell.keys()==original.keys() and not cell.has("weapon"),"unchanged cell keys")
		for field in ["pivot","pad","fit","index"]:
			check(cell[field]==original[field],"unchanged "+field)
		for field in ["texture","relief"]:
			check(cell[field].get_image().get_data()==original[field].get_image().get_data(),
					"unchanged pixels "+field)
	actor.free()


func overrides() -> void:
	var bank := fixture()
	bank.available = true
	bank._weapons[WEAPON] = {"grip_px":[14,30.5]}
	# As in the boss shard, use a four-frame 384x288 attack. Authored
	# overrides stay in cell pixels, only the template gets rescaled.
	bank.info.large_attack = {"file":"large_attack.png","cols":2,"rows":2,
			"cell_w":384,"cell_h":288,"frames":4,"weapon_id":WEAPON,"layered_weapon":true,
			"frame_meta":[{"layered_weapon":false},{"weapon_id":null},{},
					{"hand_pivot_px":[77,120],"angle_deg":90,"visible":false}]}
	for i in 4:
		var cell := bank.sample("large_attack",i/4.,0.,0.,4,248.)
		if i<2:
			check(not cell.has("weapon"),"frame opt-out or missing id")
		elif i==2:
			var hand: Array = tracks.attack[5].hand_pivot_px
			check(cell.weapon.hand_pivot_px.is_equal_approx(Vector2(hand[0],hand[1])*1.5)
					and cell.weapon_scale==1.5,"large rig contact")
		else:
			check(cell.weapon.hand_pivot_px==Vector2(77,120) and cell.weapon.angle_deg==90.
					and not cell.weapon.visible,"native frame override")
	var image := Image.create_empty(256,192,false,Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var atlas := ImageTexture.create_from_image(image)
	var walk: Dictionary = heroes.sprites.qs.duplicate(true)
	walk.layered_weapon = true
	walk.weapon_id = WEAPON
	for pose in ["left_3","right_3","pray"]:
		walk.frames[pose] = [0,128]
	var left: Dictionary = bank.sprite("walk",atlas,walk,"left_3",4).weapon
	var right: Dictionary = bank.sprite("walk",atlas,walk,"right_3",4).weapon
	check(is_equal_approx(left.hand_pivot_px.x,tracks.walk_left[2].hand_pivot_px[0])
			and is_equal_approx(right.hand_pivot_px.x,256.-left.hand_pivot_px.x),"walk cycle order")
	check(not right.visible and is_equal_approx(right.angle_deg,180.-left.angle_deg),"baked right walk")
	var story: Dictionary = bank.sprite("walk",atlas,walk,"pray",4).weapon
	check(not story.visible and story.hand_pivot_px==Vector2(114,92),"story beats")
	var data := {"group":"party","columns":1,"size":[256,192],"fit":168,"weapon_id":WEAPON,
			"frames":{"point":[0,132,{"layered_weapon":true,"hand_pivot_px":[144,104],
					"angle_deg":0,"z_order":"behind_body"}]}}
	bank._tracks = {}
	var actor := Puppet.new()
	root.add_child(actor)
	actor.dress("large",atlas,data,4,PITCH,bank)
	actor.place(Vector3.ZERO,HEIGHT,"point",1.,false,false)
	var node := actor.weapon_node
	check(node.visible and node.material_override.render_priority==80,"atlas metadata without tracks")
	var center: Vector3 = node.mesh.center_offset
	check(center==Vector3(18,-1.5,0),"non-default grip from weapon manifest")
	var grip := Basis(Vector3.RIGHT,PITCH)*node.position
	var depth := .052*(1.-pow(2.*144./256.-1.,2))*4.*104./192.*(1.-104./192.)
	check(grip.distance_to(Vector3(12,84,192.*depth)*HEIGHT/168.)<.00001,"atlas grip")
	actor.free()


func verify_frame(actor: Puppet, row: Dictionary, i: int, point: Dictionary, flip: bool, base_fit := 168.) -> void:
	var label := "%s[%d] flip=%s "%[row.phase,i,flip]
	var node := actor.weapon_node
	var paint := node.material_override as ShaderMaterial
	var weapon: Dictionary = actor._cell.weapon
	check(actor.frame_index==i and weapon.size()==5,label+"sample")
	check(node.visible==point.visible and weapon.visible==point.visible,label+"visibility")
	check(paint.shader==actor.paint.shader and paint.get_shader_parameter("actor")==weapon.texture,
			label+"shared shader, independent texture")
	check(weapon.z_order==point.z_order and is_equal_approx(weapon.angle_deg,point.angle_deg),
			label+"track metadata")
	var front: bool = point.z_order=="in_front"
	var local := Basis(Vector3.RIGHT,PITCH)*node.transform.basis
	var hand := Vector2(point.hand_pivot_px[0],point.hand_pivot_px[1])
	check(weapon.hand_pivot_px.is_equal_approx(hand),label+"raw grip")
	# Derive the expected anchor from the rendered body UV, independently of
	# the weapon's pivot arithmetic. Changing pivots, pad or fit must not drift.
	var uv := Vector3(hand.x/row.cell_w-.5,.5-hand.y/row.cell_h,0.)
	var wanted := actor.body.transform*uv
	var delta := Basis(Vector3.RIGHT,PITCH)*(node.position-wanted)
	var depth := .052*(1.-4.*uv.x*uv.x)*(1.-4.*uv.y*uv.y)*actor.body.basis.z.length()
	check(delta.distance_to(Vector3(0.,0.,depth))<.00001,label+"grip on palm relief")
	check(paint.render_priority==(83 if front else 80) and actor.paint.render_priority==82,
			label+"priority")
	var quad := node.mesh as QuadMesh
	var grip := Vector2(8,32)
	var vertices: PackedVector3Array = quad.get_mesh_arrays()[Mesh.ARRAY_VERTEX]
	var center := (vertices[0]+vertices[1]+vertices[2]+vertices[3])*.25
	var grip_on_quad := center+Vector3(grip.x-quad.size.x*.5,quad.size.y*.5-grip.y,0.)
	check(quad.size==Vector2(64,64) and Vector2(grip_on_quad.x,grip_on_quad.y).is_zero_approx(),
			label+"quad origin at grip")
	var cell_fit: float = float(actor._cell.fit)
	var grasp: Vector4 = paint.get_shader_parameter("grasp")
	var depth_with_bias := (delta+local*grip_on_quad).z+grasp.w
	check(depth_with_bias>(.052*row.cell_h*HEIGHT/cell_fit) if front
			else depth_with_bias<0.,label+"clears body relief in view depth")
	check(Vector2(grasp.x,grasp.y)==grip and (grasp.z>0.)==front,label+"finger mask")
	var tip := Vector2(point.tip_px[0],point.tip_px[1])-hand
	var ray := Vector3(-tip.x if flip else tip.x,-tip.y,0.)
	check((local.x.normalized()-ray.normalized()).length()<.00001,label+"projected blade")
	check(local.z.normalized().is_equal_approx(Vector3.BACK) and
			is_equal_approx(local.y.length(),HEIGHT/base_fit),label+"pitch and constant weapon pixel size")
	check((local.determinant()<0.)==flip,label+"texture reflection")
	for field in ["opacity","tint","hit","env_tint","edge_light"]:
		check(paint.get_shader_parameter(field)==actor.paint.get_shader_parameter(field),
				label+"sync "+field)


func layered() -> Array:
	var figures := Figures.new()
	root.add_child(figures)
	var screen := Screen.new()
	figures.add_child(screen)
	figures.screen = screen
	var inspector := Modifier.new()
	screen.add_child(inspector)
	screen.debug_layer = inspector
	inspector.assets = Modifier.Assets.new()
	inspector.add_child(inspector.assets)
	inspector.assets.cross = Button.new()
	inspector.assets.cross.toggle_mode = true
	inspector.assets.add_child(inspector.assets.cross)
	var bank := fixture()
	figures.animations = bank
	bank.available = true
	bank.info.probe_guard = bank.info.qs_guard.duplicate(true)
	bank.info.probe_guard.layered_weapon = false
	# The real attack and idle are all in front. Repeat the same samples
	# with alternating depth and visibility, without editing the input JSON.
	for phase in ["attack","idle","hit","cast"]:
		var row: Dictionary = bank.info["qs_"+phase]
		row.erase("frame_meta")
		row.fit = 159.
		row.padding = 7
		row.weapon_id = WEAPON
		row.layered_weapon = true
		var custom: Dictionary = row.duplicate(true)
		custom.layered_weapon = false
		custom.frame_meta = []
		for i in int(row.frames):
			custom.frame_meta.append({"layered_weapon":true,"visible":i%3!=2,
					"z_order":"behind_body" if i%2==0 else "in_front"})
		bank.info["probe_"+phase] = custom
	bank.info.qs_guard = bank.info.probe_guard
	var actor := Puppet.new()
	figures.add_child(actor)
	for id in ["qs","probe"]:
		actor.dress(id,null,heroes.sprites.qs,4,PITCH,bank,Figures.TINT.cold)
		actor.phase_seed = 0.
		for phase in ["attack","idle"]:
			var row: Dictionary = bank.info[id+"_"+phase]
			for flip in [false,true]:
				actor.place(Vector3(1,2,3),HEIGHT,phase,.78,flip,false)
				for i in int(row.frames):
					actor.clock = (i+.25)/row.fps
					actor.offset(Vector3(.1,.2,.3),Color(1.4,.7,.5,.91),phase,(i+.25)/row.frames)
					var point: Dictionary = tracks[phase][i].duplicate()
					if id=="probe":
						point.merge(row.frame_meta[i],true)
					verify_frame(actor,row,i,point,flip)
		actor.offset(Vector3.ZERO,Color.WHITE,"attack",0.,true)
		check(actor.frame_index==5 and actor.weapon_node.visible==(id=="qs"),"contact lock")
		inspector.assets.cross.button_pressed = true
		actor.apply_pose()
		check(actor._grip_cross.visible and actor._grip_cross.position==actor.weapon_node.position,
				"F10 live grip")
		inspector.assets.cross.button_pressed = false
		actor.apply_pose()
		check(not actor._grip_cross.visible,"disable F10 grip without changing frame")
		actor.offset(Vector3.ZERO,Color.WHITE,"hit",0.)
		actor.place(Vector3.ZERO,HEIGHT,"hit",.8,false,true)
		actor.advance(.05)
		var mat := actor.weapon_node.material_override as ShaderMaterial
		check(is_equal_approx(mat.get_shader_parameter("hit"),.7) and
				is_equal_approx(mat.get_shader_parameter("opacity"),.8*(1.-.05/.38)),"hit and fade")
		actor.offset(Vector3.ZERO,Color.WHITE,"cast",0.)
		if id=="qs":
			check(not actor.weapon_node.visible,"cast hides weapon")
		actor.offset(Vector3.ZERO,Color.WHITE,"guard",0.)
		check(not actor.weapon_node.visible and mat.get_shader_parameter("actor")==null,
				"pooled actor clears previous layer")
	check(bank.reads==1,"one shared weapon texture per Figures")
	actor.offset(Vector3.ZERO,Color.WHITE,"attack",.3)
	var refs := []
	for obj in [bank,actor,actor.weapon_node,actor.weapon_node.mesh,actor.weapon_node.material_override,
			actor._cell.weapon.texture,actor._grip_cross.mesh,actor._grip_cross.mesh.surface_get_material(0)]:
		refs.append(weakref(obj))
	figures.free()
	return refs


func fit_calibration() -> void:
	var bank := fixture()
	bank.available = true
	var base_fit := float(heroes.sprites.qs.fit)
	bank.info.fit_attack = {"file":"fit_attack.png","cols":4,"rows":2,"cell_w":256,"cell_h":192,
			"frames":8,"fps":10,"phase":"attack","fit":150.,"fits":[168.,140.,126.,154.,160.,134.4,150.,172.],
			"weapon_id":WEAPON,"layered_weapon":true,
			"frame_meta":[{},{},{},{"fit":144.},{},{},{},{}]}
	bank.info.qs_attack = bank.info.fit_attack
	var actor := Puppet.new()
	root.add_child(actor)
	actor.dress("qs",null,heroes.sprites.qs,4,PITCH,bank)
	actor.place(Vector3.ZERO,HEIGHT,"attack",1.,false,false)
	var expected_fits := [168.,140.,126.,144.,160.,134.4,150.,172.]
	for i in 8:
		actor.offset(Vector3.ZERO,Color.WHITE,"attack",(i+.25)/8.)
		var f: float = expected_fits[i]
		check(is_equal_approx(float(actor._cell.fit),f),"per-frame fit precedence "+str(i))
		check(is_equal_approx(actor.body.transform.basis.y.length(),192.*HEIGHT/f),"body scales by base/cell fit "+str(i))
		var local := Basis(Vector3.RIGHT,PITCH)*actor.weapon_node.transform.basis
		check(is_equal_approx(local.y.length(),HEIGHT/base_fit),"weapon world scale invariant across fits "+str(i))
	actor.free()


func run() -> void:
	heroes = JSON.parse_string(FileAccess.get_file_as_string("res://data/char_shards/a1_heroes.json"))
	tracks = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapon_track.json")).human_35
	fallback()
	overrides()
	fit_calibration()
	var refs := layered()
	await process_frame
	await process_frame
	for ref in refs:
		check(ref.get_ref()==null,"Figures released layer resources")
	print("SY_WEAPON_LAYER checks=",checks," errors=",errors)
	quit(1 if errors else 0)


func _initialize() -> void:
	run.call_deferred()
