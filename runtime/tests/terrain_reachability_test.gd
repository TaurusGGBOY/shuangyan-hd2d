extends SceneTree
## Replay source keys from real entry points to every live normal-map contact.
## Set only the start, scen and scen_e before map load. Gameplay throughout
## each path uses AS movement, with the HD stage edge correction enabled.
const View = preload("res://src/shared/source_view.gd")
const Stage = preload("res://src/shared/sy_stage.gd")
const Markers = preload("res://view/sy_portal_markers.gd")
const DIR := [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]
const NAMES := ["Up","Right","Down","Left"]
const CODES := [38,39,40,37]
var view := View.new()
var stage: Stage
var scenes: Dictionary
var observed := {}
var blocked := {}
var count := 0
var excluded := 0
var failed := 0
var seen := 0
var steps := 0
var landings := 0
var corrections := {}

func _initialize() -> void:
	AudioServer.set_bus_mute(0,true)
	run.call_deferred()

func land(n: int, p: Vector2, phase: Vector2i) -> Stage.Clip:
	stage.start(86 if stage.part=="part1" else 177)
	var r := stage.root
	r.fields.merge({"map_n":n,"map_x":p.x,"map_y":p.y,"scen":phase.x,"scen_e":phase.y,
		"jiaose":1,"talk_fn":0,"f":3,"mou_con":"off"},true)
	stage.seek(r,534 if stage.part=="part1" else 347)
	stage.flush()
	view._nudge_spawn_out_of_wall(r.named.rw)
	var landed: Vector2=r.named.rw.local_transform().origin
	if landed!=p:
		var key := "%s/map/%d"%[stage.part,n]
		if not corrections.has(key):
			corrections[key]=[]
		var change := [[p.x,p.y],[landed.x,landed.y]]
		if not corrections[key].has(change):
			corrections[key].append(change)
			print("ADJUST ",JSON.stringify({"key":key,"from":change[0],"to":change[1]}))
	stage.step()
	return r.named.bj_d

func phases(door: Stage.Clip, key: String) -> Array:
	var r := stage.root
	var options := {}
	var preferred: Array=observed.get(key+"/"+str(int(door.instance.depth)),[])
	for scen in (16 if stage.part=="part1" else 24):
		for e in (1 if stage.part=="part1" else 4):
			r.fields.merge({"scen":scen,"scen_e":e},true)
			if Markers.status(stage,door)!="open":
				continue
			var active := []
			for other in r.named.bj_d.layers.values():
				if other.id==door.id and Markers.status(stage,other)=="open":
					active.append(other.instance.depth)
			if not options.has(active):
				options[active]=Vector2i(scen,e)
	return preferred+options.values().filter(func(p): return not p in preferred)

func starts(n: int) -> Array:
	var points := []
	var isolated := []
	for item in stage.read_table(stage.part,"portals"):
		if item.name!="map_n" or item.value!=n:
			continue
		if item.sprite==757 and item.depth in scenes["part2/map/%d"%item.frame].excluded_exit_depths:
			continue
		var f: Dictionary=item.fields
		if not f.has("map_x") or not f.has("map_y"):
			continue
		if not f.map_x is Dictionary and not f.map_y is Dictionary:
			var p := Vector2(f.map_x,f.map_y)
			if item.sprite==757 and int(item.frame) in [3,4,40]:
				isolated.append(p)
			elif not points.has(p):
				points.append(p)
	# The source includes three normal frames without inbound transitions.
	# These are explicit isolated fixtures, never counted as real entrances.
	if stage.part=="part2" and n in [3,4,40]:
		points.append(Vector2(250,225))
	if n==65: # 64/201 carries over y. Value seen in the continuous campaign.
		points.append(Vector2(23,210))
	# Test old isolated-frame landings but prefer normal entries for walks.
	for p in isolated:
		if not points.has(p):
			points.append(p)
	return points

func path_to(door: Stage.Clip, bg: Stage.Clip) -> Array:
	var hero: Stage.Clip=stage.root.named.rw
	var pos := hero.local_transform().origin
	var body := stage.bounds(hero)
	body.position-=pos
	var hit := Markers.contact(stage.bounds(door),body)
	var avoid := []
	for other in bg.layers.values():
		if other!=door and other.id==door.id and Markers.status(stage,other)=="open":
			avoid.append(Markers.contact(stage.bounds(other),body))
	var todo := {0:[pos]}
	var previous := {pos:-1}
	var target := hit.get_center()
	var limits := Rect2(8,24,484,320).expand(pos)
	var extra := Rect2(0,0,500,350).merge(hit)
	while not todo.is_empty():
		var priority: int=todo.keys().min()
		var p: Vector2=todo[priority].pop_back()
		if todo[priority].is_empty():
			todo.erase(priority)
		if hit.has_point(p) and p!=pos:
			var result := []
			while p!=pos:
				var move: int=previous[p]
				result.push_front(move)
				p-=DIR[move]*5
			return result
		if p!=pos and avoid.any(func(rect):return rect.has_point(p)):
			continue
		for i in 4:
			var q: Vector2=p+DIR[i]*5
			if previous.has(q) or not extra.has_point(q):
				continue
			if not limits.has_point(q):
				var front := q.clamp(limits.position,limits.end)
				if not hit.has_point(q) and front.distance_squared_to(hit.get_center())<q.distance_squared_to(hit.get_center()):
					continue
			var probe: Vector2=q+DIR[i]*5
			if not blocked.has(probe):
				blocked[probe]=view.wall_hit(probe)
			if blocked[probe]:
				continue
			previous[q]=i
			var h := roundi(q.distance_to(target))
			if not todo.has(h):
				todo[h]=[]
			todo[h].append(q)
	return []

