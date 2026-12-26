extends SceneTree
## Real artwork, real imported mesh. The reference point comes from the
## reviewed palm, never a nearest opaque pixel or a projected body rectangle.
const Figures = preload("res://view/figures.gd")
const Puppet = preload("res://view/sy_puppet_3d.gd")
const Director = preload("res://view/sy_battle_director.gd")
const HEIGHTS := [1.42, 2.95, 4.2]
const TURNS := [-.24, 0., .24]
# Measured at the wrap between pommel and guard. Keep independent of the
# renderer's JSON, otherwise a bad generator pivot cancels out in both terms.
const HILTS := {
	"qs_frost_sword":Vector2(11,32.5),
	"qs2_jade_sword":Vector2(11.5,32),
	"yh_phoenix_sword":Vector2(11.5,32),
	"lj_steel_sword":Vector2(11.5,32)
}
var checks := 0
var errors := 0
var poses := 0
var layered := 0
var unlayered := 0
var snapshots := 0
var worst := 0.
var marks := {}
var figures := Figures.new()
var director := Director.new()

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks+=1
	if not value:
		errors+=1
		if errors<12:
			printerr("WEAPON_CONTACT_FAIL ",label)

# Interpolate the UV inside a real triangle. Includes glTF quantization,
# physical mesh depth, quad center_offset and any atlas asymmetry.
static func point(mesh: Mesh, uv: Vector2) -> Vector3:
	var arrays := mesh.surface_get_arrays(0)
	var coords: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var e := coords[b]-coords[a]
		var f := coords[c]-coords[a]
		var d := uv-coords[a]
		var s := d.cross(f)/e.cross(f)
		var t := e.cross(d)/e.cross(f)
		if s>=-.0001 and t>=-.0001 and s+t<=1.0001:
			return vertices[a]*(1.-s-t)+vertices[b]*s+vertices[c]*t
	return Vector3.INF

static func vec(pair: Array) -> Vector2:
	return Vector2(pair[0],pair[1])

func echo_test(puppet: Puppet, palm_uv: Vector2, grip_uv: Vector2, label: String) -> void:
	director.shot = {"anchor":puppet.anchor}
	director._remember(puppet)
	director._echo(0,Vector3(.8,.3,-.5),.27)
	var ghost: MeshInstance3D=director._echoes[0]
	var sword: MeshInstance3D=ghost.get_meta("wecho")
	var hand := ghost.global_transform * point(ghost.mesh,palm_uv)
	var hilt := sword.global_transform * point(sword.mesh,grip_uv)
	check(ghost.visible and sword.visible and hand.distance_to(hilt)<.0001,label+" flat echo contact")
	check(ghost.material_override.albedo_color.a==sword.material_override.albedo_color.a,label+" echo fade")
	director._reset_offsets(false)
	check(not ghost.visible and not sword.visible,label+" hidden pair")
	snapshots+=1

func verify(puppet: Puppet, tag: String, i: int, progress: float) -> void:
	var label := "%s[%d]" % [tag,i]
	var row: Dictionary=figures.animations.info[tag]
	var cell: Dictionary=puppet._cell
	check(puppet.frame_index==i,label+" actual cel")
	if not marks.has(tag):
		check(not puppet.weapon_node.visible and not cell.has("weapon"),label+" no extra weapon")
		unlayered+=1
		return
	check(puppet.weapon_node.visible and cell.has("weapon"),label+" visible")
	var mark: Dictionary=marks[tag][i]
	var palm := vec(mark.hand_pivot_px)
	var uv: Vector2=palm/cell.texture.get_size()
	var palm3 := point(puppet.body.mesh,uv)
	var hilt: Vector2=HILTS[row.weapon_id]
	var weapon_uv: Vector2=hilt/cell.weapon.texture.get_size()
	var local_grip := point(puppet.weapon_node.mesh,weapon_uv)
	check(palm3.is_finite() and local_grip.is_finite(),label+" mesh triangles")
	check(cell.weapon.hand_pivot_px==palm and cell.grip_px==hilt,label+" reviewed landmarks")
	check(cell.weapon.angle_deg==mark.angle_deg and cell.weapon.z_order==mark.z_order,label+" choreography")
	for turn in TURNS:
		puppet.pivot_turn=turn
		puppet.paint.set_shader_parameter("pivot_turn",turn)
		puppet.offset(Vector3(.33,.12,-.27),Color.WHITE,puppet.pose,progress)
		var hand := puppet.body.global_transform * palm3.rotated(Vector3.UP,turn)
		var grip := puppet.weapon_node.global_transform * local_grip
		var source_error: float=hand.distance_to(grip)*cell.fit/puppet._height
		worst=maxf(worst,source_error)
		check(source_error < .15,label+" contact in source pixels "+str(source_error))
		poses+=1
	if row.phase=="attack":
		echo_test(puppet,uv,weapon_uv,label)
	layered+=1

