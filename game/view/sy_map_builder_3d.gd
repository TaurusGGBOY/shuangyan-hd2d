class_name SYMapBuilder3D
extends RefCounted
## All geometry here is visual. SYStage owns collision, movement and interaction.
const UNIT := 11.6/350.
const SIN_ELEVATION := 13.5/sqrt(13.5*13.5+22.4*22.4)
const CM := Vector3(UNIT,1.,UNIT/SIN_ELEVATION)
const TERRACE := .088
const WATER := -.31
const CODES := "sdgwnrebjtf" # Keep the water slot (7) in sync with sy_ground.
const GROUND = preload("res://view/shaders/sy_ground.gdshader")
const STONE = preload("res://view/shaders/surface.gdshader")
const SHORE = preload("res://view/shaders/shore.gdshader")
const RIVER = preload("res://view/shaders/river.gdshader")
const PORTAL_BEACON = preload("res://view/shaders/sy_portal_beacon.gdshader")
const TERRAIN_DIR := "res://assets/hd2d/terrain/"
const BIOME_PBR_PAIRING := {
	"grove":     {"pri": "grove",     "alt": "chamber",   "trim": "grove",     "scale": 0.28},
	"mist":      {"pri": "mist",      "alt": "courtyard", "trim": "grove",     "scale": 0.28},
	"courtyard": {"pri": "courtyard", "alt": "chamber",   "trim": "grove",     "scale": 0.26},
	"bank":      {"pri": "bank",      "alt": "chamber",   "trim": "grove",     "scale": 0.28},
	"chamber":   {"pri": "chamber",   "alt": "courtyard", "trim": "forge",     "scale": 0.26},
	"grotto":    {"pri": "grotto",    "alt": "frost",     "trim": "mist",      "scale": 0.28},
	"forge":     {"pri": "forge",     "alt": "chamber",   "trim": "ember",     "scale": 0.28},
	"frost":     {"pri": "frost",     "alt": "frost",     "trim": "mist",      "scale": 0.26},
	"ember":     {"pri": "ember",     "alt": "forge",     "trim": "forge",     "scale": 0.28},
}
const LAMPS := {"PathLight":1.54, "RedLanternPost":2.06, "FireBrazier":1.23, "Forge":2.08,
	"AlchemyFurnace":1.17, "ShrineAltar":1.47, "WatersidePavilion":2.43, "CourtyardHall":2.43,
	"ShopFront":2.36, "MountainGate":2.22, "TimberCorridor":2.14, "VillageHouse":2.18}
const FLANKS := {
	"chamber":["PaperScreen","Bookshelf","HerbCabinet","Cabinet"],
	"courtyard":["CourtyardHall","Tallow","CourtyardWall","BlossomTree"],
	"forge":["PaperScreen","Forge","AnvilSwordRack","FireBrazier"],
	"bank":["WatersidePavilion","Willow","WoodenBoat","LotusCluster"],
	"grove":["Juniper","Bamboo","Bamboo","BushCluster"],
	"mist":["CliffWall","Juniper","Gneiss","BlossomTree"],
	"frost":["SnowShelf","SnowPine","FrostCluster","SnowShelf"],
	"ember":["CliffWall","Cinnabar","FireBrazier","Cinnabar"],
	"grotto":["CliffWall","FrostCluster","Gneiss","CliffWall"]
}
const GROUND_TYPES := {"grove":"g","mist":"d","courtyard":"s","chamber":"w","forge":"r",
	"grotto":"r","ember":"e","frost":"n","bank":"w"}

static var _pbr_cache := {}
var cards := preload("res://view/sy_foliage_cards.gd").new()
var parts := {}
var scenes: Dictionary
var surfaces: Dictionary
var atlas: StandardMaterial3D
var materials := {}
var lamps: Array[OmniLight3D]=[]
var beacon_mats: Array[ShaderMaterial]=[]
var beacon_chevrons: Array[Dictionary]=[]
var beacon_lights: Array[OmniLight3D]=[]
var dusk := 0.
var style := ""
var floor_paint: ShaderMaterial
var water_paint: ShaderMaterial
var bank_paint: ShaderMaterial

static func load_terrain_pbr(biome: String) -> Dictionary:
	var key := biome if BIOME_PBR_PAIRING.has(biome) else "grove"
	if _pbr_cache.has(key):
		return _pbr_cache[key]
	var set_data := {}
	for slot in ["albedo", "normal", "roughness"]:
		var path := "%s%s_%s.png" % [TERRAIN_DIR, key, slot]
		if ResourceLoader.exists(path):
			set_data[slot] = load(path)
	_pbr_cache[key] = set_data
	return set_data

static func apply_terrain_pbr(mat: ShaderMaterial, biome: String, is_arena := false, night := 0.0) -> void:
	var pair: Dictionary = BIOME_PBR_PAIRING.get(biome, BIOME_PBR_PAIRING["grove"])
	var pri := load_terrain_pbr(pair.pri)
	if pri.size() < 3:
		return
	mat.set_shader_parameter("pbr_albedo", pri.albedo)
	mat.set_shader_parameter("pbr_normal", pri.normal)
	mat.set_shader_parameter("pbr_rough", pri.roughness)
	mat.set_shader_parameter("pbr_scale", pair.scale)
	mat.set_shader_parameter("dusk", night)
	mat.set_shader_parameter("use_pbr", true)
	if not is_arena:
		var alt := load_terrain_pbr(pair.alt)
		var trim := load_terrain_pbr(pair.trim)
		if alt.size() >= 3:
			mat.set_shader_parameter("alt_albedo", alt.albedo)
			mat.set_shader_parameter("alt_normal", alt.normal)
			mat.set_shader_parameter("alt_rough", alt.roughness)
		if trim.size() >= 2:
			mat.set_shader_parameter("trim_albedo", trim.albedo)
			mat.set_shader_parameter("trim_normal", trim.normal)

func setup() -> void:
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/world3d_layouts.json"))
	scenes=data.scenes
	surfaces=data.surfaces
	var kit := load("res://models/sy_environment.glb") as PackedScene
	var library := kit.instantiate()
	for piece in library.find_children("*","MeshInstance3D",true,false):
		parts[String(piece.name)]=piece.mesh
	atlas=parts.Gneiss.surface_get_material(0)
	library.free()