func replay(path: Array, door: Stage.Clip, bg: Stage.Clip) -> Vector2:
	var r := stage.root
	var hero: Stage.Clip=r.named.rw
	var index := 0
	while index<path.size():
		var i: int=path[index]
		if not stage.keypress(NAMES[i],CODES[i]):
			return Vector2.INF
		var frame := bg.frame
		while index<path.size() and path[index]==i:
			var previous := hero.local_transform().origin
			stage.step()
			view.try_corner_slide(previous,hero)
			view.clamp_live_rw(hero,frame,previous)
			index+=1
			if r.named.get("bj_d")!=bg or r.fields.get("sel_tp",0)!=0:
				return Vector2.INF
			if stage.hit_test(door,[hero]):
				stage.keypress(NAMES[i],CODES[i],false)
				steps+=index
				return hero.local_transform().origin
		stage.keypress(NAMES[i],CODES[i],false)
		# The first tick turns. The last step is committed on release.
		var last := hero.local_transform().origin
		stage.step()
		view.clamp_live_rw(hero,frame,last)
		if stage.hit_test(door,[hero]):
			steps+=index
			return hero.local_transform().origin
	return Vector2.INF

func test_door(key: String, n: int, depth: int, points: Array, options: Array) -> void:
	# Run the same search for excluded scripts. A newly reachable doorway
	# must no longer be silently suppressed by the renderer.
	var hidden: bool=depth in scenes[key].excluded_exit_depths.map(func(x): return int(x))
	if hidden:
		excluded+=1
	else:
		count+=1
	var attempts := 0
	for phase in options:
		blocked.clear()
		for start in points:
			var bg := land(n,start,phase)
			var door: Stage.Clip=bg.layers[depth]
			if Markers.status(stage,door)!="open":
				continue
			var path := path_to(door,bg)
			if path.is_empty():
				continue
			attempts+=1
			var before := steps
			var p := replay(path,door,bg)
			if p.is_finite():
				var r := stage.root
				stage.keypress("Left",37)
				stage.step()
				stage.keypress("Left",37,false)
				if int(r.fields.get("sel_tp",0))==0 and r.fields.map_n==n and r.named.get("bj_d")==bg:
					continue
				if hidden:
					printerr("REACH_FAIL excluded contact is reachable ",key,"/",depth)
					failed+=1
					return
				print("REACH ",JSON.stringify({"key":key,"depth":depth,"phase":[phase.x,phase.y],
					"start":[start.x,start.y],"touch":[snappedf(p.x,.01),snappedf(p.y,.01)],"steps":steps-before}))
				return
	if hidden:
		print("EXCLUDED ",key,"/",depth," phases=",options," paths=",attempts)
		return
	failed+=1
	printerr("REACH_FAIL ",key,"/",depth," starts=",points," phases=",options," paths=",attempts)

func run() -> void:
	scenes=JSON.parse_string(FileAccess.get_file_as_string("res://data/world3d_layouts.json")).scenes
	# When supplied, prefer states captured in the campaign, then try
	# other open branches. Running the test alone only requires game data.
	var args := OS.get_cmdline_user_args()
	if args.size()>0:
		for c in JSON.parse_string(FileAccess.get_file_as_string(args[0])):
			for d in c[-1]:
				if c[-1][d] in ["lock","off"]:
					continue
				var tag: String=c[0]+"/"+d
				if not observed.has(tag):
					observed[tag]=[]
				observed[tag].append(Vector2i(c[2],c[3]))
	root.add_child(view)
	view.hd=true
	view.set_process(false)
	for part in ["part1","part2"]:
		view.initialize(part,"user://terrain_walk_test/")
		view.live_input_active=true
		stage=view.stage
		for key: String in scenes:
			if not key.begins_with(part+"/map/"):
				continue
			var n := int(key.get_slice("/",2))
			var points := starts(n)
			for start in points:
				var bg0 := land(n,start,Vector2i(0,1))
				var landing: Vector2=stage.root.named.rw.local_transform().origin
				var clear := false
				for d in DIR:
					if not bg0.named.has("don") or not stage.contains(bg0.named.don,landing+10*d):
						clear=true
				if not clear or landing.distance_to(start)>15. or (bg0.named.has("don") and stage.contains(bg0.named.don,landing)):
					printerr("SPAWN_FAIL ",key," ",start," landed=",landing," free=",clear)
					failed+=1
				landings+=1
			var bg := land(n,points.front() if points else Vector2(250,176),Vector2i(0,1))
			var doors := {}
			for door in bg.layers.values():
				if door.id!=(193 if part=="part1" else 277):
					continue
				var options := phases(door,key)
				if not options.is_empty():
					doors[int(door.instance.depth)]=options
			for depth in doors:
				test_door(key,n,depth,points,doors[depth])
			seen+=1
		if not stage.faults.is_empty():
			failed+=1
			printerr("STAGE_FAIL ",stage.faults.slice(0,3))
	if not await view.rack.drain():
		failed+=1
	view.queue_free()
	await process_frame
	await process_frame
	print("SY_TERRAIN_REACH maps=",seen," contacts=",count," excluded=",excluded," landings=",landings," steps=",steps," errors=",failed)
	quit(1 if failed else 0)
