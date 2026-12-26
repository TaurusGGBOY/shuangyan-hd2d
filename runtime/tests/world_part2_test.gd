extends SceneTree
const Stage = preload("res://src/shared/sy_stage.gd")
var stage := Stage.new()
var checks := 0
var errors := 0
var probes := []

func check(value: bool, label: String) -> void:
	checks+=1
	if not value:
		errors+=1
		if errors<=10:
			printerr("FAIL ",label," frame=",stage.root.frame)

func place_at(clip: Stage.Clip, p: Vector2) -> void:
	clip.fields._x=p.x
	clip.fields._y=p.y

func record(clip: Stage.Clip, args: Array) -> bool:
	probes.append([clip.instance.get("name"),args[0],args[1]])
	return false

func historical_probes() -> void:
	var r := stage.root
	var scene: Stage.Clip = r.named.zd_map
	var hero: Stage.Clip = r.named.rw
	stage.hit_query=record
	r.fields.mou_con="off"
	for n in range(1,7):
		stage.seek(scene,n)
		stage.flush()
		check(scene.named.has("wp2")==(n<=4) and not scene.named.has("wp3"),"objects "+str(n))
		for f in [3,4]:
			place_at(hero,Vector2(150,120))
			r.fields.f=f
			probes.clear()
			stage.run("frame_360/DoAction.as")
			stage.flush()
			var don := ["don",150.0,128.0] if f==3 else ["don",138.0,120.0]
			check(probes.has(don),"wall "+str(probes))
			check(probes.has(["wp2",158.0,120.0])==(n<=4),"wp2 "+str(probes))
			check(hero.local_transform().origin==(Vector2(150,125) if f==3 else Vector2(145,120)),"step")
	stage.hit_query=stage.hit_test

func enter_zone() -> void:
	stage.start()
	var r := stage.root
	stage.rng.seed=3248
	for i in 240:
		if r.frame==132:
			break
		stage.step()
	check(stage.button_event(r.layers.get(62),"release"),"start lower")
	for i in 2200:
		if r.frame==348:
			break
		if i%5==0:
			stage.keypress("Space")
		stage.step()
	check(r.fields.get("qs_min_lif")==45,"initial life")
	var door: Stage.Clip = r.named.bj_d.layers[4]
	place_at(r.named.rw,stage.bounds(door).get_center())
	stage.keypress("Down",40)
	stage.step()
	stage.keypress("Down",40,false)
	for i in 32:
		if r.frame==359:
			break
		stage.step()
	check(r.frame==359 and r.fields.bmap_n==1,"enter zone")

func chase() -> void:
	var r := stage.root
	var v := r.fields
	var hero: Stage.Clip = r.named.rw
	var enemy: Stage.Clip = r.named.gw1
	var driver := "DefineSprite_1349/frame_1/DoAction.as"
	place_at(hero,Vector2(146,40))
	place_at(enemy,Vector2(326,40))
	stage.run(driver,Stage.Clip.new())
	check(enemy.fields._x==326,"180 not in range")
	var moved := 0
	for direction in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var found := false
		for y in range(40,300,25):
			for x in range(50,450,25):
				var p := Vector2(x,y)
				var distance := 10 if direction.y else 15
				if stage.contains(r.named.zd_map.named.don,p+direction*distance):
					continue
				place_at(hero,p+direction*40)
				place_at(enemy,p)
				stage.run(driver,Stage.Clip.new())
				stage.flush()
				check(enemy.local_transform().origin==p+direction*3,"pursuit "+str(direction))
				moved+=1
				found=true
				break
			if found:
				break
	check(moved==4,"four headings")
	place_at(enemy,hero.local_transform().origin)
	stage.run(driver,Stage.Clip.new())
	stage.flush()
	check(r.frame==362 and v.del_n==1 and v.back_tp==2,"contact")
	check(v.ema_n==4 and v.emb_n==1 and v.emc_n==4 and v.bat_bj_n==2,"lineup")
	check(v.rw_x==hero.fields._x and v.rw_y==hero.fields._y,"position saved")
	var buttons := {375:1944,376:2000,469:2261,474:2283}
	for i in 2500:
		if r.frame in [359,497]:
			break
		if not r.playing:
			var id: int = buttons.get(r.frame,0)
			if r.frame==380:
				id=2033 if v.ema_del==0 else 2035
			if id:
				for obj in r.layers.values():
					if obj.id==id:
						check(stage.button_event(obj,"press"),"attack "+str(id))
						break
		stage.step()
	check(stage.visited.has(469) and v.get("qs_exp")==60 and v.get("qs_lev")==1,"60 exp threshold "+str([v.get("qs_exp"),v.get("qs_lev"),v.get("qs_min_lif")]))
	check(r.frame==359 and r.named.gw1.fields._x==9999 and r.named.gw1.fields._y==9999,"removed")
	check(r.frame==359 and r.named.gw2.fields._x==52 and r.named.gw2.fields._y==372,"other monster retained")

func fortieth() -> void:
	stage.start()
	var r := stage.root
	var v := r.fields
	v.merge({"map_n":40,"map_x":250,"map_y":170,"sel_tp":1,"muc2":7,"muc":7,"jiaose":1,"f":3})
	stage.seek(r,344)
	stage.flush()
	check(v.muc2==7 and r.named.bj_d.frame==40 and r.named.bj_d.named.don.id==533,"40 cue retained")
	for c in r.named.bj_d.layers.values():
		if c.instance.has("events"):
			place_at(r.named.rw,stage.bounds(c).get_center())
			stage.step()
			break
	check(v.map_n==41 and v.map_x==95 and v.map_y==229,"exit 41")

func _init() -> void:
	stage.load_part("part2")
	fortieth()
	enter_zone()
	chase()
	if stage.root.frame==359:
		historical_probes()
	check(stage.faults.is_empty(),str(stage.faults))
	print("SY_WORLD_P2 checks=",checks," errors=",errors)
	quit(1 if errors else 0)