func paint(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader=shader
	if shader==STONE or shader==GROUND:
		mat.set_shader_parameter("pigment",atlas.albedo_texture)
		mat.set_shader_parameter("relief",atlas.normal_texture)
		mat.set_shader_parameter("finish_map",atlas.roughness_texture)
	if shader==STONE:
		mat.set_shader_parameter("dusk",dusk)
	return mat

func begin(region: String, night: float) -> void:
	style=region
	dusk=night
	lamps.clear()
	beacon_mats.clear()
	beacon_chevrons.clear()
	beacon_lights.clear()
	materials.clear()
	floor_paint=paint(GROUND)
	floor_paint.set_shader_parameter("indoors",style in ["chamber","forge","grotto","ember"])
	floor_paint.set_shader_parameter("wet",style=="bank")
	floor_paint.set_shader_parameter("frost",style=="frost")
	apply_terrain_pbr(floor_paint,style,false,dusk)
	bank_paint=paint(SHORE)
	water_paint=paint(RIVER)
	water_paint.set_shader_parameter("canal",false)
	water_paint.set_shader_parameter("dusk",dusk)

func animate(seconds: float, player: Vector4) -> void:
	for mat in materials.values():
		mat.set_shader_parameter("player_focus",player)
	for i in lamps.size():
		var lamp := lamps[i]
		var phase := seconds*5.3+i*2.4
		lamp.light_energy=(1.35+dusk*2.25)*(.97+.058*sin(phase)+.036*sin(phase*1.71))
	for mat in beacon_mats:
		if is_instance_valid(mat):
			mat.set_shader_parameter("seconds",seconds)
	for entry in beacon_chevrons:
		var node: Node3D=entry.node
		if is_instance_valid(node):
			var bob := sin(seconds*3.2+entry.phase)*0.16
			node.position=entry.base+entry.dir*bob+Vector3.UP*(0.04*sin(seconds*2.1+entry.phase))
	for i in beacon_lights.size():
		var plight := beacon_lights[i]
		if is_instance_valid(plight):
			plight.light_energy=(0.68+dusk*0.42)*(0.82+0.18*sin(seconds*2.8+i*1.3))

func clear_beacons() -> void:
	beacon_mats.clear()
	beacon_chevrons.clear()
	beacon_lights.clear()

func build_portal_beacon(parent: Node3D, local_pos: Vector2, row: Dictionary, exit_dir: Vector2, phase_idx: int, add_light := true, locked := false) -> Node3D:
	var h: int=row.grid.size()
	var w: int=row.grid[0].length()
	var gx := clampi(floori((local_pos.x-row.origin[0])/float(row.cell)),0,maxi(0,w-1))
	var gz := clampi(floori((local_pos.y-row.origin[1])/float(row.cell)),0,maxi(0,h-1))
	var base_y := 0. if locked else maxf(0.0,level(row,gx,gz))
	var pos := Vector3(local_pos.x-row.origin[0],0.0,local_pos.y-row.origin[1])*CM
	pos.y=base_y

	var root := Node3D.new()
	root.name="PortalBeacon_%d"%phase_idx
	root.position=pos
	parent.add_child(root)

	# 1. Pulsing ground rune ring (flat, strictly feathered radial alpha).
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader=PORTAL_BEACON
	ring_mat.set_shader_parameter("mode",3 if locked else 0)
	ring_mat.set_shader_parameter("snow",row.style=="frost")
	ring_mat.set_shader_parameter("intensity",0.92+dusk*0.22)
	# Composite the contact symbol after focus (80), otherwise its opaque
	# scene copy erases ground effects at the near/far ends of the map.
	ring_mat.render_priority=90
	beacon_mats.append(ring_mat)
	var ring_mesh := PlaneMesh.new()
	ring_mesh.size=Vector2(.84,1.56) if locked else Vector2(1.92,1.92)
	var ring := mount(root,ring_mesh,ring_mat)
	ring.position=Vector3(0.0,0.008,0.0)
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if locked:
		return root

	# 2. Crossed soft rising light pillars (feathered edges, zero hard box).
	var pillar_mat := ShaderMaterial.new()
	pillar_mat.shader=PORTAL_BEACON
	pillar_mat.set_shader_parameter("mode",1)
	pillar_mat.set_shader_parameter("intensity",0.74+dusk*0.26)
	pillar_mat.render_priority=89
	beacon_mats.append(pillar_mat)
	var pillar_mesh := QuadMesh.new()
	pillar_mesh.size=Vector2(1.28,2.15)
	for yaw in [0.0,PI*0.5]:
		var col := mount(root,pillar_mesh,pillar_mat)
		col.position=Vector3(0.0,1.06,0.0)
		col.rotation.y=yaw
		col.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3. Directional floating double-chevron pointing toward exit edge.
	var dir_xz := exit_dir.normalized() if exit_dir.length()>0.01 else Vector2(0.0,1.0)
	var chev_mat := ShaderMaterial.new()
	chev_mat.shader=PORTAL_BEACON
	chev_mat.set_shader_parameter("mode",2)
	chev_mat.set_shader_parameter("intensity",1.08)
	chev_mat.render_priority=91
	beacon_mats.append(chev_mat)
	var chev_mesh := PlaneMesh.new()
	chev_mesh.size=Vector2(1.05,1.05)
	var chev := mount(root,chev_mesh,chev_mat)
	chev.visible=exit_dir!=Vector2.ZERO
	var base_chev := Vector3(dir_xz.x*0.15,0.035,dir_xz.y*0.15)
	chev.position=base_chev
	chev.rotation.y=-atan2(dir_xz.y,dir_xz.x)
	chev.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon_chevrons.append({
		"node":chev,
		"base":base_chev,
		"dir":Vector3(dir_xz.x,0.0,dir_xz.y),
		"phase":float(phase_idx)*1.1
	})

	# 4. Soft cyan-gold ground glow light (capped by caller).
	if add_light:
		var light := OmniLight3D.new()
		light.position=Vector3(0.0,0.62,0.0)
		light.light_color=Color("72ebe2")
		light.omni_range=2.85
		light.omni_attenuation=1.55
		light.light_energy=0.68+dusk*0.42
		root.add_child(light)
		beacon_lights.append(light)
	return root

static func mount(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=mat
	parent.add_child(node)
	return node

func piece(parent: Node3D, id: String, at: Vector3, yaw:=0., zoom:=1.) -> MeshInstance3D:
	if not materials.has(id):
		var mat := paint(STONE)
		mat.set_shader_parameter("textured",true)
		mat.set_shader_parameter("ember",LAMPS.has(id) or id=="Cinnabar")
		mat.set_shader_parameter("dusk",dusk)
		mat.set_shader_parameter("foliage",id=="BushCluster")
		materials[id]=mat
	var node := mount(parent,parts[id],materials[id])
	node.name=id
	node.transform=Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*zoom),at)
	crown(node,id)
	if LAMPS.has(id):
		var light := OmniLight3D.new()
		node.add_child(light)
		light.position=Vector3(0,LAMPS[id],1.81 if id in ["CourtyardHall","WatersidePavilion","MountainGate","ShopFront","VillageHouse"] else .24)
		light.light_color=Color("ff923a") if id!="FireBrazier" else Color("ff5c1e")
		light.omni_range=clampf(zoom*5.4,2.6,6.2)
		light.omni_attenuation=1.35
		lamps.append(light)
	return node

