extends SceneTree
const Stage = preload("res://src/shared/sy_stage.gd")
const Director = preload("res://view/sy_battle_director.gd")
const Figures = preload("res://view/figures.gd")
const Preview = preload("res://view/environment_preview.gd")
const Puppet = preload("res://view/sy_puppet_3d.gd")
const Anim = preload("res://view/sy_char_anim.gd")
const Battle = preload("res://view/battle.gd")
var checks := 0
var errors := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		if errors<12:
			printerr("FAIL ",message)

func encounter(stage: Stage, first: int, monster: int, move: int) -> void:
	var upper := stage.part=="part1"
	stage.start(86 if upper else 177)
	for i in 40:
		stage.step()
	var f := stage.root.fields
	f.merge({"jiaose":3,"jiaose2":1,"scen_e":1,"talk_fn":0,"bat_bj_n":2,
		"qs_act":move,"yh_act":move,"qs_obj":2,"yh_obj":2,"qs_n_cd":8,"qs_end_dd":18,
		"qs_end_fd":2,"qs_end_cd":8,"yh_end_dd":8,"yh_end_fd":27,"yh_end_cd":1},true)
	for slot in ["ema","emb","emc"]:
		f[slot+"_n"]=monster if slot=="emb" else 3
		f[slot+"_n_lif"]=1
		f[slot+"_del"]=0
	for frame in ([745,746] if first>700 else [553 if upper else 373]):
		stage.seek(stage.root,frame)
		stage.flush()
	for slot in ["ema","emb","emc"]:
		f[slot+"_n_lif"]=150
		f[slot+"_obj"]=1
		f[slot+"_n_dd"]=20
	# Allow entrance clips to finish before dispatching the action.
	for i in 30:
		stage.step()
	stage.root.playing=true
	f.qs_min_lif=20 if move==21 else 150
	if move>=11:
		f.qs_obj=1
	f.yh_min_lif=150
	stage.seek(stage.root,first)
	stage.flush()

var folder := "/tmp/codextmp/a4-synth-"+str(OS.get_process_id())
var bank: Anim
var catalog: Dictionary


