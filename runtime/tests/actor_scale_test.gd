extends SceneTree
## Run headless. Optionally pass -- /absolute/path.csv for the per-atlas results.
## Measure the actual puppet transforms. Wide effects and raised weapons must
## never be used to recover the anatomical height of a standing person.
const Stage = preload("res://src/shared/sy_stage.gd")
const Figures = preload("res://view/figures.gd")
const Puppet = preload("res://view/sy_puppet_3d.gd")
const Terrain = preload("res://view/sy_map_builder_3d.gd")
const Cues = preload("res://view/sy_cutscene_cues.gd")
const UNIT := Terrain.UNIT
var figures := Figures.new()
var screen := Control.new()
var errors := 0
var transforms := 0
var atlas_cells := 0
var phase_cells := 0
var at_maps := {}
var at_movies := {}
var at_battle := {}
var map_instances := 0
var movie_instances := 0
var movie_frames := 0
var nested_frames := 0
var report: FileAccess

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		errors+=1
		if errors<=20:
			push_error(why)

func measure(actor: Puppet, cell: Dictionary, label: String) -> Vector2:
	var size: Vector2 = cell.texture.get_size()
	var bounds: Rect2i = cell.texture.get_image().get_used_rect()
	check(bounds.has_area() and cell.fit>0.,label+" empty frame")
	var factor: float = actor._height/cell.fit
	var sole := Vector3(cell.pivot/size.x-.5,cell.pad/size.y-.5,0.)
	for flip in [false,true]:
		actor._flip=flip
		actor._dirty=true
		actor._display(cell)
		var xf := actor.body.transform
		check((xf*sole).length()<.00001,label+" pivot moved")
		check(is_equal_approx(xf.basis.y.length()/size.y,factor) and
				is_equal_approx(xf.basis.x.length()/size.x,factor),label+" stretched")
		check((xf.basis.determinant()<0.)==flip,label+" mirror")
		transforms+=1
	return Vector2(bounds.size)*factor/UNIT

func atlases() -> void:
	var pad := int(figures.catalog.padding)
	var anim := figures.animations
	var actor := Puppet.new()
	figures.add_child(actor)
	var eyes := {}
	var trunk := {}
	for key: String in figures.catalog.sprites:
		var data: Dictionary = figures.catalog.sprites[key]
		check(at_maps.has(key) or at_movies.has(key) or at_battle.has(key),key+" never instantiated")
		var h := Figures.canonical_height(key,data.group)
		var atlas := figures.atlas(key)
		check(atlas!=null,key+" missing atlas")
		if not atlas:
			continue
		actor.dress(key,atlas,data,pad,figures.elevation,anim)
		actor.place(Vector3.ZERO,h*UNIT,str(data.frames.keys()[0]),1.,false,false)
		var neutral := Vector2.ZERO
		var neutral_pose := ""
		var lying := 0.
		for pose: String in data.frames:
			var cell := anim.sprite(key,atlas,data,pose,pad)
			var extent := measure(actor,cell,key+"/"+pose)
			atlas_cells+=1
			if pose=="downed":
				# Zhi Yan's halberd extends beyond his hair and boots (x=61..347).
				lying=286.*h/cell.fit if key=="zy" else extent.x
				check(lying/h>.94 and lying/h<1.13 and extent.y<h*.55,key+" prone body")
			elif pose in ["down","left","up","right","idle","bow"] and neutral_pose=="":
				neutral=extent
				neutral_pose=pose
				if key=="judge" or key=="student":
					check(extent.y/h>.78 and extent.y/h<.91,key+" seated or bowing")
				elif data.group in ["party","npc"] or key=="zy":
					check(absf(extent.y/h-1.)<.055,key+" standing silhouette")
			if key=="yh" and pose=="left":
				# Hand-read top-origin landmarks: sole, pupil and belt.
				eyes[key]=(188.-60.)*h/cell.fit
				trunk[key]=(110.-60.)*h/cell.fit
		var count := 0
		for id: String in anim.info:
			var row: Dictionary=anim.info[id]
			if id.rsplit("_",true,1)[0]!=key:
				continue
			for i in int(row.frames):
				var cell := anim.sample(id,(i+.25)/row.frames,(i+.25)/row.fps,0.,pad,data.fit)
				check(cell.get("index",-1)==i,id+" frame "+str(i))
				if cell.is_empty():
					continue
				var extent := measure(actor,cell,id+"/"+str(i))
				if key=="zy" and id=="zy_idle" and i==0:
					eyes[key]=(284.-99.)*h/cell.fit
					trunk[key]=(176.-99.)*h/cell.fit
				if id.ends_with("_idle") and key in ["zy","yh","qs","qs2","lj"]:
					check(absf(extent.y/h-1.)<.08,id+" breathing height")
				count+=1
		phase_cells+=count
		if report:
			report.store_csv_line([key,data.name,data.group,str(h),str(data.frames.size()),str(count),
				neutral_pose,"%.2f"%neutral.x,"%.2f"%neutral.y,"%.2f"%lying,
				str(at_maps.get(key,{}).size()),str(at_movies.get(key,{}).size()),str(at_battle.get(key,""))])
	check(absf(eyes.zy-eyes.yh)<2.0 and absf(trunk.zy-trunk.yh)<1.0,"sparring partner vs Yao Hong")
	print("SY_ACTOR_LANDMARKS eye_to_sole=",eyes," eye_to_belt=",trunk)
	actor.free()

