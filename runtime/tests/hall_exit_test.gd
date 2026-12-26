extends "res://tests/terrain_walk_test.gd"
## The AS-only route bypasses the HD edge clamp. Use the real viewport and
## movement ticks here, including the otherwise missed climb back down.
func run() -> void:
	root.add_child(view)
	view.hd=true
	view.set_process(false)
	view.initialize("part1","/tmp/codextmp/sy-hall-%d"%OS.get_process_id())
	for pair in [[KEY_RIGHT,KEY_DOWN],[KEY_S,KEY_D]]:
		var s:=view.stage
		s.start(86)
		var r:=s.root
		r.fields.merge({"map_n":19,"map_x":357,"map_y":227,"jiaose":1,
			"f":1,"scen":5,"sel_tp":0,"mou_con":"off","talk_fn":0,"temp_v1":0,"temp_v2":0},true)
		s.seek(r,534)
		s.flush()
		s.step()
		s.step()
		check(r.fields.get("word_lab")=="lab_ta8","father in range")
		for i in 30:
			press(KEY_SPACE,true)
			press(KEY_SPACE,false)
			if not r.named.has("a_talk_dat"):
				break
		check(r.fields.scen==6 and view.in_exploration(),"father sets phase six")
		for k in pair:
			press(k,true)
		var pos:=Vector2(357,227)
		for i in 154:
			view._process(1./(s.rate*View.MOVE_SPEED_SCALE)+.000001)
			if r.fields.map_n!=19:
				break
			var foot:Vector2=r.named.rw.local_transform().origin
			check(not view.wall_hit(foot) and foot.distance_to(pos)<=5.01,"no jump/wall "+str(foot))
			pos=foot
		for k in pair:
			press(k,false)
		check(r.fields.map_n==24,"missed gate "+str(pos))
		for i in 14:
			view._process(1./s.rate+.000001)
		check(r.named.bj_d.frame==24 and r.named.rw.local_transform().origin==Vector2(468,306),"no rebound")
		check(s.faults.is_empty(),"AS error")
		print("HALL ",pair," contact=",pos," map=",r.fields.map_n," scen=",r.fields.scen)
	for y in [327,332,337,340,342,344,347,352]:
		var result:=walk("part1",19,Vector2(437,y),6,KEY_D,40)
		check(result.map==24,"outgoing lane "+str(y))
	check(walk("part1",19,Vector2(477,352),5,KEY_A,10).map==19,"enter without rebound")
	check(walk("part1",19,Vector2(462,337),6,KEY_W,12).map==19,"retreat from steps")
	check(await view.rack.drain(),"drain")
	view.queue_free()
	await process_frame
	await process_frame
	print("SY_HALL checks=",checks," errors=",errors)
	quit(1 if errors else 0)
