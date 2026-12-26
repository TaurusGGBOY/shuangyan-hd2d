extends SceneTree
## Compare the read-only projection against the actual SWF contact program
## in isolation. This tests every scenario branch, not travel from a spawn.
const Stage = preload("res://src/shared/sy_stage.gd")
const Portals = preload("res://view/sy_portal_markers.gd")
var stage := Stage.new()
var checks := 0
var failures := 0
var clips := 0
var active := 0
var excluded := 0
var states := 0

func check(ok: bool, reason: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=12:
			printerr("PORTAL_FAIL ",reason)

func test_door(key: String, row: Dictionary, door: Stage.Clip) -> void:
	clips+=1
	var r := stage.root
	var hero: Stage.Clip=r.named.rw
	var center := stage.bounds(door).get_center()
	var label := key+"/"+str(int(door.instance.depth))
	hero.fields.merge({"_x":center.x,"_y":center.y},true)
	check(stage.hit_test(door,[hero]),label+" contact")
	var original := r.fields.duplicate()
	var targets := {}
	var open := false
	for scen in (16 if stage.part=="part1" else 24):
		for e in (1 if stage.part=="part1" else 4):
			r.fields.merge({"scen":scen,"scen_e":e,"sel_tp":0,"core_talk":"","talk_fn":0},true)
			var runs := stage.runs
			var before := r.fields.duplicate()
			var state := Portals.status(stage,door)
			check(stage.runs==runs and r.fields==before,label+" no writes")
			for event in door.instance.get("events",[]):
				stage.run(event,door)
			states+=1
			var mode := int(r.fields.sel_tp)
			var expected := "open" if mode else ("locked" if r.fields.core_talk!="" else "")
			check(state==expected,label+" "+str([scen,e,expected,state]))
			if mode:
				open=true
				var field := "bmap_num" if stage.part=="part1" else "bmap_n"
				var dest: String=["","map_n",field,"mov_n"][mode]
				targets[dest+"="+str(int(r.fields[dest]))]=true
	r.fields=original
	if open:
		active+=1
	var ignored: bool=door.instance.depth in row.get("excluded_exit_depths",[])
	if ignored:
		excluded+=1
		check(open,label+" excluded only actual transfer scripts")
	print("PORTAL_DOOR ",label," ",targets.keys()," excluded=",ignored)

func check_owners() -> void:
	# In field 4, pickup wp2 shares its depth with the frame number. The
	# old extractor also attached the exit action and the frame action.
	for timeline in stage.timelines.values():
		for change in timeline.changes.values():
			for clip in change[1]:
				for event: String in clip.get("events",[]):
					var owner := "PlaceObject2_%d_%d"%[clip.id,clip.depth]
					check(event.get_base_dir().get_file()==owner,"wrong event owner "+event)

func check_approach(map: Stage.Clip, row: Dictionary) -> void:
	# Field 2 scrolls immediately before entry. The last row of the previous
	# page already touches the effective activation rectangle.
	for page in [Vector2(-488,-680),Vector2(-488,-1020)]:
		map.fields.merge({"_x":page.x,"_y":page.y},true)
		var result := Portals.collect(stage,map,row)
		check(result.size()==1 and result[0].depth==13 and result[0].state=="open","field 2 "+str(page))
		if result.is_empty():
			continue
		var hero: Stage.Clip=stage.root.named.rw
		var rect := stage.bounds(hero)
		rect.position-=stage.global_matrix(hero).origin
		var matrix := stage.global_matrix(map)
		var center := matrix*Portals.anchor(result[0].box,rect,matrix,row)
		check(Portals.PLAY_AREA.grow(-12.).has_point(center),"field 2 aperture "+str(center))
		if page.y==-680.:
			check(Portals.direction(result[0].box.get_center())==Vector2.DOWN,"field 2 scroll arrow")

func _init() -> void:
	var scenes: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/world3d_layouts.json")).scenes
	var visited := 0
	for part in ["part1","part2"]:
		stage.load_part(part)
		check_owners()
		stage.start() # install frame 1 AS functions before individual seeks
		for key: String in scenes:
			if not key.begins_with(part+"/"):
				continue
			var field := "/field/" in key
			var n := int(key.get_slice("/",2))
			var row: Dictionary=scenes[key]
			stage.start(86 if part=="part1" else 177)
			var r := stage.root
			r.fields.merge({"map_n":n,"map_x":250,"map_y":176,"scen":0,"scen_e":1,"jiaose":1,
				"talk_fn":0,"f":3,"mou_con":"off","bmap_n":n,"rw_x":240,"rw_y":195,
				"bmap_x":0,"bmap_y":0,"del_n":0},true)
			if field:
				for i in range(1,10):
					r.fields["gw%d_x"%i]=9999
					r.fields["gw%d_y"%i]=9999
					r.fields["gw%d_n"%i]=1
			stage.seek(r,358 if field else (534 if part=="part1" else 347))
			stage.flush()
			var map: Stage.Clip=r.named["zd_map" if field else "bj_d"]
			visited+=1
			check(map.frame==n,key+" correct timeline")
			for door: Stage.Clip in map.layers.values():
				if door.id==(193 if part=="part1" else 277):
					test_door(key,row,door)
				else:
					for event in door.instance.get("events",[]):
						check(not "_root.sel_tp" in str(stage.actions[event]),key+" missing symbol "+event)
			if field:
				check(Portals.collect(stage,map,row).is_empty(),key+" no distant beacons on entrance page")
				if n==2:
					check_approach(map,row)
		check(stage.faults.is_empty(),str(stage.faults.slice(0,4)))
	check(visited==116 and clips==275 and active==252,"scene and contact inventory")
	print("SY_PORTAL_MARKERS scenes=",visited," contacts=",clips," transitions=",active,
		" excluded=",excluded," cases=",states," checks=",checks," errors=",failures)
	quit(1 if failures else 0)