func check_cast(scene: String, seen: Dictionary) -> void:
	for actor: Puppet in figures.pool.values():
		var key := actor.key
		if not seen.has(key):
			seen[key]={}
		seen[key][scene]=true
		var expected := Figures.canonical_height(key,actor.entry.group)
		check(is_equal_approx(actor._height/UNIT,expected),scene+" "+key+" wrong role scale")
		check(actor.anchor.is_finite() and not actor._cell.is_empty(),scene+" "+key+" missing body")
		if scene=="part1/map/18" and key=="zy":
			check(is_equal_approx(actor.anchor.y,Terrain.TERRACE),"training platform")
		if scene=="part1/map/13" and key=="youth":
			check(is_equal_approx(actor.anchor.y,2.*Terrain.TERRACE),"sweeping platform")

func maps(stage: Stage, layouts: Dictionary) -> void:
	var total := 0
	for scene: String in layouts:
		if not scene.begins_with(stage.part+"/"):
			continue
		var n := int(scene.get_slice("/",2))
		stage.start()
		var flags := stage.root.fields
		flags.merge({"map_n":n,"bmap_n":n,"jiaose":3,"jiaose2":1,"f":3,"scen_e":1,
			"map_x":250,"map_y":212,"rw_x":195,"rw_y":190,"bmap_x":0,"bmap_y":0},true)
		if scene.contains("/field/"):
			for i in range(1,10):
				var prefix := "gw%d_"%i
				flags[prefix+"x"]=60+(i%4)*108
				flags[prefix+"y"]=64+floori(i/4.)*119
				flags[prefix+"n"]=1+(i%5)
			stage.seek(stage.root,358)
		else:
			stage.seek(stage.root,534 if stage.part=="part1" else 347)
		stage.flush()
		figures.refresh(stage,{})
		check(not figures.pool.is_empty() and stage.faults.is_empty(),scene+" absent actors or stage fault")
		map_instances+=figures.pool.size()
		check_cast(scene,at_maps)
		# Revisit alternate NPC layers that are gated by a story variable.
		for layer_name in ["bj_d","bj_u"]:
			var layer: Variant=stage.root.named.get(layer_name)
			var npc: Variant=layer.named.get("rw_layer") if layer else null
			if npc and int(stage.timelines[str(npc.id)].length)>1:
				stage.seek(npc,2 if npc.frame==1 else 1)
				stage.flush()
				figures.refresh(stage,{})
				map_instances+=figures.pool.size()
				check_cast(scene,at_maps)
		total+=1
		if total%10==0:
			await process_frame
	print("SY_ACTOR_MAPS ",stage.part," scenes=",total)
	figures.clear_actors()