func crown(node: MeshInstance3D, id: String) -> void:
	if cards.SPECIES.has(id):
		var key := id+"_crown"
		if not materials.has(key):
			var leaves := cards.material(id)
			leaves.set_shader_parameter("dusk",dusk)
			materials[key]=leaves
		mount(node,cards.mesh(id),materials[key])

# No flat stage image. Horizontal runs share one mesh, and the mesh has
# vertical returns down to the next terrace or the submerged rock shelf.
static func face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, kind: int) -> void:
	var tint := Color(kind/16.,1.-n.y,0.)
	st.set_color(tint)
	st.set_normal(n)
	st.set_tangent(Plane(Vector3.RIGHT if n.x==0 else Vector3.BACK,1.))
	for v in [a,b,c,a,c,d]:
		st.add_vertex(v)

static func wall(st: SurfaceTool, a: Vector3, b: Vector3, bottom: float, outward: Vector3, kind: int) -> void:
	if bottom>=a.y:
		return
	var low := Vector3.UP*(bottom-a.y)
	face(st,a,b,b+low,a+low,outward,kind)

static func level(row: Dictionary, x: int, y: int) -> float:
	if x<0 or y<0 or y>=row.grid.size() or x>=row.grid[0].length():
		return -.87
	return WATER if row.grid[y][x]=="b" else TERRACE*int(row.levels[y][x])

func terrain(parent: Node3D, row: Dictionary) -> void:
	# In the mist biome the default alternate texture is moss. A narrow
	# wooden walkway needs the same planks as the other bridge decks.
	if style=="mist" and row.grid.any(func(line: String): return "w" in line):
		var wood := load_terrain_pbr("chamber")
		if wood.size()>=3:
			floor_paint.set_shader_parameter("alt_albedo",wood.albedo)
			floor_paint.set_shader_parameter("alt_normal",wood.normal)
			floor_paint.set_shader_parameter("alt_rough",wood.roughness)
	var top := SurfaceTool.new()
	var banks := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	banks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bank_count := 0
	var width: int=row.grid[0].length()
	var h: int=row.grid.size()
	var delta := CM*float(row.cell)
	# Use one texel per authored cell, shared by all top faces. Filtering in
	# local space lets the grass taper across seams without moving the mesh.
	var cover := Image.create(width,h,false,Image.FORMAT_RGBA8)
	cover.fill(Color.BLACK)
	for j in h:
		var line: String=row.grid[j]
		for x in width:
			cover.set_pixel(x,j,Color(1. if line[x]=="g" else 0.,float(row.levels[j][x])*.1,1. if line[x]!="b" and row.levels[j][x]=="0" else 0.))
		var i := 0
		while i<width:
			var start := i
			var code := line[i]
			if code=="b":
				i+=1
				continue
			var y := level(row,i,j)
			var back := level(row,i,j-1)
			var front := level(row,i,j+1)
			# Split a run when its top or either exposed side changes.
			i+=1
			while i<width and (y==0. or y>=TERRACE*5.) and line[i]==code and level(row,i,j)==y and level(row,i,j-1)==back and level(row,i,j+1)==front:
				i+=1
			var kind := CODES.find(code)
			var a := Vector3(start*delta.x,y,j*delta.z)
			var b := Vector3(i*delta.x,y,j*delta.z)
			var c := b+Vector3.BACK*delta.z
			var d := a+Vector3.BACK*delta.z
			face(top,a,b,c,d,Vector3.UP,kind)
			var left := level(row,start-1,j)
			var right := level(row,i,j)
			wall(banks if back==WATER else top,b,a,back,Vector3.FORWARD,kind)
			wall(banks if front==WATER else top,d,c,front,Vector3.BACK,kind)
			wall(banks if left==WATER else top,a,d,left,Vector3.LEFT,kind)
			wall(banks if right==WATER else top,c,b,right,Vector3.RIGHT,kind)
			if back==WATER or front==WATER or left==WATER or right==WATER:
				bank_count+=1
	floor_paint.set_shader_parameter("cover",ImageTexture.create_from_image(cover))
	floor_paint.set_shader_parameter("cover_size",Vector2(width*delta.x,h*delta.z))
	mount(parent,top.commit(),floor_paint).name="Terraces"
	if bank_count>0:
		mount(parent,banks.commit(),bank_paint).name="Shore"
	var span := Vector2(width*delta.x,h*delta.z)
	var middle := Vector3(span.x*.5,0,span.y*.5)
	# The surrounding shelf sits below the playable lip and extends into the
	# widescreen margins. Water reaches the full field, including negative Z.
	if style!="bank":
		for side in [-1.,1.]:
			var edge := middle+Vector3(side*(span.x*.5+5.5),-.085,0)
			slab(parent,edge,Vector2(11.,span.y+18.),GROUND_TYPES[style])
			edge=middle+Vector3(0,-.085,side*(span.y*.5+4.5))
			slab(parent,edge,Vector2(span.x,9.),GROUND_TYPES[style])
	# Scrolling zones advance by 488 x 340. A final page can contain only
	# a sliver of land. Continue the river to the far edge of that page.
	var fringe := Vector2(48,52) if width>100 or h>70 else Vector2(28,24)
	# The lake shot follows the swimmer past the quay and opens to a wide lens.
	if style=="bank":
		fringe.y=maxf(fringe.y,56.)
	water(parent,middle,span+fringe)

