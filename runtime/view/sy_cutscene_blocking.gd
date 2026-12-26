extends RefCounted
## Presentation only. Walk tracks run on root frames at exploration's 12/13 Hz.
## No wall-clock path tween can run past a stop, a paused menu or a branch.
const Lake = preload("res://view/sy_lake_turtle.gd")
const Cues = preload("res://view/sy_cutscene_cues.gd")
const Puppet = preload("res://view/sy_puppet_3d.gd")
const DIRECTIONS := ["left","right","up","down"]
const FACE := {
	"brother":"zy","boss":"flame","tutor":"elder","teacher":"attendant",
	"chief":"dao","council":"sage","council2":"court","guard":"lord",
	"qs2":"qs","yx_side":"yx","看羊村民":"guard","黄巾村民":"guard",
	"青霜师父":"jade_dragon","引路人":"boatman","偷羊小妖":"imp",
	"报信村女":"maid","树妖":"vine","村中老者":"grandpa","土生":"scholar","啊虎":"villager","霜":"frost","女娲":"nuwa"
}

static func sample(track: Array, f: int) -> Dictionary:
	if f < track[0][0]:
		return {}
	var i := 0
	while i+1 < track.size() and f >= track[i+1][0]:
		i += 1
	var mark: Array = track[i]
	var action := str(mark[3]) if mark.size()>3 else ""
	if action=="out":
		return {}
	var foot := Vector2(mark[1],mark[2])
	var step := Vector2.ZERO
	if i+1 < track.size():
		var goal: Array = track[i+1]
		step = Vector2(goal[1],goal[2]) - foot
		var count: int = goal[0] - mark[0]
		# Ease into and out of long walks while keeping cruise speed constant.
		var ease := minf(2.0,count*.2)
		var t := float(f-mark[0])
		if t<ease:
			t = .5*t*t/ease
		elif t>count-ease:
			t = count-ease-.5*pow(count-t,2)/ease
		else:
			t -= ease*.5
		foot += step * (t / (count-ease))
	return {"foot":foot,"step":step,"action":action,"since":f-int(mark[0])}

static func face_toward(offset: Vector2) -> String:
	if absf(offset.x)>=absf(offset.y):
		return "left" if offset.x<0 else "right"
	return "up" if offset.y<0 else "down"

static func role_for_line(entry: Dictionary, cast: Dictionary) -> String:
	var key := str(entry.get("key",""))
	if key.is_empty():
		key=str(entry.get("name",""))
	if key=="mother" and cast.has("florist"):
		return "florist"
	if key=="boss" and cast.has("zy"):
		return "zy"
	if key=="lj" and cast.has("possessed"):
		return "possessed"
	if key in ["qs","qs2"] and cast.has("frost"):
		return "frost"
	if key=="偷羊小妖" and cast.has("beggar"):
		return "beggar"
	return FACE.get(key,key)

# In a group the closest listener is often not the person being addressed.
# Ranges use the original first line frame, including the questions, replies
# and the moment a speaker turns from one family member to another.
const EXCHANGES := {
	"part1":[
		[917,933,"zy","master"], [2755,2759,"yh","qs"], [2771,2797,"yh","elder"],
		[2947,2955,"father","qs"], [2959,2959,"elder","father"], [2963,2963,"father","qs"],
		[3019,3023,"yh","qs"], [3033,3037,"zy","qs"], [3120,3128,"elder","father"],
		[3174,3182,"yh","elder"], [3216,3220,"father","qs"], [3271,3271,"mother","zy"],
		[3275,3332,"mother","father"], [3336,3356,"qs","father"], [3393,3397,"yh","qs"],
		[3799,3815,"father","qs"], [3819,3839,"father","yh"], [3843,3851,"father","qs"],
	],
	"part2":[
		[1666,1713,"guard","lj"], [2111,2163,"attendant","hh"], [2197,2225,"attendant","qs"],
		[2229,2233,"qs","hh"], [3383,3402,"qs","lj"], [3440,3456,"lord","lj"],
		[4700,4712,"sage","court"], [4730,4744,"sage","qs"], [4842,4936,"qs","yx"],
		[4940,4964,"qs","wj"], [5108,5112,"dao","sage"], [5124,5124,"dao","court"],
		[5144,5185,"qs","dao"], [5394,5454,"dao","qs"], [5519,5560,"dao","qs"],
		[5571,5606,"qs","yx"], [5610,5610,"dao","qs"], [5618,5622,"dao","qs"],
		[5813,5813,"qs","father"], [5825,5853,"father","qs"], [6013,6041,"qs","florist"],
		[6050,6054,"yx","florist"], [6193,6193,"flame","frost"], [6197,6269,"yx","frost"],
		[6273,6285,"frost","flame"], [6289,6289,"frost","yx"],
	],
}

static func partner(who: String, cast: Dictionary, speaking: String, part: String, line: int) -> String:
	if who!=speaking and cast.has(speaking):
		return speaking
	if who==speaking:
		for pair: Array in EXCHANGES[part]:
			if line>=pair[0] and line<=pair[1]:
				if who==pair[2] and cast.has(pair[3]):
					return pair[3]
				if who==pair[3] and cast.has(pair[2]):
					return pair[2]
	var best := INF
	var person := ""
	for other: String in cast:
		if other==who or cast[other].action=="downed":
			continue
		var dist: float=cast[other].foot.distance_squared_to(cast[who].foot)
		if dist<best:
			person=other
			best=dist
	return person

