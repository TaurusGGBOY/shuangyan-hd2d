extends Node3D
## pose() is driven by the preview's pool for HP writes. Casts without life
## changes use the same player via play/advance. Neither path steps the VM.
const FLASH = preload("res://view/shaders/sy_radiance.gdshader")
const SIGIL = preload("res://view/shaders/sy_glint.gdshader")
const COUNT := 24
static var _catalog := {}
static var _textures := {}
var _sheet := ShaderMaterial.new()
var _ring := ShaderMaterial.new()
var _board := MeshInstance3D.new()
var _ground := MeshInstance3D.new()
var _sparks := MultiMeshInstance3D.new()
var _light := OmniLight3D.new()
var _current := ""
var _color := Color.WHITE
var _cast := {}

static func spec(key: String) -> Dictionary:
	if _catalog.is_empty():
		_catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_vfx.json"))
	return _catalog.effects[key]

func _ready() -> void:
	_sheet.shader = FLASH
	_sheet.render_priority = 85
	_board.mesh = QuadMesh.new()
	_board.material_override = _sheet
	_ring.shader = SIGIL
	_ring.render_priority = 82
	_ground.mesh = PlaneMesh.new()
	_ground.material_override = _ring
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = COUNT
	batch.custom_aabb = AABB(Vector3(-4,-3,-4),Vector3(8,7,8))
	_sparks.multimesh = batch
	var gleam := StandardMaterial3D.new()
	gleam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gleam.vertex_color_use_as_albedo = true
	gleam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gleam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gleam.render_priority = 86
	gleam.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sparks.material_override = gleam
	for node in [_board,_ground,_sparks]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	add_child(_light)

func _select(key: String) -> void:
	if key == _current:
		return
	_current = key
	var row := spec(key)
	if not _textures.has(key):
		_textures[key] = load(row.path)
	_sheet.set_shader_parameter("atlas",_textures[key])
	_sheet.set_shader_parameter("grid",Vector2(_catalog.columns,_catalog.rows))
	var is_pillar := key == "chongtian_pillar" or key == "tianzhu_judgement"
	_sheet.set_shader_parameter("black_floor",0.04)
	_sheet.set_shader_parameter("edge_feather",0.10)
	_sheet.set_shader_parameter("edge_feather_top",0.24 if is_pillar else 0.10)
	_board.mesh.size = Vector2.ONE*float(row.width)
	_color = Color(row.light)
	_ring.set_shader_parameter("ink",_color)
	_light.light_color = _color
	_light.omni_range = row.width*1.18

func play(key: String) -> void:
	_cast = {"effect":key,"age":0.,"powered":false,"heal":true}
	pose(_cast)

func advance(dt: float) -> bool:
	_cast.age += dt
	if _cast.age>=.54:
		queue_free()
		return false
	pose(_cast)
	return true

func charge(key: String, age: float, t: float) -> void:
	# Cast from the heels. Converging sparks anticipate the AS contact
	# without displaying the strike or any damage before the real hit.
	_select(key)
	_board.visible = false
	var intensity := smoothstep(0.,.23,t)*(1.-smoothstep(.81,1.,t))
	_ground.position = Vector3.UP*.03
	_ground.scale = Vector3.ONE*(1.12+.69*sin(t*PI))
	_ring.set_shader_parameter("spin",-age*1.37)
	_ring.set_shader_parameter("strength",intensity*.66)
	_light.position = Vector3.UP*.94
	_light.light_energy = intensity*(1.25+.58*t)
	for i in COUNT:
		var a := i*2.39996+age*1.25
		var phase := fposmod(age*.83+i*.618,1.)
		var r := .27+(1.-phase)*1.35
		var point := Vector3(cos(a)*r,.18+phase*1.95,sin(a)*r)
		var basis := Basis(Vector3.RIGHT,-.54)*Basis.from_scale(Vector3(.04,.086,.04))
		_sparks.multimesh.set_instance_transform(i,Transform3D(basis,point))
		_sparks.multimesh.set_instance_color(i,Color(_color.lightened(.34),intensity*sin(PI*phase)))

func pose(hit: Dictionary) -> void:
	_select(hit.effect)
	_board.visible = true
	var age: float = hit.age
	var t := clampf(age/.54,0.,1.)
	# Hold the peak two ticks of the display, without freezing AS.
	var frame := floorf(t*8.)
	if not hit.heal:
		frame = floorf(3.*age/.115) if age<.115 else 3.+floorf(maxf(0.,age-.175)*5./.365)
	# The sword lands at the bottom quarter of the sheet. Keep the point
	# planted at the victim while the lightning extends above the silhouette.
	if _current=="tianzhu_judgement":
		_board.scale=Vector3.ONE*1.60
		_board.position.y=1.34
		if age>=.077 and age<.175:
			frame=2.
	elif _current.begins_with("slash_"):
		_board.scale=Vector3.ONE*1.42
		_board.position.y=0.
		if age>=.077 and age<.175:
			frame=2.
	else:
		_board.scale=Vector3.ONE
		_board.position.y=0.
	var guarded: bool = hit.get("guarded",false)
	var spark := Color("ffd176") if guarded else _color
	_board.visible = not guarded
	_light.light_color = spark
	_ring.set_shader_parameter("ink",spark)
	var k := 1.24 if hit.powered else 1.
	var fade := 1.-smoothstep(.71,1.,t)
	_sheet.set_shader_parameter("frame",minf(7.,frame))
	_sheet.set_shader_parameter("intensity",fade*minf(k,1.12)*.76)
	var foot_z := clampf(_board.mesh.size.y*.35,1.,1.85)
	_ground.position = Vector3(0,.027-position.y,foot_z)
	_ground.scale = Vector3.ONE*k*(.38+1.42*(1.-pow(1.-t,3.)))
	_ring.set_shader_parameter("spin",t*.68)
	_ring.set_shader_parameter("strength",fade*(.39 if _current.begins_with("slash_") else .82))
	_light.position = _ground.position+Vector3(0,1.37,.4)
	_light.light_energy = (1.1+3.3*sin(PI*pow(t,.66)))*fade*k
	for i in COUNT:
		var a := i*2.3999632
		var d := (.47+float(i%7)*.23)*k*(1.-pow(1.-t,3.))
		var point := Vector3(cos(a)*d,0,sin(a)*d)
		point.y = t*(1.4+.34*float(i%6))-(.24 if hit.heal else 3.2)*t*t
		var radius := (.022+.009*(i%4))*k*(1.55 if guarded else 1.)*(1.-.58*t)
		var axes := Basis(Vector3.RIGHT,-.54)*Basis(Vector3.BACK,a+t*3.)
		var shape := axes*Basis.from_scale(Vector3(radius,radius*(1.3+i%4),radius))
		_sparks.multimesh.set_instance_transform(i,Transform3D(shape,point))
		_sparks.multimesh.set_instance_color(i,Color(spark.lightened(.45 if i%3==0 else .06),fade))