func water(parent: Node3D, at: Vector3, extent: Vector2) -> void:
	var sheet := BoxMesh.new()
	sheet.size=Vector3(extent.x,.09,extent.y)
	var river := mount(parent,sheet,water_paint)
	river.position=at+Vector3.UP*(WATER-.045)
	river.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	river.name="Current"

func slab(parent: Node3D, at: Vector3, extent: Vector2, code: String, sides:=true) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := at-Vector3(extent.x,0,extent.y)*.5
	var b := a+Vector3.RIGHT*extent.x
	var c := b+Vector3.BACK*extent.y
	var d := a+Vector3.BACK*extent.y
	var kind := CODES.find(code)
	face(st,a,b,c,d,Vector3.UP,kind)
	if sides:
		wall(st,a,d,a.y-.72,Vector3.LEFT,kind)
		wall(st,b,a,a.y-.72,Vector3.FORWARD,kind)
		wall(st,d,c,a.y-.72,Vector3.BACK,kind)
		wall(st,c,b,a.y-.72,Vector3.RIGHT,kind)
	mount(parent,st.commit(),floor_paint)

func assemble(parent: Node3D, row: Dictionary) -> void:
	terrain(parent,row)
	# Keep row.blocked an exact diagnostic sample of the original static don.
	# Elevated land outside the sealed walls is also scenery, even when
	# the Flash source had no hit-test there. Do not outline false roads.
	row=row.duplicate()
	var solid: Array[String]=[]
	for j in row.grid.size():
		var flags := PackedByteArray()
		flags.resize(row.grid[j].length())
		for i in flags.size():
			flags[i]=48 if row.grid[j][i]!="b" and row.levels[j][i]=="0" else 49
		solid.append(flags.get_string_from_ascii())
	row.blocked=solid
	blocked_perimeter(parent,row)
	undergrowth(parent,row)
	edge_dressing(parent,row)
	for p in row.props+row.get("backdrop",[]):
		var at := Vector3(p[1]-row.origin[0],0,p[2]-row.origin[1])*CM
		at.y=WATER if p[5]<0 else p[5]*TERRACE
		var prop := piece(parent,p[0],at,p[3],p[4])
		if p[0] in ["CourtyardHall","VillageHouse","ShopFront","MountainGate"]:
			# Lift the lintel, preserving the exact footprint of each entrance.
			prop.scale.y*=1.25
		elif p[0] in ["TeaSet","ScholarDesk"]:
			# Small collision footprints shouldn't push the seat below ankle height.
			prop.scale.y=maxf(.78,prop.scale.y)
		if p.size()>8:
			prop.scale*=Vector3(1.,p[8],p[9])

# Conjugate the SWF affine basis by the anisotropic ground projection.
# No rounding: the field moves at .9568 x .9423 scale before translation.
static func align(root: Node3D, row: Dictionary, transform_to_stage: Transform2D) -> void:
	var origin := transform_to_stage*Vector2(row.origin[0],row.origin[1])
	var x := transform_to_stage.x
	var z := transform_to_stage.y
	var basis := Basis(Vector3(x.x,0,x.y/SIN_ELEVATION),Vector3.UP,Vector3(z.x*SIN_ELEVATION,0,z.y))
	root.transform=Transform3D(basis,Vector3(origin.x-250.,0,origin.y-175.)*CM)

func surface(row: Dictionary, local: Vector2) -> String:
	var x := floori((local.x-row.origin[0])/row.cell)
	var z := floori((local.y-row.origin[1])/row.cell)
	if z<0 or z>=row.grid.size() or x<0 or x>=row.grid[0].length():
		return surfaces[GROUND_TYPES[row.style]]
	return surfaces[row.grid[z][x]]

func frame(parent: Node3D, row: Dictionary, scrolling: bool) -> void:
	# These wings are outside the 500px interactive aperture. In scrolling
	# fields only the near canopy belongs to the camera.
	for side in [-1.,1.]:
		if not scrolling:
			for j in 6:
				var name: String=FLANKS[style][(j+int(side>0))%4]
				var s := .93+.11*sin(j*3.7+side)
				var bounds: AABB=parts[name].get_aabb()
				var yaw: float=-side*(.19+.08*cos(j))
				var reach := absf(cos(yaw))*maxf(-bounds.position.x,bounds.end.x)+absf(sin(yaw))*maxf(-bounds.position.z,bounds.end.z)
				var x: float=side*(9.15+s*reach)
				var y := WATER if style=="bank" else -.085
				piece(parent,name,Vector3(x,y,-8.8+j*3.72),yaw,s)
			if style in ["grotto","grove","mist","frost"]:
				piece(parent,"PathLight",Vector3(side*9.65,-.084,side*3.23),.08,.82)
		var roof: bool=row.frame=="TimberCorridor"
		var at := Vector3(side*(11.2 if roof else 10.45),.06,roof_z(row.frame))
		piece(parent,row.frame,at,side*.56,1.29)
		if style in ["courtyard","grove","mist","bank","frost"]:
			var leaf := "SnowPine" if style=="frost" else "Tallow" if style=="courtyard" else "Bamboo"
			piece(parent,leaf,Vector3(side*10.35,0,-5.4),side*.81,1.64)
			# High branches break the straight top crop without planting a
			# trunk in the playable aperture.
			var arch: String= "SnowPine" if style=="frost" else "Juniper" if style=="mist" else leaf
			piece(parent,arch,Vector3(side*11.45,-.2,1.12),side*.36,1.88)

static func roof_z(id: String) -> float:
	return 15.45 if id=="TimberCorridor" else 14.25