func run() -> void:
	root.add_child(figures)
	figures.setup(null,.033,.516)
	director._actors=figures
	marks=JSON.parse_string(FileAccess.get_file_as_string("res://data/weapon_hand_overrides.json"))
	var bank := figures.animations
	var puppet := Puppet.new()
	figures.add_child(puppet)
	# Include every one-piece bow, hammer, sheathed blade, polearm, foe,
	# casting frame, scout and world pose. Reuse a single puppet across roles.
	var atlas_poses := 0
	var atlas_weapons := 0
	for key: String in figures.catalog.sprites:
		var entry: Dictionary=figures.catalog.sprites[key]
		puppet.dress(key,figures.atlas(key),entry,4,.54,bank)
		puppet.phase_seed=0.
		puppet.offset(Vector3.ZERO,Color.WHITE,"")
		for pose: String in entry.frames:
			var cell := bank.sprite(key,puppet.atlas,entry,pose,puppet.padding)
			var tag := key+"_"+pose
			check(cell.has("weapon")==marks.has(tag),tag+" static layer")
			if cell.has("weapon"):
				atlas_weapons+=1
				var matched := false
				var row: Dictionary=bank.info[tag]
				for i in int(row.frames):
					var sample := bank.sample(tag,(i+.25)/row.frames,(i+.25)/row.fps,0.,4,entry.fit)
					if sample.texture.get_image().get_data()==cell.texture.get_image().get_data():
						matched = sample.weapon==cell.weapon
						if matched:
							break
				check(matched,tag+" static key matches an identical animated cel")
			for flip in [false,true]:
				puppet.place(Vector3.ONE,1.98,pose,1.,flip,false)
				puppet._display(cell)
				check(puppet.weapon_node.visible==marks.has(tag),tag+" static reuse")
			atlas_poses+=1
		for tag: String in bank.info:
			if tag.get_basename().rsplit("_",true,1)[0]!=key:
				continue
			var row: Dictionary=bank.info[tag]
			var action := tag.get_slice("_",tag.get_slice_count("_")-1)
			for height in HEIGHTS:
				for flip in [false,true]:
					puppet.place(Vector3(1.1,.2,-.4),height,action,.84,flip,false)
					for i in int(row.frames):
						var progress: float=(i+.25)/row.frames
						puppet.clock=(i+.25)/row.fps
						puppet.offset(Vector3.ZERO,Color.WHITE,action,progress)
						verify(puppet,tag,i,progress)
	var weapon_echo: WeakRef = weakref(director._echoes[0].get_meta("wecho"))
	director.reset()
	await process_frame
	check(weapon_echo.get_ref()==null,"no orphan weapon after combat reset")
	figures.free()
	print("SY_WEAPON_CONTACT static=",atlas_poses," layered_static=",atlas_weapons,
			" layered_variants=",layered," nonlayered_variants=",unlayered,
			" contacts=",poses," echoes=",snapshots," max_source_px=",worst,
			" checks=",checks," errors=",errors)
	quit(1 if errors else 0)