func movie_frame(stage: Stage, scene: String, cast: Dictionary) -> void:
	stage.tick+=1
	figures.refresh_movie(stage)
	movie_instances+=figures.pool.size()
	check_cast(scene,at_movies)
	for who in figures.pool:
		cast[who]=true

func movies(stage: Stage) -> void:
	stage.start()
	stage.root.fields.scen_e=1
	var total := 0
	for shot: Array in Cues.SHOTS[stage.part]:
		var scene := "%s/%d"%[stage.part,shot[0]]
		var cast := {}
		for f in range(int(shot[0]),int(shot[1])+1):
			# Drive the live blocking and dialogue look-up at every timeline mark,
			# without executing out-of-sequence source actions or mutating a save.
			var placed: Array[Stage.Clip]=[]
			stage.place(stage.root,f,placed)
			if stage.part=="part2":
				stage.root.fields.scen_e=0 if f>=2460 else 1
			movie_frames+=1
			movie_frame(stage,scene,cast)
			# Some root stops delegate the whole action to a child timeline.
			var nested := int(shot[4]) if shot.size()>4 else 0
			if stage.part=="part2" and f in [1972,2037]:
				nested=2650 if f==1972 else 2673
			if nested!=0:
				var found := false
				for child: Stage.Clip in stage.root.layers.values():
					if child.id!=nested:
						continue
					found=true
					for sub in range(2,int(stage.timelines[str(nested)].length)+1):
						placed.clear()
						stage.place(child,sub,placed)
						nested_frames+=1
						movie_frame(stage,scene,cast)
				check(found,scene+" missing child "+str(nested))
		for who in shot[3]:
			check(cast.has(who),scene+" missing "+who)
		total+=1
		await process_frame
	print("SY_ACTOR_MOVIES ",stage.part," shots=",total)
	figures.clear_actors()

func formations(stage: Stage) -> void:
	var count := 0
	for costume in [0,1]:
		for n in range(1,5):
			stage.start()
			stage.seek(stage.root,177)
			stage.flush()
			for i in 40:
				stage.step()
			stage.root.fields.merge({"map_n":1,"map_x":250,"map_y":215,
				"jiaose":3,"jiaose2":n,"scen_e":costume,"talk_fn":0,"f":4,"mou_con":"off",
				"scen":1,"bat_bj_n":2,"ema_n":3,"emb_n":1,"emc_n":3},true)
			var leader := "qs2" if costume==0 else "qs"
			var companion: String = ["lj","hh","wj","yx"][n-1]
			for f in [347,373]:
				stage.seek(stage.root,f)
				stage.flush()
				stage.step()
				figures.refresh(stage,{},f==373)
				var cast := {}
				for actor: Puppet in figures.pool.values():
					cast[actor.key]=actor
				if f==347:
					check_cast("part2/map/1",at_maps)
					map_instances+=cast.size()
					check(cast.has(leader) and cast.has(companion),"formation "+str(cast.keys()))
					continue
				var key := "yh" if companion=="yx" else companion
				check(cast.has(leader) and cast.has(key),"arena "+str(cast.keys()))
				if not cast.has(key):
					continue
				var ally: Puppet=cast[key]
				at_battle[key]=roundi(ally._height/UNIT)
				at_battle[leader]=roundi(cast[leader]._height/UNIT)
				var h: float=[90.,73.,86.,86.][n-1]
				check(is_equal_approx(ally._height/UNIT,h),key+" arena height")
				if key in ["hh","wj"]:
					var poses := {"idle":"left","attack":"point","cast":"pray","guard":"pray",
						"item":"point","hit":"bow","dodge":"kneel","downed":"kneel","victory":"pray"}
					for pose: String in poses:
						ally.offset(Vector3.ZERO,Color.WHITE,pose,.65)
						check(ally.frame_index==int(ally.entry.frames[poses[pose]][0]) and
							not ally.weapon_node.visible,key+" wrong combat pose "+pose)
					ally.offset(Vector3.ZERO,Color.WHITE,"attack",.2)
					check(ally.frame_index==int(ally.entry.frames.left_3[0]),key+" attack step")
					ally.offset(Vector3.ZERO,Color.WHITE,"cast",.9)
					check(ally.frame_index==int(ally.entry.frames.point[0]),key+" cast release")
				count+=1
			check(stage.faults.is_empty(),"formation fault")
			figures.clear_actors()
	print("SY_ACTOR_FORMATIONS ",count)