# Instanced pixel-crisp grass/moss tufts on blocked turf & path shoulders.
func undergrowth(parent: Node3D, row: Dictionary) -> void:
	if not style in ["mist","grove","courtyard","bank","frost"]:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed=466+row.props.size()*757
	var points: Array[Transform3D]=[]
	var h: int = row.grid.size()
	var w: int = row.grid[0].length()
	for j in h:
		var cells: String=row.grid[j]
		for i in w:
			var is_border := false
			if row.blocked[j][i]=="1":
				for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
					var nx: int = i+d.x
					var ny: int = j+d.y
					if nx>=0 and ny>=0 and nx<w and ny<h and row.blocked[ny][nx]=="0":
						is_border=true
						break
			var ok_cell: bool = (cells[i]=="g" or (style=="frost" and cells[i]=="n")) and row.blocked[j][i]=="1"
			if not ok_cell:
				continue
			var chance := .84 if is_border else .46
			if rng.randf()>chance:
				continue
			var q := Vector3(i+rng.randf_range(.18,.82),0,j+rng.randf_range(.18,.82))*CM*float(row.cell)
			var cell_y := maxf(0., level(row,i,j))
			# Keep border tufts grounded right on the low mossy curb bed (never floating).
			q.y = .09 if is_border else maxf(0., cell_y*.55 - .01)
			var s := rng.randf_range(.55,1.15) if is_border else rng.randf_range(.38,1.05)
			points.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*s),q))
	if points.is_empty():
		return
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_a := Color(.045,.11,.028)
	var base_b := Color(.14,.21,.055)
	if style=="frost":
		base_a=Color(.22,.34,.46)
		base_b=Color(.42,.56,.68)
	elif style=="courtyard":
		base_a=Color(.055,.10,.032)
		base_b=Color(.20,.16,.052)
	for i in 9:
		var a := i*2.4
		var p := Vector3(cos(a),0,sin(a))
		var side := Vector3(-p.z,0,p.x)*.024
		var rise := rng.randf_range(.09,.31)
		var color := base_a.lerp(base_b,rng.randf())
		out.set_normal((p+Vector3.UP).normalized())
		out.set_color(color.darkened(.52))
		out.add_vertex(p*.042-side)
		out.set_color(color)
		out.add_vertex(p*.135+Vector3.UP*rise)
		out.set_color(color.darkened(.48))
		out.add_vertex(p*.042+side)
	var tufts := MultiMeshInstance3D.new()
	tufts.name="Undergrowth"
	var batch := MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=out.commit()
	batch.instance_count=points.size()
	for i in points.size():
		batch.set_instance_transform(i,points[i])
	tufts.multimesh=batch
	tufts.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := paint(STONE)
	mat.set_shader_parameter("foliage",true)
	tufts.material_override=mat
	parent.add_child(tufts)

# Continuous biome-authored textured 3D curbs, low plinth walls, railings, and
# rock ledges placed strictly INSIDE non-water blocked cells along every cardinal
# edge facing walkable ground. Uses STONE shader with biome PBR texture + deep
# muted vertex tint so curbs integrate naturally without bright plastic glare.
static func curb_box(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, col_cap: Color, col_riser: Color, uv_scale := 0.34) -> void:
	var p000 := Vector3(x0,y0,z0)
	var p100 := Vector3(x1,y0,z0)
	var p101 := Vector3(x1,y0,z1)
	var p001 := Vector3(x0,y0,z1)
	var p010 := Vector3(x0,y1,z0)
	var p110 := Vector3(x1,y1,z0)
	var p111 := Vector3(x1,y1,z1)
	var p011 := Vector3(x0,y1,z1)
	# Top cap (slightly lighter than riser, textured in world XZ).
	st.set_normal(Vector3.UP)
	st.set_color(col_cap)
	st.set_tangent(Plane(Vector3.RIGHT,1.))
	for v in [p010,p110,p111,p010,p111,p011]:
		st.set_uv(Vector2(v.x, v.z)*uv_scale)
		st.add_vertex(v)
	# South (+Z) front riser.
	st.set_normal(Vector3.BACK)
	st.set_color(col_riser)
	st.set_tangent(Plane(Vector3.RIGHT,1.))
	for v in [p011,p111,p101,p011,p101,p001]:
		st.set_uv(Vector2(v.x, v.y*1.6)*uv_scale)
		st.add_vertex(v)
	# North (-Z) back riser.
	st.set_normal(Vector3.FORWARD)
	st.set_color(col_riser.darkened(.18))
	st.set_tangent(Plane(Vector3.RIGHT,1.))
	for v in [p110,p010,p000,p110,p000,p100]:
		st.set_uv(Vector2(v.x, v.y*1.6)*uv_scale)
		st.add_vertex(v)
	# West (-X) side riser.
	st.set_normal(Vector3.LEFT)
	st.set_color(col_riser.darkened(.12))
	st.set_tangent(Plane(Vector3.BACK,1.))
	for v in [p010,p011,p001,p010,p001,p000]:
		st.set_uv(Vector2(v.z, v.y*1.6)*uv_scale)
		st.add_vertex(v)
	# East (+X) side riser.
	st.set_normal(Vector3.RIGHT)
	st.set_color(col_riser.darkened(.08))
	st.set_tangent(Plane(Vector3.BACK,1.))
	for v in [p111,p110,p100,p111,p100,p101]:
		st.set_uv(Vector2(v.z, v.y*1.6)*uv_scale)
		st.add_vertex(v)

func _perimeter_mat(pbr_key: String, cache_key: String) -> ShaderMaterial:
	if materials.has(cache_key):
		return materials[cache_key]
	var mat := paint(STONE)
	var pbr := load_terrain_pbr(pbr_key)
	if pbr.size() >= 3:
		mat.set_shader_parameter("pigment", pbr.albedo)
		mat.set_shader_parameter("relief", pbr.normal)
		mat.set_shader_parameter("finish_map", pbr.roughness)
		mat.set_shader_parameter("textured", true)
	else:
		mat.set_shader_parameter("textured", false)
	mat.set_shader_parameter("foliage", false)
	mat.set_shader_parameter("dusk", dusk)
	materials[cache_key] = mat
	return mat

