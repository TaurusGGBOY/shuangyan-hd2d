extends Node3D
## A turntable for the actual Blender library. Ignore the author's display grid.
const KIT = preload("res://models/sy_environment.glb")
const FACE = preload("res://fonts/WenKai.ttf")
const WATER = preload("res://view/shaders/river.gdshader")
const RIDGE = preload("res://view/shaders/ink_mountains.gdshader")
const TITLE := "霜炎传   /   云上器物谱"
const START := "StoneArchBridge"
const GOLD := Color("cdf8fc")
const SKY := Color("7374a5")
const COUNT := 43
const NAMES := {
	"AlchemyFurnace": "丹炉",
	"AnvilSwordRack": "剑架",
	"Bamboo": "竹丛",
	"BlossomTree": "花树",
	"Bookshelf": "书架",
	"BushCluster": "灌丛",
	"Cabinet": "木柜",
	"CanopyBed": "架子床",
	"Cinnabar": "朱砂石",
	"CliffWall": "崖壁",
	"CourtyardHall": "庭院正厅",
	"CourtyardWall": "院墙",
	"FireBrazier": "火盆",
	"Footbridge": "栈桥",
	"Forge": "铸炉",
	"FrostCluster": "冰晶",
	"Gneiss": "片麻岩",
	"HerbCabinet": "药柜",
	"Juniper": "桧柏",
	"LotusCluster": "荷丛",
	"MountainGate": "山门",
	"PaperScreen": "纸屏",
	"PathLight": "路灯",
	"RedLanternPost": "红灯笼",
	"ScholarDesk": "书案",
	"ShopFront": "店铺",
	"ShrineAltar": "供案",
	"SnowPine": "雪松",
	"SnowShelf": "积雪",
	"StoneArchBridge": "石拱桥",
	"StoneBalustrade": "石栏",
	"StoneStairs": "石阶",
	"TaijiPlatform": "太极台",
	"Tallow": "乌桕",
	"TeaSet": "茶具",
	"TimberCorridor": "回廊",
	"VillageHouse": "民居",
	"WallCorner": "院墙转角",
	"WatersidePavilion": "水榭",
	"Waystone": "路碑",
	"Willow": "垂柳",
	"WineJars": "酒坛",
	"WoodenBoat": "渡船",
}
var meshes := {}
var order: Array[String] = []
var cursor := 0
var pivot := Node3D.new()
var item := MeshInstance3D.new()
var caption := Label.new()
var serial := Label.new()
var spinning := true
const SPEED := 0.19


func _ready() -> void:
	Engine.max_fps = 30
	var kit := KIT.instantiate()
	for obj in kit.find_children("*", "MeshInstance3D", true, false):
		meshes[str(obj.name)] = obj.mesh
		order.append(str(obj.name))
	kit.free()
	order.sort()
	if order.size() != COUNT or not meshes.has(START):
		push_error("Unexpected model library. Check LFS and re-import the project.")
		get_tree().quit(1)
		return
	_stage()
	add_child(pivot)
	pivot.add_child(item)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color("07141f00"), Color("07141fe5")])
	fade.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	overlay.add_child(shade)
	shade.texture = fade
	shade.position.y = 545
	shade.size = Vector2(1280, 175)
	_label(overlay, Label.new(), Vector2(40, 30), 24, GOLD, TITLE)
	_label(overlay, serial, Vector2(40, 76), 16, Color("eceddc"), "")
	_label(overlay, caption, Vector2(0, 609), 29, Color("fff4d5"), "")
	caption.size.x = 1280
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := Label.new()
	_label(overlay, hint, Vector2(0, 663), 19, GOLD, "←  上一件        空格  旋转 / 暂停        下一件  →")
	hint.size.x = 1280
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	select(order.find(START))
	print(TITLE, " | ", order.size(), " meshes | ", order[cursor])


func _label(layer: CanvasLayer, node: Label, xy: Vector2, size_px: int, tint: Color, value: String) -> void:
	layer.add_child(node)
	node.add_theme_font_override("font", FACE)
	node.add_theme_font_size_override("font_size", size_px)
	node.add_theme_color_override("font_color", tint)
	node.add_theme_color_override("font_outline_color", Color("061820cb"))
	node.add_theme_constant_override("outline_size", 6)
	node.text = value
	node.position = xy


func _mesh(shape: Mesh, xyz: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = xyz
	node.material_override = material
	add_child(node)
	return node


func _stage() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	world.environment = env
	add_child(world)
	env.background_mode = Environment.BG_COLOR
	env.background_color = SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ebe5ff")
	env.ambient_light_energy = 0.65
	var camera := Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 7.5
	camera.position = Vector3(0, 6.4, 16)
	camera.look_at(Vector3(0, 1.45, 0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44, -37, 0)
	sun.light_color = Color("ffdfaf")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 35
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-24, 145, 0)
	rim.light_color = GOLD
	rim.light_energy = 1.2
	add_child(rim)
	var disk := SphereMesh.new()
	disk.radius = 0.54
	disk.height = 1.08
	var moon := StandardMaterial3D.new()
	moon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon.albedo_color = GOLD
	_mesh(disk, Vector3(4.35, 0.85, -11.8), moon).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		var ridge := QuadMesh.new()
		ridge.size = Vector2(22, 8.5)
		var ink := ShaderMaterial.new()
		ink.shader = RIDGE
		ink.set_shader_parameter("layer_index", float(i))
		ink.set_shader_parameter("haze_color", SKY)
		_mesh(ridge, Vector3(0, -0.18, -5.6 - i * 1.5), ink).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var water := PlaneMesh.new()
	water.size = Vector2(38, 20)
	var river := ShaderMaterial.new()
	river.shader = WATER
	river.set_shader_parameter("canal", false)
	river.set_shader_parameter("dusk", 0.94)
	_mesh(water, Vector3(0, -0.38, 5), river)
	for i in 3:
		var base := CylinderMesh.new()
		base.top_radius = 2.73 - 0.05 * i
		base.bottom_radius = base.top_radius
		base.height = [0.30, 0.035, 0.15][i]
		base.radial_segments = 64
		var stone := StandardMaterial3D.new()
		stone.albedo_color = [Color("182931"), GOLD, Color("375153")][i]
		stone.roughness = 0.85
		_mesh(base, Vector3(0, [-0.335, -0.1675, -0.075][i], 0), stone)


func select(index: int) -> void:
	cursor = posmod(index, order.size())
	item.mesh = meshes[order[cursor]]
	var box := item.mesh.get_aabb()
	var factor := minf(4.88 / Vector2(box.size.x, box.size.z).length(), 4.05 / box.size.y)
	pivot.scale = Vector3.ONE * factor
	pivot.rotation.y = -0.46
	item.position = -box.get_center()
	item.position.y = -box.position.y
	caption.text = "%s   ·   %s" % [NAMES[order[cursor]], order[cursor]]
	serial.text = "%02d  /  %02d" % [cursor + 1, order.size()]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.keycode:
		KEY_LEFT: select(cursor - 1)
		KEY_RIGHT: select(cursor + 1)
		KEY_SPACE: spinning = not spinning
		KEY_ESCAPE: get_tree().quit()


func _process(delta: float) -> void:
	if spinning:
		pivot.rotation.y += SPEED * delta
