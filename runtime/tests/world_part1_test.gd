extends SceneTree
const Stage = preload("res://src/shared/sy_stage.gd")
var stage := Stage.new()
var errors := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func position() -> Vector2:
	return stage.root.named.rw.local_transform().origin

func spawn(map: int, pos: Vector2, party := 3) -> void:
	stage.start(86)
	stage.root.fields.merge({"map_n":map,"map_x":pos.x,"map_y":pos.y,"jiaose":party,
		"scen":1,"f":4,"talk_fn":0,"mou_con":"off"},true)
	stage.seek(stage.root,534)
	stage.flush()
	stage.step()

func follow() -> void:
	spawn(15,Vector2(418,211))
	var root_clip := stage.root
	var history := []
	for i in 8:
		history.append(position())
	var facing := []
	var layered := {}
	var moved := 0
	for n in [4,1,3,1,2]:
		var code: int = [0,38,39,40,37][n]
		var key: String = ["","Up","Right","Down","Left"][n]
		stage.keypress(key,code)
		stage.step()
		for i in 12:
			if i==11:
				stage.keypress(key,code,false)
			var old := position()
			var offset: Vector2 = [Vector2.ZERO,Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT][n]
			var blocked := stage.contains(root_clip.named.bj_d.named.don,old+offset*10)
			stage.step()
			check(position()==(old if blocked else old+offset*5),"step "+str(n))
			if position()!=old:
				moved+=1
			history.pop_front()
			history.append(position())
			facing.append(n)
			check(root_clip.named.qs_shw.local_transform().origin==position()+Vector2(0,-33),"leader")
			for k in ["yh_shw","yh2_shw"]:
				check(root_clip.named[k].local_transform().origin==history[0]+Vector2(0,-33),"trail "+k)
			var above: bool = history[0].y>position().y
			check(root_clip.named.yh2_shw.fields.get("_visible")==above,"layer order")
			layered[above]=true
			if facing.size()>=7:
				check(root_clip.fields.get("temp_f8")==facing[-7],"facing")
		check(root_clip.frame==535,"idle")
	check(layered.size()==2 and moved>10,"two layer orders "+str([moved,layered]))

func mouse_and_exit() -> void:
	spawn(15,Vector2(418,211),2)
	stage.cursor=Vector2(320,212)
	var b: Variant = stage.root.layers[190]
	check(stage.button_event(b,"press"),"mouse press")
	for i in 4:
		stage.step()
	check(position()==Vector2(403,211),"mouse left "+str(position()))
	check(stage.button_event(b,"release"),"release")
	check(stage.root.frame==535,"mouse idle")
	var zone: Variant = stage.root.named.bj_d.layers[111]
	var enter := stage.bounds(zone).get_center()
	var rw: Variant = stage.root.named.rw
	rw.fields._x=enter.x
	rw.fields._y=enter.y
	stage.keypress("Left",37)
	stage.step()
	stage.keypress("Left",37,false)
	for i in 22:
		stage.step()
	check(stage.root.frame==535 and stage.root.named.bj_d.frame==14 and position()==Vector2(484,280),"exit via fade "+str([stage.root.frame,stage.root.named.bj_d.frame,position()]))

func portals() -> int:
	var count := 0
	for p in stage.read_table("part1","portals"):
		if p.sprite!=466 or p.name!="map_n":
			continue
		spawn(int(p.frame),Vector2(0,0))
		var r := stage.root
		var door: Variant = r.named.bj_d.layers[int(p.depth)]
		var center := stage.bounds(door).get_center()
		var ok := false
		# Some pairs of branches have identical landing coordinates.
		var flag_cases := {"12/9":1,"12/16":2,"14/19":6,"14/26":0,"20/7":4,"20/16":0}
		var tag := "%d/%d" % [p.frame,p.line]
		for flag in range(15):
			if p.depth==111 and flag_cases.get(tag,flag)!=flag:
				continue
			r.fields.merge({"talk_fn":0,"word_lab":"","scen":flag,"map_n":p.frame,"map_x":-1,"map_y":-1,"sel_tp":0,"temp_v1":0,"temp_v2":0},true)
			r.named.rw.fields._x=center.x
			r.named.rw.fields._y=center.y
			stage.run(p.source,door)
			stage.flush()
			if r.fields.sel_tp!=p.fields.sel_tp or r.fields.map_n!=p.value:
				continue
			if p.fields.sel_tp==1 and (r.fields.map_x!=p.fields.map_x or r.fields.map_y!=p.fields.map_y):
				continue
			if p.depth==111 and tag in ["12/9","12/16","20/7","20/16"]:
				var expected: String = {"12/9":"lab_ta2","20/7":"lab_ta11"}.get(tag,"")
				check(r.fields.word_lab==expected and r.fields.talk_fn==int(expected!=""),"dialogue "+tag)
			ok=true
			break
		check(ok,"portal "+str([p.frame,p.depth,p.value,p.line]))
		if ok:
			count+=1
	return count

func _init() -> void:
	stage.load_part("part1")
	follow()
	mouse_and_exit()
	var count := portals()
	check(count==78,"portal count")
	check(stage.faults.is_empty(),str(stage.faults))
	print("SY_WORLD_P1 checks=",checks," branches=",count," errors=",errors)
	quit(1 if errors else 0)