func blocked_perimeter(parent: Node3D, row: Dictionary) -> void:
	var h: int = row.grid.size()
	var w: int = row.grid[0].length()
	if h==0 or w==0:
		return
	var delta := CM*float(row.cell)
	# Deep muted multipliers for textured PBR curbs (surface.gdshader multiplies
	# COLOR * PBR albedo * sun/ambient; low values prevent white-plastic blowout).
	# [cap_mul, riser_mul, post_mul, h_front, h_side, h_back, arch_posts, pbr_biome]
	var cfg: Array
	match style:
		"chamber":
			cfg=[Color(.42,.30,.22), Color(.20,.14,.12), Color(.48,.34,.24), .20, .17, .11, true, "chamber"]
		"forge":
			cfg=[Color(.38,.30,.26), Color(.16,.13,.14), Color(.48,.28,.19), .19, .16, .10, true, "forge"]
		"courtyard":
			cfg=[Color(.36,.40,.46), Color(.16,.19,.26), Color(.40,.44,.49), .15, .13, .09, true, "courtyard"]
		"bank":
			cfg=[Color(.40,.30,.22), Color(.18,.14,.12), Color(.46,.34,.24), .19, .16, .10, true, "chamber"]
		"grove":
			cfg=[Color(.26,.34,.22), Color(.12,.17,.12), Color(.28,.34,.22), .13, .11, .08, false, "grove"]
		"mist":
			cfg=[Color(.32,.37,.42), Color(.14,.18,.25), Color(.36,.41,.46), .14, .12, .09, false, "mist"]
		"frost":
			cfg=[Color(.42,.52,.64), Color(.19,.27,.38), Color(.46,.56,.68), .14, .12, .09, false, "frost"]
		"grotto":
			cfg=[Color(.28,.40,.46), Color(.12,.17,.24), Color(.30,.42,.48), .16, .14, .10, false, "grotto"]
		"ember":
			cfg=[Color(.38,.21,.19), Color(.16,.10,.12), Color(.48,.24,.17), .15, .13, .09, false, "forge"]
		_:
			cfg=[Color(.34,.38,.42), Color(.16,.19,.25), Color(.38,.41,.46), .14, .12, .09, false, "mist"]
	var col_cap: Color = cfg[0]
	var col_riser: Color = cfg[1]
	var col_post: Color = cfg[2]
	var h_front: float = cfg[3]
	var h_side: float = cfg[4]
	var h_back: float = cfg[5]
	var arch_posts: bool = cfg[6]
	var pbr_key: String = cfg[7]
	var indoors := style in ["chamber","forge","grotto","ember"]
	var depth_x := delta.x * .52
	var depth_z := delta.z * .44
	var post_w := delta.x * .62
	var post_d := delta.z * .50
	var y_bot := -.02
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var built := false
	# The widescreen apron used to look like a continuation of the road
	# even where the stage stops. Leave the actual entrances open.
	for run in row.get("boundary_runs",[]):
		var side := int(run[0])
		var horizontal := side%2==0
		var length := delta.x if horizontal else delta.z
		var start := float(run[1])*length
		var end := float(run[2])*length
		var rim: float = [0.,w*delta.x,h*delta.z,0.][side]
		var dir := -1. if side in [0,3] else 1.
		var edge0 := minf(rim,rim+dir*.14)
		var edge1 := maxf(rim,rim+dir*.14)
		var top := .16 if side==2 else .23
		if horizontal:
			curb_box(st,start,end,edge0,edge1,-.23,top,col_cap,col_riser)
		else:
			curb_box(st,edge0,edge1,start,end,-.23,top,col_cap,col_riser)
		for k in range(int(run[1]),int(run[2]),6):
			var c := (k+.5)*length
			if horizontal:
				curb_box(st,c-.08,c+.08,edge0,edge1,top,top+.09,col_post,col_riser)
			else:
				curb_box(st,edge0,edge1,c-.08,c+.08,top,top+.09,col_post,col_riser)
		built=true
	# Horizontal runs: South (+Z camera-facing) and North (-Z foreground lip).
	for j in h:
		for is_south in [true, false]:
			var nj: int = j + (1 if is_south else -1)
			if nj < 0 or nj >= h:
				continue
			var i := 0
			while i < w:
				var is_edge: bool = row.blocked[j][i]=="1" and row.grid[j][i]!="b" and row.blocked[nj][i]=="0"
				if not is_edge:
					i += 1
					continue
				var start := i
				var peak_terr := maxf(0., level(row,i,j))
				i += 1
				while i < w and row.blocked[j][i]=="1" and row.grid[j][i]!="b" and row.blocked[nj][i]=="0":
					peak_terr = maxf(peak_terr, maxf(0., level(row,i,j)))
					i += 1
				var x0 := start * delta.x
				var x1 := i * delta.x
				var z0 := ((j+1)*delta.z - depth_z) if is_south else (j*delta.z)
				var z1 := ((j+1)*delta.z) if is_south else (j*delta.z + depth_z)
				var base_h := h_front if is_south else h_back
				var y_top := maxf(base_h, (peak_terr + .09) if indoors else base_h)
				curb_box(st, x0, x1, z0, z1, y_bot, y_top, col_cap, col_riser)
				# Place corner/pilaster posts ONLY on long straight runs (>=6 cells)
				# to avoid sawtooth picket-fence teeth along curved diagonal stairs.
				var run_len := i - start
				if arch_posts and run_len >= 6:
					var post_step := 8
					var px := start
					while px < i:
						if px == start or px == i - 1 or (px - start) % post_step == 0:
							var cx := (px + .5) * delta.x
							var pz0 := ((j+1)*delta.z - post_d) if is_south else (j*delta.z)
							var pz1 := ((j+1)*delta.z) if is_south else (j*delta.z + post_d)
							curb_box(st, maxf(x0, cx - post_w*.5), minf(x1, cx + post_w*.5), pz0, pz1, y_bot, y_top + .045, col_post.lightened(.05), col_post.darkened(.42))
						px += 1
				built = true
	# Vertical runs: East (+X) and West (-X) corridor edges.
	for i in w:
		for is_east in [true, false]:
			var ni: int = i + (1 if is_east else -1)
			if ni < 0 or ni >= w:
				continue
			var j := 0
			while j < h:
				var is_edge: bool = row.blocked[j][i]=="1" and row.grid[j][i]!="b" and row.blocked[j][ni]=="0"
				if not is_edge:
					j += 1
					continue
				var start := j
				var peak_terr := maxf(0., level(row,i,j))
				j += 1
				while j < h and row.blocked[j][i]=="1" and row.grid[j][i]!="b" and row.blocked[j][ni]=="0":
					peak_terr = maxf(peak_terr, maxf(0., level(row,i,j)))
					j += 1
				var z0 := start * delta.z
				var z1 := j * delta.z
				var x0 := ((i+1)*delta.x - depth_x) if is_east else (i*delta.x)
				var x1 := ((i+1)*delta.x) if is_east else (i*delta.x + depth_x)
				var y_top := maxf(h_side, (peak_terr + .08) if indoors else h_side)
				curb_box(st, x0, x1, z0, z1, y_bot, y_top, col_cap, col_riser)
				built = true
	if built:
		var node := MeshInstance3D.new()
		node.name = "BlockedPerimeter"
		node.mesh = st.commit()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.material_override = _perimeter_mat(pbr_key, "_perimeter")
		parent.add_child(node)
	# Waterfront stone quay lip inside water cells touching walkable bridges/docks.
	if style == "bank":
		var qst := SurfaceTool.new()
		qst.begin(Mesh.PRIMITIVE_TRIANGLES)
		var qbuilt := false
		var quay_cap := Color(.36,.40,.44)
		var quay_riser := Color(.16,.20,.26)
		for j in h:
			for i in w:
				if row.blocked[j][i]!="1" or row.grid[j][i]!="b":
					continue
				for d in [Vector2i(0,1),Vector2i(0,-1),Vector2i(1,0),Vector2i(-1,0)]:
					var nx: int = i+d.x
					var ny: int = j+d.y
					if nx<0 or ny<0 or nx>=w or ny>=h or row.blocked[ny][nx]!="0":
						continue
					var x0 := i*delta.x
					var x1 := (i+1)*delta.x
					var z0 := j*delta.z
					var z1 := (j+1)*delta.z
					if d.y == 1: z0 = z1 - delta.z*.38
					elif d.y == -1: z1 = z0 + delta.z*.38
					elif d.x == 1: x0 = x1 - delta.x*.44
					elif d.x == -1: x1 = x0 + delta.x*.44
					curb_box(qst, x0, x1, z0, z1, WATER, .05, quay_cap, quay_riser)
					qbuilt = true
		if qbuilt:
			var qnode := MeshInstance3D.new()
			qnode.name = "BankQuay"
			qnode.mesh = qst.commit()
			qnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			qnode.material_override = _perimeter_mat("courtyard", "_bank_quay")
			parent.add_child(qnode)