func make_sheets() -> void:
	DirAccess.make_dir_recursive_absolute(folder+"/anim")
	DirAccess.make_dir_recursive_absolute(folder+"/relief/anim")
	var manifest := {}
	for id in ["qs_attack","qs_cast","qs_idle","qs_hit","qs_guard","qs_dodge","qs_item","qs_victory",
			"yh_attack","yh_cast","lj_attack","lj_cast","wolf_attack","snake_attack","vine_attack","zy_attack","lord_attack","possessed_attack"]:
		var cols := 4 if id in ["qs_attack","qs_cast","yh_attack","yh_cast","lj_attack","lj_cast"] else 2
		var sheet := Image.create_empty(16*cols,32,false,Image.FORMAT_RGBA8)
		var relief := Image.create_empty(16*cols,32,false,Image.FORMAT_RGBA8)
		var pivots := []
		for i in cols*2:
			var box := Rect2i(i%cols*16+2,i/cols*16+1,12,11)
			sheet.fill_rect(box,Color8(30+i*24,192,64))
			relief.fill_rect(box,Color8(128,128,255,100+i))
			pivots.append(6+i%3)
		check(sheet.save_png(folder+"/anim/"+id+".png")==OK,"write fixture")
		if id=="qs_attack":
			check(relief.save_png(folder+"/relief/anim/"+id+"_relief.png")==OK,"write relief")
		manifest[id]={"frames":2*cols,"cols":cols,"rows":2,"cell_w":16,"cell_h":16,"fit":11,
			"pivots":pivots,"contact_frame":5 if cols==4 else 2,"fps":6 if id=="qs_idle" else 12}
	var file := FileAccess.open(folder+"/anim/manifest.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	bank = Anim.new(folder)
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_sprites.json"))


func clean_sheets() -> void:
	for id in bank.info:
		DirAccess.remove_absolute(folder+"/anim/"+id+".png")
	for suffix in ["/anim/manifest.json","/relief/anim/qs_attack_relief.png","/relief/anim","/relief","/anim",""]:
		check(DirAccess.remove_absolute(folder+suffix)==OK,"clean "+suffix)


func slicing() -> void:
	var baked := ResourceLoader.exists("res://models/".path_join("sy_cast_relief.glb"))
	check((bank.carrier is QuadMesh)!=baked,"mesh import or subdivided fallback")
	for id in bank.info:
		var count := int(bank.info[id].frames)
		for i in count:
			var at := i/float(count)
			var cell := bank.sample(id,at,i/6.,0.,4,11.)
			check(cell.texture.get_image().get_pixel(4,4).r8==30+i*24,id+" pixel "+str(i))
			check(cell.pivot==6+i%3,id+" pivot")
			var normal: Color = cell.relief.get_image().get_pixel(4,4)
			if id=="qs_attack":
				check(normal.a8==100+i,"matching baked relief")
			else:
				check(normal.b>.5 and normal.a>0.,"in-memory relief")
			var again := bank.sample(id,at,i/6.,0.,4,11.)
			check(again.texture==cell.texture and again.relief==cell.relief,"reuse textures")
	check(bank.sample("missing",0.,0.,0.,4,11.).is_empty(),"missing animation")
	check(bank.frame_index("qs_attack",0.,0.,0.,true)==5,"contact lock")
	check(bank.frame_index("qs_attack",1.,0.,0.)==7,"final frame")
	check(bank.frame_index("qs_idle",0.,0.,.25)==1,"idle offset")


func walking() -> void:
	var actor := Puppet.new()
	root.add_child(actor)
	var data: Dictionary = catalog.sprites.qs.duplicate(true)
	data.erase("walk_cycles")
	var color: Texture2D = load("res://assets/hd2d/sprites/qs.png")
	actor.dress("qs",color,data,4,.54,bank,Figures.TINT.cold)
	actor.place(Vector3.ZERO,1.42,"right",1.,false,false,true)
	actor.walk_grace = .065
	for i in 4:
		actor.stride = i*.25
		check(actor.walk_pose()==["right_1","right","right_2","right"][i],"legacy four beats")
	var cycle := ["right","right_1","right_2","right_3","right_4","right_5"]
	data.walk_cycles = {"right":cycle}
	for i in 6:
		data.frames[cycle[i]] = data.frames.values()[i]
		actor.stride = i/6.
		check(actor.walk_pose()==cycle[i],"six beats")
	for rate in [12,13]:
		actor.snap(Vector3.ZERO)
		var previous := 0.
		var last := 0
		var poses := {}
		for frame in range(1,121):
			var ticks: float = frame*rate/60.
			var tick := ceili(ticks)
			if tick>last:
				actor.place(Vector3.RIGHT*.17*tick,1.42,"right",1.,false,false,true,rate)
				last=tick
			actor.advance(1./60.,ticks-tick+1.)
			check(actor.position.x>previous and actor.position.x-previous<.055,"continuous "+str([rate,frame]))
			check(actor.position.y>=0. and actor.position.y<=.0181,"small lift")
			previous=actor.position.x
			poses[actor.pose]=true
		check(poses.size()==6,"all six steps reached")
		actor.advance(.05)
		check(actor.walk_grace>0.,"short key gap")
		actor.advance(.02)
		check(actor.pose=="right","returned to rest")
	actor.place(actor.anchor+Vector3.RIGHT*.5,1.42,"up",1.,false,false,true)
	actor.advance(1./60.)
	check(absf(actor.pivot_turn)>.001,"pivot")
	actor.place(Vector3(7.,0,0),1.42,"left",1.,false,false,true)
	check(actor.position==actor.anchor and actor.walk_grace==0. and actor.pivot_turn==0.,"teleport")
	actor.place(Vector3.ZERO,3.,"idle",1.,false,false)
	var scale := actor.body.scale
	var frames := {}
	for i in 40:
		actor.advance(1./60.)
		frames[actor.frame_index]=true
		check(actor.body.scale.is_equal_approx(scale),"idle without stretch")
	check(frames.size()==4,"actual idle cells")
	var twin := Puppet.new()
	root.add_child(twin)
	twin.dress("qs",color,data,4,.54,bank)
	twin.clock = actor.clock
	twin.place(Vector3.ZERO,3.,"idle",1.,false,false)
	check(twin.frame_index!=actor.frame_index,"independent breathing on shared sheet")
	twin.free()
	actor.place(Vector3.ZERO,3.,"victory",1.,false,false)
	frames.clear()
	for i in 32:
		actor.advance(1./60.)
		frames[actor.frame_index]=true
	check(frames.keys()==range(4) and actor.frame_index==3,"victory and hold")
	var fallback := Anim.new(folder+"/empty")
	actor.dress("qs",color,data,4,.54,fallback)
	actor.place(Vector3.ZERO,3.,"attack",1.,false,false)
	check(actor.frame_index==int(data.frames.attack[0]),"missing manifest uses atlas")
	actor.free()


func field_walk(part: String) -> void:
	# Feed actual 60 Hz display deltas to the unmodified VM and to the
	# preview. A fixed stage.tick must still produce changing ground points.
	var view := preload("res://src/shared/source_view.gd").new()
	var preview := Preview.new()
	root.add_child(view)
	root.add_child(preview)
	view.initialize(part,folder)
	var stage := view.stage
	var upper := part=="part1"
	stage.start(86 if upper else 177)
	for i in 40:
		stage.step()
	stage.root.fields.merge({"map_n":15 if upper else 2,"map_x":341 if upper else 208,
		"map_y":211 if upper else 191,"jiaose":1,"scen_e":1,"scen":1,"f":4,
		"talk_fn":0,"mou_con":"off"},true)
	stage.seek(stage.root,534 if upper else 347)
	stage.flush()
	stage.step()
	preview.setup(view)
	var start := stage.tick
	stage.keypress("Left",37)
	var previous := Vector3.INF
	var stable := 0
	for i in 40:
		var tick := stage.tick
		view._process(1./60.)
		var feet: Vector2 = stage.root.named.rw.local_transform().origin
		var before := preview.player_focus
		preview._process(1./60.)
		var actor: Puppet = preview.figures.pool[stage.root.named.qs_shw]
		check(actor.anchor.is_equal_approx(Preview.ground_point(feet)),part+" AS feet")
		if i>=15:
			var step := previous.x-actor.position.x
			check(step>.001 and step<.05,part+" live step "+str([i,step]))
			if tick==stage.tick:
				stable+=1
				check(preview.player_focus.x<before.x,part+" sub-tick focus")
		previous=actor.position
	check(stable>=18 and stage.tick-start==floori(40.*stage.rate/60.),part+" VM cadence")
	stage.keypress("Left",37,false)
	preview.free()
	view.free()


func scrolling() -> void:
	var preview := Preview.new()
	# Minimal stage-free projection for the scroll threshold and fractional steps.
	for child in [preview.lens,preview.movie,preview.sunlight,preview.decor,preview.figures]:
		preview.add_child(child)
	preview.anchored = Node3D.new()
	preview.add_child(preview.anchored)
	preview.builder.scenes = {"":{"origin":[0,0]}}
	preview.track_scroll(Vector2.ZERO)
	preview.advance_map(0.)
	preview.scroll_jump=false
	preview.track_scroll(Vector2(5,0))
	for i in 5:
		var delta := preview.advance_map(1./60.)
		check(delta.x>0. and is_equal_approx(preview.scroll_visual.x,5.*(1.-exp(-22.*(i+1)/60.))),"scroll interpolation")
	preview.track_scroll(Vector2(41,0))
	check(preview.scroll_jump and preview.scroll_visual.x==41.,"36 pixel snap")
	preview.free()


func fight(stage: Stage, first: int, monster: int, move: int, defend := "", late := false) -> void:
	var arena := Node3D.new()
	var screen := Control.new()
	var figures := Figures.new()
	var battle := Battle.new()
	root.add_child(arena)
	arena.add_child(figures)
	arena.add_child(screen)
	figures.setup(screen,Preview.UNIT,Preview.SIN_ELEVATION)
	figures.animations = bank
	var director := battle.director
	encounter(stage,first,monster,move)
	stage.root.fields.merge({"qs_sb_fn":0,"yh_sb_fn":0,"qs_gd_fn":1 if defend=="gd" else 0,
		"qs_n_dex":100 if defend=="sb" else 0,"yh_n_dex":0},true)
	stage.life_observer = battle.observe
	var actor: String = Director.WINDUP[stage.part][first]
	var action := Director.action(stage,actor)
	var label := str([stage.part,first,monster,move,defend,late])
	if late:
		# Bypass the wind-up entirely. The HP observer is the only signal.
		stage.tick+=1
		stage.seek(stage.root,first+2)
		stage.flush()
	var enemy: bool = actor.begins_with("em")
	var phase := "attack" if action.melee else ("item" if action.item else "cast")
	var count := 4 if enemy or action.item else 8
	var frames := []
	var reaction := []
	var travel := 0.
	var seen_echo := false
	var contact := false
	var missing := false
	var time := 0
	var last_tick := -1
	var dt := 1./60.
	var end := Vector3.ZERO
	for i in 360:
		if time>=60 and not contact:
			time-=60
			stage.step()
		time+=stage.rate
		if last_tick!=stage.tick:
			last_tick=stage.tick
			figures.refresh(stage,{},true)
		figures.advance(dt,-1.,Vector3.ZERO,false)
		director.update(stage,arena,figures,battle.bursts,dt)
		for hit in battle.bursts:
			hit.age+=dt
		if director.shot.is_empty():
			break
		var puppet: Variant = director._fighter(action.role)
		if not puppet:
			missing=true
			continue
		if puppet.pose==phase and (frames.is_empty() or frames.back()!=puppet.frame_index):
			frames.append(puppet.frame_index)
		if enemy:
			var victim: Variant = director._fighter(action.target)
			if victim and victim.pose in ["hit","guard","dodge"] and director.shot.hit>=0.:
				if reaction.is_empty() or reaction.back()!=victim.frame_index:
					reaction.append(victim.frame_index)
		if director.shot.hit>=0. and not contact:
			contact=true
			if action.melee and not late:
				check(puppet.frame_index==(2 if enemy else 5),label+" contact")
			var expected := 0 if defend=="sb" or (action.support and not action.item) else (2 if enemy and action.wide else 1)
			check(battle.bursts.size()==expected,label+" one burst per HP change")
			if action.item:
				check(battle.bursts[0].heal,label+" actual heal")
			if enemy:
				var expected_pose := {"gd":"guard","sb":"dodge","":"hit"}
				check(director._fighter(action.target).pose==expected_pose[defend],label+" reaction")
		travel=maxf(travel,puppet.shift.length())
		for ghost in director._echoes:
			if ghost.visible:
				seen_echo=true
				check(ghost.material_override.albedo_texture==puppet.paint.get_shader_parameter("actor"),label+" echo")
		end=puppet.shift
		if director.shot.hit>(.54 if late else .43):
			break
	check(contact and not missing,label+" continuous actor through contact")
	check(frames==range(count),label+" "+phase+" frames "+str(frames))
	check(not action.melee or (travel>1. and seen_echo and end.is_zero_approx()),label+" lunge and return")
	if enemy:
		check(reaction==range(4),label+" four reaction frames "+str(reaction))
	check(stage.faults.is_empty(),label+" AS "+str(stage.faults.slice(0,2)))
	stage.life_observer=Callable()
	battle.reset()
	battle.free()
	arena.free()


func combat() -> void:
	var stage := Stage.new()
	stage.load_part("part1")
	for first in [574,595,615,625,635,751,761]:
		fight(stage,first,2,1)
	fight(stage,615,2,1,"gd")
	fight(stage,615,2,1,"sb")
	fight(stage,625,2,1,"",true)
	stage.load_part("part2")
	for first in [394,415,436,446,456]:
		fight(stage,first,2,1)
	fight(stage,394,2,5)
	fight(stage,408,2,21)
	fight(stage,405,2,11)
	for boss in [13,14]:
		fight(stage,446,boss,1)


func run() -> void:
	make_sheets()
	slicing()
	walking()
	scrolling()
	field_walk("part1")
	field_walk("part2")
	combat()
	clean_sheets()
	var owner: WeakRef = weakref(bank)
	var texture: WeakRef = weakref(bank.sample("qs_attack",0.,0.,0.,4,11.).texture)
	var relief: WeakRef = weakref(bank.sample("qs_attack",0.,0.,0.,4,11.).relief)
	bank = null
	await process_frame
	await process_frame
	check(owner.get_ref()==null and texture.get_ref()==null and relief.get_ref()==null,"release animation cache")
	print("SY_CHAR_V2 checks=",checks," errors=",errors)
	quit(1 if errors else 0)


func _initialize() -> void:
	run.call_deferred()