func encounter_slots(stage: Stage) -> void:
	# The ordinary beasts appear in combat only, never as map NPCs.
	var slot: Stage.Clip=stage.root.named.ema_v
	var keys: Array=figures.catalog.part2.enemies.ema_v
	for i in range(1,keys.size()):
		stage.seek(slot,i+1)
		stage.flush()
		figures.refresh(stage,{},true)
		var actor: Puppet=figures.pool.get(slot)
		var key: String=keys[i]
		check(actor!=null and actor.key==key,"enemy slot "+key)
		if actor:
			at_battle[key]=roundi(actor._height/UNIT)
			check(at_battle[key]==(102 if key in ["bear","tree"] else 78),key+" enemy size")
	figures.clear_actors()

func duel(stage: Stage) -> void:
	stage.start(86)
	for i in 40:
		stage.step()
	stage.root.fields.merge({"jiaose":1,"scen_e":1,"f":4,"scen":1},true)
	for f in [745,746]:
		stage.seek(stage.root,f)
		stage.flush()
	figures.refresh(stage,{},true)
	var bodies := {}
	for actor: Puppet in figures.pool.values():
		at_battle[actor.key]=roundi(actor._height/UNIT)
		var r: Rect2i = actor._cell.texture.get_image().get_used_rect()
		bodies[actor.key]=r.size.y*actor._height/actor._cell.fit/UNIT
	check(bodies.has("zy") and bodies.has("qs") and absf(bodies.zy/bodies.qs-1.)<.08,"duel ratio "+str(bodies))
	print("SY_ACTOR_DUEL ",bodies)
	figures.clear_actors()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		report=FileAccess.open(args[0],FileAccess.WRITE)
		report.store_csv_line(["key","asset_label","group","world_nominal","atlas_cells","anim_cells","reference_pose",
			"alpha_width","alpha_height","prone_length","maps_present","shots_present","sampled_arena_height"])
	var layouts: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/world3d_layouts.json")).scenes
	root.add_child(screen)
	root.add_child(figures)
	figures.setup(screen,UNIT,Terrain.SIN_ELEVATION,layouts)
	for part in ["part1","part2"]:
		var stage := Stage.new()
		stage.load_part(part)
		await maps(stage,layouts)
		await movies(stage)
		if part=="part1":
			duel(stage)
		else:
			formations(stage)
			encounter_slots(stage)
	atlases()
	if report:
		report.close()
	print("SY_ACTOR_SCALE actors=",figures.catalog.sprites.size()," sheet_cells=",atlas_cells,
		" clips=",figures.animations.info.size()," phase_cells=",phase_cells," transforms=",transforms,
		" maps=",map_instances," map_keys=",at_maps.size()," frames=",movie_frames,
		" nested=",nested_frames," movies=",movie_instances,
		" movie_keys=",at_movies.size()," errors=",errors)
	figures.queue_free()
	screen.queue_free()
	await process_frame
	quit(1 if errors else 0)