static func play(figures: Variant, stage: Variant, shot: Array, entry: Dictionary) -> void:
	var occupied := {}
	var lake:bool=stage.part=="part1" and stage.root.frame>=1718 and stage.root.frame<=1939
	if not lake:
		figures.clear_turtle()
	if shot.is_empty():
		figures.finish(occupied,{})
		return
	# The source typewriter loops back through two frames before each stop.
	# Hold that mark so feet never reverse or advance once per syllable.
	var f := int(entry.get("init", stage.root.frame))
	if shot.size()>4:
		for child in stage.root.layers.values():
			if child.id==shot[4]:
				f=maxi(1,child.frame)
				break
	if lake:
		if not figures.turtle:
			figures.turtle=Lake.new()
			figures.add_child(figures.turtle)
		figures.turtle.update_at(figures,stage,f)
	var cast := {}
	for who: String in shot[3]:
		var mark := sample(shot[3][who],f)
		if not mark.is_empty():
			if lake and who=="yh" and Lake.on_back(f):
				mark.foot=Lake.course(f)
			cast[who] = mark
	var presented := entry
	if presented.is_empty():
		presented=figures.Movie.static_line_entry(stage)
	if presented.is_empty():
		presented=figures.Movie.previous_gaze(stage)
	var speaking := role_for_line(presented,cast)
	for who: String in cast:
		var key := who
		if who=="qs" and stage.part=="part2" and (f>=2455 or int(stage.root.fields.get("scen_e",1))==0):
			key = "qs2"
		var mark: Dictionary = cast[who]
		var target := partner(who,cast,speaking,stage.part,int(presented.get("init",f)))
		var face := "down" if target.is_empty() else face_toward(cast[target].foot-mark.foot)
		var moving: bool = entry.is_empty() and not mark.step.is_zero_approx()
		var pose: String = mark.action
		# The book scrolls for 244 child frames while the root is stopped.
		if stage.part=="part2" and f==1972:
			for child in stage.root.layers.values():
				if child.id==2650:
					pose="kneel" if child.frame<65 else ("item" if child.frame<172 else "bow")
		if moving:
			face = face_toward(mark.step)
			pose = ""
		elif pose in DIRECTIONS:
			if presented.is_empty() or target.is_empty():
				face=pose
			pose=""
		elif stage.part=="part2" and f==2037:
			for child in stage.root.layers.values():
				if child.id==2673:
					if child.frame>=204:
						pose="kneel"
					elif child.frame>=116 and child.frame<146:
						pose="hit"
		var puppet: Puppet = figures.pool.get(who)
		if puppet==null:
			puppet=Puppet.new()
			figures.add_child(puppet)
			figures.pool[who]=puppet
			puppet.role=who
		var data: Dictionary=figures.catalog.sprites[key]
		if puppet.key!=key:
			puppet.dress(key,figures.atlas(key),data,int(figures.catalog.padding),figures.elevation,figures.animations,figures.env_tint)
		var height: float=figures.unit*figures.canonical_height(key,data.group)
		var progress := -1.0
		var playing_flute := pose=="flute"
		if playing_flute:
			pose="pray"
			face="left"
		elif pose=="practice":
			var phase := fposmod(float(f-774)/28.0,1.0)
			pose = "attack" if phase<.72 else "guard"
			progress = phase/.72 if phase<.72 else (phase-.72)/.28
			face="right"
		# Same body, sole transform, contact shadow, turns and six-phase stride
		# as the controllable party. Stationary NPCs use their authored atlas.
		var walk: bool = data.has("walk_cycles")
		var wants_right := face=="right"
		var flip := false
		if not data.frames.has(face):
			if face=="left" and data.frames.has("right"):
				face="right"
				flip=true
			elif face=="right" and data.frames.has("left"):
				face="left"
				flip=true
			else:
				flip = face=="right"
				face = "idle" if data.frames.has("idle") else str(data.frames.keys()[0])
		if pose!="":
			flip = wants_right
		var point:Vector3=figures.on_ground(mark.foot)
		if lake and who=="yh" and Lake.aboard(f):
			if Lake.on_back(f):
				point=figures.turtle.deck()
				walk=false # carried, no stride on the swimming animal
			else:
				point.y=smoothstep(1809.,1824.,f)*(Lake.WATER+Lake.CROWN)
		puppet.place(point,height,face,1.0,flip,false,walk,stage.rate)
		puppet.offset(Vector3.ZERO,Color.WHITE,pose,progress)
		if playing_flute or puppet.has_node("Xiao"):
			_flute(puppet,playing_flute,height)
		occupied[who]=true
	figures.finish(occupied,{})

static func _flute(puppet: Puppet, enabled: bool, height: float) -> void:
	var instrument := puppet.get_node_or_null("Xiao") as Node3D
	if not enabled:
		instrument.visible=false
		return
	if not instrument:
		instrument=Node3D.new()
		instrument.name="Xiao"
		puppet.add_child(instrument)
		# Local units are pixels in the party's 256 x 192 pray cell.
		for part in [[0.,73.,2.6,"b37837"],[3.,3.,3.0,"ffe2a4"],[27.,3.,2.8,"a03e26"],[62.,3.,3.0,"ddbb6c"],[69.,4.,3.0,"422d1b"]]:
			var wood := CylinderMesh.new()
			wood.radial_segments=10
			wood.top_radius=part[2]
			wood.bottom_radius=part[2]
			wood.height=part[1]
			var section := MeshInstance3D.new()
			section.mesh=wood
			var finish := ShaderMaterial.new()
			finish.shader=preload("res://view/shaders/actor_prop.gdshader")
			finish.set_shader_parameter("tint",Color(part[3]))
			puppet.front_props.append(finish)
			section.material_override=finish
			section.position.y=-part[0]-part[1]*.5
			instrument.add_child(section)
	instrument.visible=true
	var unit := height/168.
	var plane := Basis(Vector3.RIGHT,-puppet._angle)
	instrument.transform=Transform3D(plane*Basis(Vector3.BACK,-.385)*unit,plane*Vector3(-19,118,15)*unit)
