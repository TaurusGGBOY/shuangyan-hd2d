extends SceneTree
## Isolated HD keyboard fixtures. Only the initial landing is placed; movement,
## refusal messages and transfers run through the live view and AS interpreter.
const View=preload("res://src/shared/source_view.gd")
var view := View.new()
var errors := 0
var checks := 0

func _initialize() -> void:
	AudioServer.set_bus_mute(0,true)
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=12:
			printerr("TERRAIN_FAIL ",reason)

func press(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode=code
	event.pressed=down
	view._input(event)

func walk(part: String, number: int, point: Vector2, phase: int, key: Key, ticks: int, extra:=KEY_NONE) -> Dictionary:
	if view.store==null or part!=view.stage.part:
		view.initialize(part,"user://terrain_walk_test/")
	view._last_live_map=-1
	view.elapsed=0.
	var stage := view.stage
	stage.start(86 if part=="part1" else 177)
	var r := stage.root
	r.fields.merge({"map_n":number,"map_x":point.x,"map_y":point.y,"jiaose":1,
		"scen":phase,"scen_e":1,"mou_con":"off","f":3,"talk_fn":0},true)
	stage.seek(r,534 if part=="part1" else 347)
	stage.flush()
	stage.step()
	var hero: View.Stage.Clip=r.named.rw
	check(view.in_exploration() and hero.local_transform().origin.is_equal_approx(point),"landing %s %d"%[part,number])
	if extra!=KEY_NONE:
		press(extra,true)
	press(key,true)
	var pos := point
	var first := point
	var message := ""
	var moved := 0
	for tick in ticks:
		view._process((1./stage.rate)/View.MOVE_SPEED_SCALE+0.000001)
		var p := hero.local_transform().origin
		if r.named.get("rw")!=hero or r.fields.map_n!=number or int(r.fields.get("sel_tp",0))!=0:
			break
		if tick==0:
			first=p
		check(p.distance_to(pos)<5.01,"jump %s %d %s -> %s"%[part,number,pos,p])
		if p!=pos:
			moved+=1
		pos=p
		if r.fields.get("core_talk","")!="":
			message=str(r.fields.core_talk)
			break
	press(key,false)
	if extra!=KEY_NONE:
		press(extra,false)
	check(stage.faults.is_empty(),"fault "+str(stage.faults.slice(0,2)))
	var result := {"last":pos,"first":first,"map":int(r.fields.map_n),"refusal":message,"steps":moved}
	print("SY_TERRAIN_WALK ",part,"/",number," ",point," phase=",phase," ",result)
	return result

func check_landing(number: int, point: Vector2, expected: Vector2, phase: int) -> void:
	var stage := view.stage
	stage.start(177)
	var r := stage.root
	r.fields.merge({"map_n":number,"map_x":point.x,"map_y":point.y,"jiaose":1,
		"scen":phase,"scen_e":1,"mou_con":"off","f":3,"talk_fn":0},true)
	stage.seek(r,347)
	stage.flush()
	view.live_input_active=false
	view.elapsed=0.
	check(view.wall_hit(point),"initial overlap")
	view._process(1./stage.rate+0.000001)
	var landed: Vector2=r.named.rw.local_transform().origin
	check(landed==expected and not view.wall_hit(landed),"landing adjustment "+str(landed))
	check(r.fields.map_n==number and r.fields.sel_tp==0,"no bounce")
	print("SY_LANDING ",number," ",point," -> ",landed)

func run() -> void:
	root.add_child(view)
	view.hd=true
	view.set_process(false)
	var town := walk("part1",15,Vector2(418,211),0,KEY_A,110)
	check(town.map==14,"town west")
	var bridge := walk("part1",3,Vector2(33,235),6,KEY_D,65)
	check(bridge.map==24,"narrow path east")
	var back := walk("part1",3,Vector2(226,235),6,KEY_A,60)
	check(back.map==2,"narrow path west")
	var slide := walk("part1",3,Vector2(120,235),6,KEY_D,10,KEY_W)
	check(slide.last.x>140 and slide.last.y==235,"two held directions slide along the bank")
	var single := walk("part1",3,Vector2(120,235),6,KEY_W,10)
	check(single.last==Vector2(120,235),"single key does not drift along the bank")
	var hidden := walk("part2",13,Vector2(130,330),2,KEY_S,25)
	check(hidden.map==13 and hidden.last.y<=344.,"inactive exit")
	# A held direction commits one more AS step on release. Neither
	# that step nor a series of taps should walk past the closed edge.
	view._process(1./view.stage.rate+0.000001)
	for i in 3:
		press(KEY_S,true)
		view._process((1./view.stage.rate)/View.MOVE_SPEED_SCALE+0.000001)
		press(KEY_S,false)
		view._process(1./view.stage.rate+0.000001)
		var r := view.stage.root
		check(r.named.rw.fields._y<=344. and r.named.qs_shw.fields._y==r.named.rw.fields._y-33.,"release stays in view")
	var active := walk("part2",13,Vector2(130,330),6,KEY_S,25)
	check(active.map==12,"south contact")
	var locked := walk("part2",13,Vector2(130,330),8,KEY_S,25)
	check(locked.map==13 and locked.refusal!="","scripted refusal")
	var deep := walk("part2",26,Vector2(107,277),6,KEY_S,35)
	check(deep.map==25,"off-screen contact")
	var spawn := walk("part2",19,Vector2(262,6),9,KEY_S,3)
	check(spawn.first.y<=11 and spawn.last.y>6,"high spawn")
	check_landing(8,Vector2(15,200),Vector2(15,205),0)
	check_landing(19,Vector2(477,352),Vector2(477,337),9)
	var edge := walk("part1",15,Vector2(418,211),0,KEY_D,80)
	check(edge.last.x<=492. and edge.map==15,"east wall")
	if not await view.rack.drain():
		errors+=1
	view.queue_free()
	await process_frame
	await process_frame
	print("SY_TERRAIN_WALK checks=",checks," errors=",errors)
	quit(1 if errors else 0)