# Skirt & Decal Dressing (visual only): place low moss cushions, pebbles,
# fallen leaves/snowdrifts, and corner bevel skirts along wall bases and road
# edges to break up flat planes and eliminate hard 90-degree terrace seams.
func edge_dressing(parent: Node3D, row: Dictionary) -> void:
	# Clean timber halls and forge interiors never get outdoor gravel/rock decals.
	if style in ["chamber", "forge"]:
		return
	var h: int = row.grid.size()
	var w: int = row.grid[0].length()
	if h==0 or w==0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed=9187+row.props.size()*331+style.hash()
	var delta := CM*float(row.cell)
	var stones: Array[Transform3D]=[]
	var decals: Array[Transform3D]=[]
	for j in h:
		for i in w:
			var cell_code: String = row.grid[j][i]
			# Never scatter gravel/moss/rock chips onto water or wooden bridges/planks.
			if cell_code in ["b", "w"]:
				continue
			var blocked_here: bool = row.blocked[j][i]=="1"
			var touches_other := false
			var edge_dir := Vector2i.ZERO
			for d in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]:
				var nx: int = i+d.x
				var ny: int = j+d.y
				if nx>=0 and ny>=0 and nx<w and ny<h:
					if (row.blocked[ny][nx]=="1")!=blocked_here:
						touches_other=true
						edge_dir=d
						break
			if not touches_other:
				continue
			var base_pos := Vector3(i+.5,0,j+.5)*delta
			if blocked_here and rng.randf()<.52:
				# Low stepped rock/moss skirt tucked strictly inside the blocked cell
				# behind the perimeter curb (0.000 protrusion into walkable space).
				var sx := rng.randf_range(.42,.68)
				var sy := rng.randf_range(.42,.88)
				var sz := rng.randf_range(.42,.68)
				var p := base_pos+Vector3(rng.randf_range(-.015,.015),0.,rng.randf_range(-.015,.015))
				stones.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(sx,sy,sz)),p))
			elif not blocked_here and style!="bank" and cell_code in ["g","d","s","n","r","e"] and rng.randf()<.44:
				# Flat decal chips (fallen leaves, snow wisps, moss pads, pebbles, ash).
				var p := Vector3(i+rng.randf_range(.15,.85),0,j+rng.randf_range(.15,.85))*delta
				p.y=.006+rng.randf_range(0.,.005)
				var s := rng.randf_range(.65,1.45)
				decals.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(s,1.,s*rng.randf_range(.7,1.3))),p))
	# Scatter soft threshold decals under landmark bases only on non-wood earth/stone cells.
	for p in row.props:
		if p[5]!=0 and p[5]!=1:
			continue
		var cx := floori((p[1]-row.origin[0])/float(row.cell))
		var cz := floori((p[2]-row.origin[1])/float(row.cell))
		if cz<0 or cz>=h or cx<0 or cx>=w or row.grid[cz][cx] in ["b", "w"]:
			continue
		var prop_pos := Vector3(p[1]-row.origin[0],0,p[2]-row.origin[1])*CM
		for k in 3:
			var ang := rng.randf()*TAU
			var rad := rng.randf_range(.22,.58)
			var at := prop_pos+Vector3(cos(ang)*rad,.007,sin(ang)*rad)
			var s := rng.randf_range(.72,1.38)
			decals.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(s,1.,s)),at))

	if not stones.is_empty():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var col_top := Color(.14,.18,.19)
		var col_moss := Color(.09,.17,.07)
		if style=="frost":
			col_top=Color(.32,.42,.52)
			col_moss=Color(.22,.32,.44)
		elif style=="ember":
			col_top=Color(.14,.10,.12)
			col_moss=Color(.24,.11,.08)
		elif style=="forge":
			col_top=Color(.12,.12,.14)
			col_moss=Color(.19,.12,.09)
		elif style=="grotto":
			col_top=Color(.11,.16,.21)
			col_moss=Color(.09,.20,.20)
		elif style=="chamber":
			col_top=Color(.18,.12,.08)
			col_moss=Color(.14,.09,.06)
		# Simple chamfered wedge rock/cushion (low-poly, crisp silhouettes).
		var r := .095
		var top_y := .068
		var pts := [
			Vector3(-r,0,-r), Vector3(r,0,-r), Vector3(r,0,r), Vector3(-r,0,r),
			Vector3(-r*.62,top_y,-r*.58), Vector3(r*.58,top_y,-r*.62), Vector3(r*.64,top_y,r*.55), Vector3(-r*.56,top_y,r*.60)
		]
		var quads := [
			[4,5,6,7,Vector3.UP,col_moss],
			[0,1,5,4,Vector3.FORWARD,col_top],
			[1,2,6,5,Vector3.RIGHT,col_top.darkened(.18)],
			[2,3,7,6,Vector3.BACK,col_top.darkened(.10)],
			[3,0,4,7,Vector3.LEFT,col_top.darkened(.22)],
		]
		for q in quads:
			st.set_normal(q[4])
			st.set_color(q[5])
			for idx in [q[0],q[1],q[2],q[0],q[2],q[3]]:
				st.add_vertex(pts[idx])
		var mm := MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=st.commit()
		mm.instance_count=stones.size()
		for i in stones.size():
			mm.set_instance_transform(i,stones[i])
		var node := MultiMeshInstance3D.new()
		node.name="EdgeSkirts"
		node.multimesh=mm
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := paint(STONE)
		mat.set_shader_parameter("foliage",false)
		node.material_override=mat
		parent.add_child(node)

	if not decals.is_empty():
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c1 := Color(.12,.18,.07)
		var c2 := Color(.30,.21,.08)
		if style=="frost":
			c1=Color(.36,.46,.56)
			c2=Color(.26,.36,.48)
		elif style=="ember":
			c1=Color(.14,.08,.08)
			c2=Color(.28,.12,.06)
		elif style=="forge":
			c1=Color(.11,.10,.10)
			c2=Color(.22,.14,.08)
		elif style=="grotto":
			c1=Color(.09,.16,.19)
			c2=Color(.13,.23,.22)
		elif style=="chamber":
			c1=Color(.16,.11,.07)
			c2=Color(.22,.15,.09)
		elif style=="courtyard":
			c1=Color(.11,.18,.07)
			c2=Color(.34,.22,.09)
		elif style=="mist":
			c1=Color(.12,.19,.13)
			c2=Color(.22,.25,.21)
		# Crisp pixel-diamond / stepped cluster decal quad (3 small overlapping flat tabs).
		var tabs := [
			[Vector3(-.055,0,-.045), Vector3(.048,0,.044), c1],
			[Vector3(.032,0,-.028), Vector3(.034,0,.032), c2],
			[Vector3(-.018,0,.046), Vector3(.030,0,.028), c1.darkened(.16)]
		]
		for tab in tabs:
			var o: Vector3 = tab[0]
			var s: Vector3 = tab[1]
			st2.set_normal(Vector3.UP)
			st2.set_color(tab[2])
			var a := o+Vector3(-s.x,0,-s.z)
			var b := o+Vector3(s.x,0,-s.z)
			var c := o+Vector3(s.x,0,s.z)
			var d := o+Vector3(-s.x,0,s.z)
			for v in [a,b,c,a,c,d]:
				st2.add_vertex(v)
		var mm2 := MultiMesh.new()
		mm2.transform_format=MultiMesh.TRANSFORM_3D
		mm2.mesh=st2.commit()
		mm2.instance_count=decals.size()
		for i in decals.size():
			mm2.set_instance_transform(i,decals[i])
		var node2 := MultiMeshInstance3D.new()
		node2.name="EdgeDecals"
		node2.multimesh=mm2
		node2.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat2 := paint(STONE)
		mat2.set_shader_parameter("foliage",false)
		node2.material_override=mat2
		parent.add_child(node2)

# Low translucent wisps move independently of the higher dust and snowfall.
# Use a radial alpha falloff to avoid hard edges where mist crosses a ledge.
func mist(parent: Node3D) -> void:
	if style not in ["mist","grotto","frost"]:
		return
	var haze := GradientTexture2D.new()
	haze.width=96
	haze.height=48
	haze.fill=GradientTexture2D.FILL_RADIAL
	haze.fill_from=Vector2(.5,.5)
	haze.fill_to=Vector2(1.,.5)
	haze.gradient=Gradient.new()
	haze.gradient.offsets=PackedFloat32Array([0.,.48,1.])
	haze.gradient.colors=PackedColorArray([Color(.71,.89,1.,.13),Color(.62,.84,.91,.06),Color(.5,.7,.89,0.)])
	var tint := StandardMaterial3D.new()
	tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	tint.billboard_keep_scale=true
	tint.vertex_color_use_as_albedo=true
	tint.albedo_texture=haze
	var cloud := QuadMesh.new()
	cloud.size=Vector2(7.2,1.18)
	cloud.material=tint
	var wind := ParticleProcessMaterial.new()
	wind.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	wind.emission_box_extents=Vector3(12,.42,9.)
	wind.direction=Vector3(1,0,0)
	wind.spread=7.
	wind.gravity=Vector3.ZERO
	wind.initial_velocity_min=.26
	wind.initial_velocity_max=.57
	wind.scale_min=.78
	wind.scale_max=1.72
	var fade := GradientTexture1D.new()
	fade.gradient=Gradient.new()
	fade.gradient.offsets=PackedFloat32Array([0.,.28,.77,1.])
	fade.gradient.colors=PackedColorArray([Color.TRANSPARENT,Color.WHITE,Color.WHITE,Color.TRANSPARENT])
	wind.color_ramp=fade
	var wisps := GPUParticles3D.new()
	wisps.amount=22
	wisps.lifetime=9.
	wisps.preprocess=8.
	wisps.fixed_fps=12
	wisps.use_fixed_seed=true
	wisps.seed=1201
	wisps.position=Vector3(-2.2,.73,-1.4)
	wisps.visibility_aabb=AABB(Vector3(-18,-2,-12),Vector3(36,6,24))
	wisps.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wisps.process_material=wind
	wisps.draw_pass_1=cloud
	parent.add_child(wisps)
