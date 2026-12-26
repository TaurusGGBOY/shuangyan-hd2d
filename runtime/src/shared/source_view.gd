extends Control
## Original 500 x 350 stage, used to test the game before the HD-2D art pass.
const Cutscene = preload("res://view/sy_cutscene_stage.gd")
const Stage = preload("res://src/shared/sy_stage.gd")
const Medicine = preload("res://src/shared/sy_medicine.gd")
const Store = preload("res://src/shared/save_store.gd")
const FONT = preload("res://fonts/WenKai.ttf")
const SIZE := Vector2(500,350)
const KEYS := {KEY_UP:["Up",38], KEY_RIGHT:["Right",39], KEY_DOWN:["Down",40], KEY_LEFT:["Left",37],
	KEY_SPACE:["Space",32], KEY_Z:["z",90], KEY_S:["s",83]}
const HD_DIR_KEYS := {KEY_UP:["Up",38], KEY_W:["Up",38], KEY_RIGHT:["Right",39], KEY_D:["Right",39],
	KEY_DOWN:["Down",40], KEY_S:["Down",40], KEY_LEFT:["Left",37], KEY_A:["Left",37]}
const MOVE_SPEED_SCALE := 2.4
const EdgePortals = preload("res://view/sy_portal_markers.gd")
const DIR_VECTORS := {1:Vector2.UP, 2:Vector2.RIGHT, 3:Vector2.DOWN, 4:Vector2.LEFT}
const CODE_TO_DIR := {38:1, 39:2, 40:3, 37:4}
const DIR_NAMES := {1:"Up", 2:"Right", 3:"Down", 4:"Left"}
var stage := Stage.new()
var store: Store
var battle: Node2D
const SoundRack=preload("res://src/shared/sound_rack.gd")
var rack: SoundRack
var environment_preview: Node3D
var composite := preload("res://view/flash_composite.gd").new()
var ui := preload("res://view/ink_ui.gd").new()
var hd := false
var detailed := {}
var vectors: PackedByteArray
var pack: PackedByteArray
var textures := {}
var elapsed := 0.0
var hover: Stage.Clip
var down: Stage.Clip
var tip := ""
var tip_until := 0
var paused := false
var debug_layer: Variant
var preview_title := false
var projected := {}
var gallery: SubViewport
signal quit_requested
var save_root := "user://"
var save_result := ERR_UNAVAILABLE
var completed := false
var jump_save := false
var transfer := {}
var original_slot := {}
var importing := false
var prices := {}
var held_dir_codes := {}
var live_input_active := false
var _last_live_map := -1

func initialize(part: String, save_base := "user://") -> void:
	size = SIZE
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	if debug_layer:
		debug_layer.reset_projection()
	var old_slot := store.slot if store else 1
	save_root=save_base
	jump_save=false
	completed=false
	transfer={}
	original_slot={}
	importing=false
	held_dir_codes.clear()
	live_input_active=false
	_last_live_map=-1
	stage=Stage.new()
	if debug_layer:
		debug_layer.bind_stage(stage)
	projected.clear()
	if gallery!=null:
		gallery.queue_free()
		gallery=null
	textures.clear()
	hover=null
	down=null
	tip_until=0
	elapsed=0
	stage.load_part(part)
	store = Store.new(part,save_base)
	store.slot=old_slot
	stage.shared.data=store.load_slot()
	stage.saved = persist
	pack = FileAccess.get_file_as_bytes("res://data/%s/shapes.bin"%part)
	composite.load_part(self)
	if hd:
		ui.setup(stage)
		prices.clear()
		for purchase in stage.read_table(part,"shops").transactions:
			prices[int(purchase.frame)]=int(purchase.value)
		stage.payment_observer=receipt
		if rack==null:
			rack=SoundRack.new()
			add_child(rack)
		rack.load_part(stage)
		rack.controls(ui,paused)
		if battle==null:
			battle=preload("res://view/battle.gd").new()
			add_child(battle)
		battle.call("reset")
		battle.visible=true
		stage.life_observer=Callable(battle,"observe")
		detailed=stage.read_table(part,"figures")
		vectors=FileAccess.get_file_as_bytes("res://data/%s/figures.bin"%part)
		gallery=preload("res://view/portrait_gallery.gd").new()
		add_child(gallery)
		gallery.call("build",self)
	stage.start()
	if hd:
		stage.events.clear()
		stage.seek(stage.root, 41 if part == "part1" else 132)
		stage.flush()
	if rack:
		rack.consume(stage)
		sync_speech()
	layout()
	if not get_viewport().size_changed.is_connected(layout):
		get_viewport().size_changed.connect(layout)
	queue_redraw()

func at_title() -> bool:
	return stage.root.frame==(41 if stage.part=="part1" else 132)

func receipt(sprite: int, frame: int, before: Variant, after: Variant) -> void:
	# Loading, collecting an item or selecting a save must not look like a purchase.
	if stage.part!="part2" or sprite!=1201 or not prices.has(frame) or after==null:
		return
	var spent := float(before)-float(after)
	if spent!=prices[frame]:
		return
	tip="支出 %d 钱    ·    余 %s 钱"%[int(spent),str(after)]
	tip_until=Time.get_ticks_msec()+2400
	queue_redraw()

func persist(data: Dictionary) -> void:
	save_result=store.save(data)
	tip = "已保存到第 %d 槽" % store.slot if save_result==OK else "保存失败  "+error_string(save_result)
	tip_until = Time.get_ticks_msec()+1800
	queue_redraw()

func save_from_menu(confirmed_jump := false) -> bool:
	# The original button starts gamesave. Its next two frames write the
	# player and inventory separately. Finish both before accepting a slot
	# change or close request, without advancing the map or dialogue.
	var clip: Stage.Clip=stage.root.named.get("gamesave")
	if clip==null or (jump_save and not confirmed_jump) or (not jump_save and not stage.saved.is_valid()):
		return false
	save_result=ERR_UNAVAILABLE
	stage.seek(clip,1)
	var started := stage.keypress("s",83,true)
	stage.keypress("s",83,false)
	if not started or not clip.playing:
		return false
	var previous: Dictionary=stage.shared.data
	stage.shared.data={}
	stage.seek(clip,2)
	stage.seek(clip,3)
	stage.seek(clip,1)
	stage.flush()
	# A debug jump disconnects the automatic callback. Only an explicit
	# menu confirmation may persist the complete, newly built AS payload.
	if jump_save:
		stage.shared.data.sy_jump=true
		persist(stage.shared.data)
	if save_result!=OK:
		stage.shared.data=previous
	return save_result==OK

func return_to_title(saved_game := {}) -> void:
	# Rebuild just as for a chapter change so no old speech, held keys,
	# battle actors, pending story events or debug jumps survive a load.
	paused=false
	initialize(stage.part,save_root)
	if not saved_game.is_empty():
		stage.shared.data=saved_game
		title_action("load")

func layout() -> void:
	var screen := get_viewport_rect().size
	scale = Vector2.ONE * minf(screen.x/SIZE.x,screen.y/SIZE.y)
	position = (screen-size*scale)*0.5

func in_exploration() -> bool:
	if not hd or paused or store==null or ui.page!="" or at_title() or ui.in_equipment(stage) or ui.hud.is_battle(stage) or Cutscene.active(stage):
		return false
	var r := stage.root
	if not (r.named.has("bj_d") or r.named.has("zd_map")):
		return false
	if str(r.fields.get("all_talk",""))!="":
		return false
	var box: Variant=r.named.get("dia_box")
	if box!=null and box.fields.get("_visible",true):
		return false
	return true

func has_live_direction() -> bool:
	for code in [37,38,39,40]:
		if stage.keys.has(code):
			return true
	return false

func wall_hit(point: Vector2) -> bool:
	if debug_layer and debug_layer.noclip:
		return false
	var bg: Stage.Clip=stage.root.named.get("bj_d")
	if bg==null:
		return false
	var don: Stage.Clip=bg.named.get("don")
	if don!=null and stage.contains(don,point):
		return true
	var rw_layer: Stage.Clip=bg.named.get("rw_layer")
	if rw_layer!=null:
		var inner: Stage.Clip=rw_layer.named.get("don")
		if inner!=null and stage.contains(inner,point):
			return true
	return false

func _move_leader(rw: Stage.Clip, point: Vector2) -> void:
	# The AS frame has already positioned the leader and written sample 1
	# of the follow trail. Keep the visible feet and next trail sample tied
	# to rw when a live corner slide or stage-edge correction intervenes.
	var r := stage.root
	var party := int(r.fields.get("jiaose",1))
	var role := "qs_shw"
	if stage.part=="part1" and party==2:
		role="yh_shw"
	elif stage.part=="part2" and (party==2 or (party==3 and r.fields.get("scen_e")==0)):
		role="qs2_shw"
	rw.fields._x=point.x
	rw.fields._y=point.y
	if r.named.has(role):
		r.named[role].fields._x=point.x
		r.named[role].fields._y=point.y-33.
	if party==3:
		r.fields.temp_rw_x=point.x
		r.fields.temp_rw_y=point.y

func try_corner_slide(rw_before: Vector2, rw_clip: Stage.Clip) -> void:
	if not in_exploration() or not (live_input_active or stage.root.fields.get("mou_con")=="on"):
		return
	var r := stage.root
	if not r.named.has("bj_d") or r.named.get("rw")!=rw_clip or r.fields.get("sel_tp",0)!=0:
		return
	if r.frame!=(536 if stage.part=="part1" else 349) or not rw_clip.local_transform().origin.is_equal_approx(rw_before):
		return
	var f := int(r.fields.get("f",0))
	if not DIR_VECTORS.has(f):
		return
	var forward: Vector2=DIR_VECTORS[f]
	if not wall_hit(rw_before+forward*10.):
		return
	# The hall's diagonal stairwell leads below the normal screen clamp.
	# Ease down the sloping wall only while walking into its open exit.
	if _hall_stairs(r.named.bj_d,rw_before):
		var along := Vector2.ZERO
		if forward==Vector2.RIGHT and rw_before.y<350.:
			along=Vector2.DOWN
		elif forward==Vector2.DOWN and rw_before.y>=344. and rw_before.x<478.:
			along=Vector2.RIGHT
		if along!=Vector2.ZERO and not wall_hit(rw_before+along*5.) and not wall_hit(rw_before+along*10.):
			_move_leader(rw_clip,rw_before+along*5.)
			return
	var side := Vector2(absf(forward.y),absf(forward.x))
	var preferred := 0.
	for code in stage.keys:
		if CODE_TO_DIR.has(code):
			var dir: Vector2=DIR_VECTORS[CODE_TO_DIR[code]]
			if dir.dot(side)!=0.:
				preferred=dir.dot(side)
				break
	if r.fields.get("mou_con")=="on":
		preferred=signf((stage.cursor-rw_before).dot(side))
	# With two directions held, follow the free axis instead of sticking to
	# a long wall. With one direction, slide only towards a nearby opening.
	# Each lateral step checks the same 10 px probe as the original AS,
	# including rw_layer.don. No diagonal jump through a corner.
	var signs := [preferred] if preferred!=0. else [1.,-1.]
	for distance in [5.,10.,15.]:
		for s: float in signs:
			var lateral := side*s
			var probe: Vector2=rw_before+lateral*distance
			var next := rw_before+lateral*5.
			if not Rect2(5,5,490,340).has_point(probe):
				continue
			if wall_hit(next) or wall_hit(rw_before+lateral*10.):
				continue
			if distance>5. and (wall_hit(probe) or wall_hit(probe+lateral*5.)):
				continue
			if preferred==0. and (wall_hit(probe+forward*5.) or wall_hit(probe+forward*10.)):
				continue
			_move_leader(rw_clip,next)
			return

func _hall_stairs(bg: Stage.Clip, p: Vector2) -> bool:
	# Map 19 returns to 24 at x >= 477.27. The AS +10 collision probe
	# can only reach this contact below the ordinary y=344 boundary.
	return stage.part=="part1" and bg.frame==19 and p.x>=435. and p.y>=326. and p.x<=492.

func _edge_position(bg: Stage.Clip, rw: Stage.Clip, pos: Vector2, previous: Vector2) -> Vector2:
	# Some legitimate entrances put the feet at y=6 or 352. Walk back
	# into view at the normal pace without snapping 18 px on the first key.
	var low := Vector2(8,24)
	var high := Vector2(492,344)
	if previous.is_finite() and _hall_stairs(bg,previous):
		high.y=354.
		if pos.y>high.y and previous.y>=349. and previous.x<478. and pos.y>previous.y:
			if not wall_hit(previous+Vector2(10,0)) and not wall_hit(previous+Vector2(5,0)):
				return previous+Vector2(5,0)
	if previous.is_finite():
		low=low.min(previous)
		high=high.max(previous)
	var inside := pos.clamp(low,high)
	if inside==pos:
		return pos
	# Keep the 500 x 350 playfield closed except for the actual approach
	# corridor of a live exit. On 13 and 26 the south contact starts at
	# about y=359 and y=365; the Flash doors are off-screen.
	var footprint := stage.bounds(rw)
	footprint.position-=pos
	var row: Dictionary={}
	if is_instance_valid(environment_preview):
		row=environment_preview.records.get("%s/map/%d"%[stage.part,bg.frame],{})
	for door in EdgePortals.collect(stage,bg,row):
		var contact := EdgePortals.contact(door.box,footprint)
		var closest := inside.clamp(contact.position,contact.end)
		if inside.x==closest.x and inside.y!=closest.y:
			inside.y=clampf(pos.y,minf(inside.y,closest.y-.25),maxf(inside.y,closest.y+.25))
		elif inside.y==closest.y and inside.x!=closest.x:
			inside.x=clampf(pos.x,minf(inside.x,closest.x-.25),maxf(inside.x,closest.x+.25))
	return inside

func _nudge_spawn_out_of_wall(rw_clip: Stage.Clip) -> void:
	if rw_clip==null or not wall_hit(rw_clip.local_transform().origin):
		return
	# Test the exact point, not the 5 px terrain cell centre. Part 2 map 8
	# starts at (15,200) on a sloping edge. Map 19's old side entrance
	# at (477,352) also overlaps its south gate. Correct before enterFrame.
	var origin := rw_clip.local_transform().origin
	var footprint := stage.bounds(rw_clip)
	footprint.position-=origin
	var contacts := []
	for door in EdgePortals.collect(stage,stage.root.named.bj_d,{}):
		contacts.append(EdgePortals.contact(door.box,footprint))
	for dist in [5.,10.,15.]:
		for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			var cand: Vector2=origin+dir*dist
			if not Rect2(0,0,500,350).has_point(cand) or wall_hit(cand):
				continue
			if contacts.any(func(rect: Rect2): return rect.has_point(cand)):
				continue
			_move_leader(rw_clip,cand)
			return

func clamp_live_rw(rw_clip: Stage.Clip, map_frame_before: int, previous:=Vector2.INF) -> void:
	if not in_exploration() or not (live_input_active or stage.root.fields.get("mou_con")=="on"):
		return
	var r := stage.root
	var bg: Stage.Clip=r.named.get("bj_d")
	if bg==null or r.named.get("rw")!=rw_clip or bg.frame!=map_frame_before:
		return
	if int(r.fields.get("sel_tp",0))!=0:
		return
	var walk_frames: Array = [535,536,537] if stage.part=="part1" else [348,349,350]
	if not (r.frame in walk_frames):
		return
	var pos := rw_clip.local_transform().origin
	var clamped := _edge_position(bg,rw_clip,pos,previous)
	if not clamped.is_equal_approx(pos) and not wall_hit(clamped):
		_move_leader(rw_clip,clamped)

func _advance_map_line(talk: Stage.Clip) -> void:
	# The HD portrait and voice start at 538/351. The Flash text box is
	# attached two ticks later. Its 3-frame loop stops *between* lines.
	# Run both the active and stopped paths through the same AS check.
	var r := stage.root
	var before := talk.frame
	# Two setup ticks, up to four per loop (restart, type, check, advance),
	# one optional empty end marker and the return to the map/branch.
	for i in 11:
		if r.named.get("a_talk_dat") != talk:
			break
		var words := str(r.fields.get("all_talk", ""))
		if talk.frame != before and not words.is_empty():
			break
		var box: Stage.Clip = r.named.get("dia_box")
		if not r.playing and not talk.playing:
			if box == null:
				break
			if not box.playing:
				stage.keypress("Space", 32, true)
				stage.keypress("Space", 32, false)
			if box.frame != 3:
				box.fields.show_talk = words
				box.fields.word_num = int(box.fields.word_cou) + 1
		# The empty row and its successor can award items, change plot flags
		# and select a movie. Never seek past them or press a map button.
		step_game()

func _advance_hd_dialogue() -> bool:
	var r := stage.root
	var talk: Stage.Clip = r.named.get("a_talk_dat")
	if talk != null:
		_advance_map_line(talk)
		return true
	if Cutscene.active(stage):
		return Cutscene.advance_line(self)
	# A timed thought bubble is non-modal. Dismiss only its own timeline
	# and let the same key reach any normal NPC interaction underneath.
	var core: Stage.Clip = r.named.get("core")
	if core != null and core.frame > 1 and not str(r.fields.get("core_talk", "")).is_empty():
		stage.seek(core, 1)
		stage.flush()
	return false

func sync_speech() -> void:
	var frame := 0
	if stage.root.named.has("a_talk_dat") and str(stage.root.fields.get("all_talk",""))!="":
		frame=ui.dialogue_frame
	var section := ""
	var id := ""
	var suffix := "_p1" if stage.part=="part1" else "_p2"
	if frame==0 and (Cutscene.active(stage) or (stage.part=="part2" and stage.root.fields.get("emb_n")==14 and stage.root.named.has("qs_img"))):
		var row: Dictionary=Cutscene.movie_line_entry(stage)
		if not row.is_empty():
			section="movie"+suffix
			id=str(int(row.init))
		else:
			row=Cutscene.static_line_entry(stage)
			if not row.is_empty():
				section="static"+suffix
				id=str(int(row.id))
	elif frame==0 and stage.root.named.has("core") and stage.root.named.core.frame>1:
		id=rack.voice_player.core_id(stage.part,str(stage.root.fields.get("core_talk","")))
		if not id.is_empty():
			section="core"+suffix
	rack.dialogue(frame,ui.take_voice_replay_request(),section,id)
	ui.set_voice_playing(rack.voice_player.is_speaking())

func tick_seconds() -> float:
	return 1.0/(stage.rate*(Cutscene.pace(stage) if hd else 1.0))

func _process(delta: float) -> void:
	if hd and rack and not rack.closing:
		var speaking := rack.voice_player.is_speaking()
		if speaking!=ui.hud.voice_playing:
			ui.set_voice_playing(speaking)
			queue_redraw()
	if paused or store==null:
		return
	var game_mult: float = debug_layer.game_speed if debug_layer else 1.0
	var move_mult: float = debug_layer.move_speed_mult if debug_layer else 1.0
	var speed_scale := game_mult
	if live_input_active and in_exploration() and has_live_direction():
		speed_scale = MOVE_SPEED_SCALE * move_mult * game_mult
	elapsed += delta * speed_scale
	var steps := 0
	var interval:=tick_seconds()
	# Re-evaluate at each tick. Never carry the high speed of an empty
	# hold over into a dialogue, menu, battle or playable map.
	var budget:=72 if interval<.03 else 12
	while elapsed >= interval and steps < budget:
		var rw_before := Vector2.ZERO
		var rw_clip: Stage.Clip=null
		var map_frame_before := -1
		var mouse_walk: bool = hd and stage.root.fields.get("mou_con")=="on"
		var landing: bool = hd and stage.root.frame==(534 if stage.part=="part1" else 347)
		if (landing or ((live_input_active or mouse_walk) and in_exploration())) and stage.root.named.has("bj_d"):
			var bg_clip: Stage.Clip=stage.root.named.get("bj_d")
			if bg_clip!=null and (landing or bg_clip.frame!=_last_live_map):
				_last_live_map=bg_clip.frame
				_nudge_spawn_out_of_wall(stage.root.named.get("rw"))
		# Movement commits one final 5 px step on release. Clamp that
		# step too, otherwise tapping at an inactive gate leaks offstage.
		var release_step := stage.root.frame==(536 if stage.part=="part1" else 349)
		if (mouse_walk or (live_input_active and (has_live_direction() or release_step))) and in_exploration() and stage.root.named.has("bj_d"):
			rw_clip=stage.root.named.get("rw")
			var bg_clip: Stage.Clip=stage.root.named.get("bj_d")
			if bg_clip!=null:
				map_frame_before=bg_clip.frame
			if rw_clip!=null:
				rw_before=rw_clip.local_transform().origin
		step_game()
		if rw_clip!=null:
			try_corner_slide(rw_before,rw_clip)
			clamp_live_rw(rw_clip,map_frame_before,rw_before)
		elapsed -= interval
		interval=tick_seconds()
		steps += 1
		queue_redraw()
	if steps >= budget:
		elapsed = minf(elapsed,interval)

func step_game() -> void:
	stage.step()
	if hd:
		Medicine.after_step(stage)
	if hd and ui.pending_gear>=0:
		ui.finish_bag_entry(self)
	if debug_layer:
		debug_layer.after_step()
	if rack:
		rack.consume(stage)
		sync_speech()
		var surface := ""
		if is_instance_valid(environment_preview) and stage.root.named.has("rw"):
			surface=environment_preview.call("current_surface_material")
		rack.steps.update(stage,rack,surface)
	if stage.part=="part1" and stage.root.frame==4131 and not completed:
		completed=true
		if jump_save:
			return
		var result := store.capture_clear(stage)
		tip="通关记录已保存" if result==OK else "通关记录保存失败"
		tip_until=Time.get_ticks_msec()+3000
	elif stage.part=="part2" and stage.root.frame==348:
		if not transfer.is_empty():
			original_slot=stage.shared.data
			importing=store.inherit_at_start(stage,transfer)
			transfer={}
			if not importing:
				tip="继承失败"
				tip_until=Time.get_ticks_msec()+2400
		elif importing:
			stage.shared.data=original_slot
			original_slot={}
			importing=false
			tip="已继承上部通关记录"
			tip_until=Time.get_ticks_msec()+2400

func select_slot(slot: int) -> void:
	if importing or not transfer.is_empty() or slot<1 or slot>3:
		return
	store.slot=slot
	stage.shared.data=store.load_slot()
	tip="存档  ·  %d"%slot
	tip_until=Time.get_ticks_msec()+1600

func title_action(action: String) -> void:
	if not at_title():
		return
	if action=="switch":
		initialize("part2" if stage.part=="part1" else "part1",save_root)
		return
	if action=="inherit":
		if stage.part!="part2":
			return
		transfer=store.load_clear()
		if transfer.is_empty():
			tip="此槽暂无上部通关记录"
			tip_until=Time.get_ticks_msec()+2200
			return
	if action=="load" and stage.shared.data.get("sy_jump",false):
		jump_save=true
		stage.saved=Callable()
		if debug_layer:
			debug_layer.session=weakref(stage)
	var id: int=ui.LOAD[stage.part] if action=="load" else ui.START[stage.part]
	stage.button_event(find_id(stage.root,id),"release")

func _input(event: InputEvent) -> void:
	if not store or (debug_layer and debug_layer.panel_input(event)):
		return
	var previous_hot := ui.hot
	var previous_hover := ui.hud.hover_id
	if hd and ui.handle(self,event):
		if rack.closing:
			return
		rack.controls(ui,paused)
		battle.visible=ui.page==""
		if event is InputEventMouseMotion:
			if (ui.hot!="" and previous_hot!=ui.hot) or (ui.hud.hover_id>=0 and previous_hover!=ui.hud.hover_id):
				rack.menu_sound(false)
		elif (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed and ui.held!="mute"):
			rack.menu_sound(true)
		rack.consume(stage)
		sync_speech()
		return
	if event is InputEventKey and not event.echo:
		if hd and event.keycode in HD_DIR_KEYS:
			var dkey: Array = HD_DIR_KEYS[event.keycode]
			var flash_code: int = dkey[1]
			if event.pressed:
				held_dir_codes[event.keycode]=flash_code
				live_input_active=true
				stage.keypress(dkey[0],flash_code,true)
			else:
				held_dir_codes.erase(event.keycode)
				var still_held := flash_code in held_dir_codes.values()
				if not still_held:
					stage.keypress(dkey[0],flash_code,false)
					# Smoothly continue moving if another directional key is still held.
					if not held_dir_codes.is_empty():
						var fallback_code: int = held_dir_codes.values()[-1]
						var dir_id: int = CODE_TO_DIR.get(fallback_code,0)
						if dir_id>0:
							stage.keypress(DIR_NAMES[dir_id],fallback_code,true)
			if rack:
				rack.consume(stage)
				sync_speech()
			queue_redraw()
			return
		if hd and event.pressed and event.keycode in [KEY_SPACE,KEY_ENTER,KEY_KP_ENTER] and ui.page=="" and not at_title() and not ui.in_equipment(stage) and not ui.hud.is_battle(stage):
			if paused:
				return
			if _advance_hd_dialogue():
				get_viewport().set_input_as_handled()
				queue_redraw()
				return
		if hd and event.keycode in [KEY_ENTER,KEY_KP_ENTER] and ui.page=="":
			stage.keypress("Space",32,event.pressed)
			if rack:
				rack.consume(stage)
				sync_speech()
			queue_redraw()
			return
		if event.keycode in KEYS:
			var key: Array = KEYS[event.keycode]
			stage.keypress(key[0],key[1],event.pressed)
		elif event.pressed and not importing and transfer.is_empty() and event.keycode in [KEY_F1,KEY_F2,KEY_F3]:
			select_slot(event.keycode-KEY_F1+1)
		elif event.pressed and event.keycode==KEY_TAB and completed:
			initialize("part2",save_root)
		elif event.pressed and at_title():
			if event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
				title_action("new")
			elif event.keycode==KEY_I and stage.part=="part2":
				title_action("inherit")
			elif event.keycode==KEY_TAB:
				title_action("switch")
	elif event is InputEventMouse:
		var gear := hd and ui.in_equipment(stage)
		if gear:
			ui.equip_mouse=true
		stage.cursor = ui.hud.local_point(self,event) if gear else get_local_mouse_position()
		var picked := pick(stage.root,stage.cursor)
		if hover!=picked:
			if hover!=null:
				hover.hover=false
				stage.button_event(hover,"rollOut")
			hover=picked
			if hover!=null:
				hover.hover=true
				stage.button_event(hover,"rollOver")
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				down = picked
				if down!=null:
					down.down=true
					if gear:
						ui.press_equipment(self,down)
					else:
						stage.button_event(down,"press")
			elif down!=null:
				down.down=false
				stage.button_event(down,"release" if down==picked else "releaseOutside")
				down=null
	if rack:
		rack.consume(stage)
		sync_speech()
	queue_redraw()

func find_id(c: Stage.Clip, id: int) -> Stage.Clip:
	for child in c.layers.values():
		if child.id==id:
			return child
		var result := find_id(child,id)
		if result:
			return result
	return null

func make_button_child(c: Stage.Clip, state: Dictionary) -> Stage.Clip:
	var child := Stage.Clip.new(int(state.id))
	child.instance = state
	child.parent = weakref(c)
	return child

func pick(c: Stage.Clip, q: Vector2) -> Stage.Clip:
	if not c.fields.get("_visible",true):
		return null
	if stage.buttons.has(str(c.id)):
		for state in stage.buttons[str(c.id)].states:
			if "HitTest" in state.states:
				var piece := make_button_child(c,state)
				if stage.bounds(piece).has_point(q):
					return c
	var children := c.layers.values()
	children.reverse()
	for child in children:
		var result := pick(child,q)
		if result:
			return result
	return null

func texture(id: int, sym: Dictionary, ratio: int) -> Texture2D:
	var slot := roundi(ratio*9.0/65535) if sym.type=="morph" else 0
	var key := Vector2i(id,slot)
	if not textures.has(key):
		var entry: Array = sym.images[slot] if sym.type=="morph" else [sym.start,sym.size]
		var img := Image.new()
		var source := pack
		if hd and detailed.has(str(id)):
			entry=detailed[str(id)]
			source=vectors
		var err := img.load_png_from_buffer(source.slice(int(entry[0]),int(entry[0]+entry[1])))
		if err!=OK:
			stage.faults.append("PNG "+str(id))
			return null
		textures[key] = ImageTexture.create_from_image(img)
	return textures[key]

func _draw() -> void:
	if not store:
		return
	if hd and Cutscene.active(stage):
		Cutscene.captions(self)
	elif not hd or (not at_title() and not ui.in_equipment(stage)):
		if not hd:
			draw_rect(Rect2(Vector2.ZERO,SIZE),Color.WHITE)
		paint(stage.root,Transform2D.IDENTITY,Color.WHITE)
		composite.finish(self)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if hd:
		ui.draw(self)
		return
	if at_title() or completed:
		var hint := "Tab  切到下部" if stage.part=="part1" else "Tab  切到上部"
		draw_rect(Rect2(387,6,105,22),Color(0.04,0.04,0.04,0.85))
		draw_string(FONT,Vector2(387,22),hint,HORIZONTAL_ALIGNMENT_CENTER,105,12,Color.BEIGE)
		if stage.part=="part2":
			draw_rect(Rect2(357,30,135,22),Color(0.04,0.04,0.04,0.85))
			draw_string(FONT,Vector2(357,46),"I  继承上部  ·  槽 %d"%store.slot,HORIZONTAL_ALIGNMENT_CENTER,135,12,Color.BEIGE)
	if Time.get_ticks_msec() < tip_until:
		draw_rect(Rect2(165,10,170,25),Color(0.04,0.04,0.04,0.85))
		draw_string(FONT,Vector2(165,28),tip,HORIZONTAL_ALIGNMENT_CENTER,170,14,Color.BEIGE)

func paint_projected(c: Stage.Clip, base: Transform2D, target: CanvasItem) -> void:
	# Geometry already includes the global transform. Reapply the parent color
	# chain once, from root to leaf, for both detached actors and terrain.
	var ancestors: Array[Stage.Clip]=[]
	var cursor := c
	while cursor.parent!=null:
		cursor=cursor.parent.get_ref()
		if cursor==null or not cursor.fields.get("_visible",true):
			return
		ancestors.push_front(cursor)
	var tint := Color.WHITE
	var bias := Color(0,0,0,0)
	for ancestor in ancestors:
		var color: Dictionary=ancestor.instance.get("color",{})
		tint.a*=float(ancestor.fields.get("_alpha",float(color.get("alphaMultTerm",256))*100/256))/100
		for n in 3:
			var prefix: String=["red","green","blue"][n]
			bias[n]+=tint[n]*float(color.get(prefix+"AddTerm",0))/255.0
			tint[n]*=float(color.get(prefix+"MultTerm",256))/256
	paint(c,base,tint,target,bias)

func paint(c: Stage.Clip, base: Transform2D, tint: Color, target: CanvasItem = null, bias:=Color(0,0,0,0), masks: Array=[]) -> void:
	if target==null:
		target=self
	if hd and ui.should_suppress_flash_node(stage,c):
		return
	if projected.has(c) and (target==self or (target.has_meta("terrain") and c!=target.get_parent().get("clip"))):
		return
	if preview_title and at_title() and c==stage.root.layers.get(1) and c.id in [20,58]:
		return
	if not c.fields.get("_visible",true):
		return
	var local := c.local_transform()
	for key in c.instance.get("events",[]):
		if "startDrag" in str(stage.actions[key]):
			local.origin=stage.cursor
	var m := base * local
	var color: Dictionary = c.instance.get("color",{})
	tint.a *= float(c.fields.get("_alpha",float(color.get("alphaMultTerm",256))*100/256))/100
	if tint.a<=0.001:
		return
	for n in 3:
		var prefix: String = ["red","green","blue"][n]
		bias[n]+=tint[n]*float(color.get(prefix+"AddTerm",0))/255.0
		tint[n] *= float(color.get(prefix+"MultTerm",256))/256
	var id := str(c.id)
	var sym: Variant = stage.library.get(id)
	if sym==null:
		# ClipDepth is inclusive and applies to siblings in this container only.
		var active := []
		for depth in c.layers:
			var child: Stage.Clip=c.layers[depth]
			for i in range(active.size()-1,-1,-1):
				if depth>active[i].until_depth:
					active.remove_at(i)
			if child.instance.has("mask_to"):
				var group := []
				composite.collect(stage,child,m,group)
				active.append({"until_depth":child.instance.mask_to,"group":group})
			else:
				paint(child,m,tint,target,bias,masks if active.is_empty() else masks+active)
		return
	var equipment: bool= hd and target==self and c.parent!=null and c.parent.get_ref()==stage.root and ui.in_equipment(stage)
	if sym.type=="button":
		if equipment and ui.equip_button(self,c,sym,m):
			return
		var pose := "Down" if c.down else ("Over" if c.hover else "Up")
		for state in sym.states:
			if pose in state.states:
				var child := make_button_child(c,state)
				if stage.timelines.has(str(child.id)):
					paint_static(child,m,tint,target,bias,masks)
				else:
					paint(child,m,tint,target,bias,masks)
		return
	var rect := stage.symbol_rect(sym)
	var extent := Rect2(Vector2.ZERO,SIZE) if target==self else target.get_viewport_rect()
	if not (m * rect).intersects(extent):
		return
	if hd and target==self and c.id in ([662,629] if stage.part=="part1" else [199,1181]):
		draw_set_transform_matrix(Transform2D.IDENTITY)
		ui.panel(self,m*rect,ui.INK,tint.a)
		return
	if sym.type=="text":
		if sym.has("runs"):
			if not masks.is_empty() and composite.labels.has(c.id):
				var label: Array=composite.labels[c.id]
				composite.render(target,label[0],label[1],m,tint,bias,masks)
			else:
				draw_records(target,m,sym.runs,tint,equipment,bias)
			return
		var content: Variant = sym.text
		if sym["var"]!="":
			content = stage.resolve(c.parent.get_ref(),sym["var"])
			if content is Stage.Clip:
				content = c.parent.get_ref().fields.get(sym["var"])
			if content==null:
				content = sym.text
		if content==null or str(content)=="":
			return
		var ink := Color8(int(sym.color[0]),int(sym.color[1]),int(sym.color[2]),int(sym.color[3]))
		if equipment:
			ink=ui.PAPER if sym["var"]!="" else ui.GOLD
		var font_px := maxi(12,roundi(float(sym.size)*3))
		var txt := str(content)
		if content is float and is_equal_approx(content,round(content)):
			txt = str(int(content))
		target.draw_set_transform_matrix(m * Transform2D.IDENTITY.scaled(Vector2.ONE/3))
		var align := [HORIZONTAL_ALIGNMENT_LEFT,HORIZONTAL_ALIGNMENT_RIGHT,HORIZONTAL_ALIGNMENT_CENTER,HORIZONTAL_ALIGNMENT_FILL]
		var at := rect.position*3+Vector2(0,font_px*0.88)
		var color_ink := ink*tint+bias
		if hd and not equipment:
			color_ink=story_ink(color_ink)
			target.draw_multiline_string_outline(FONT,at,txt,align[sym.align],rect.size.x*3+3,font_px,-1,4,Color("0a1820",color_ink.a))
		target.draw_multiline_string(FONT,at,txt,align[sym.align],rect.size.x*3+3,font_px,-1,color_ink)
	else:
		if hd and masks.is_empty() and c.id in ([42,274,1449] if stage.part=="part1" else [1,349,711,1198,2172,2173,1296]):
			var white := c.id==1449 if stage.part=="part1" else c.id in [1198,2172,2173]
			target.draw_set_transform_matrix(m)
			target.draw_rect(rect,Color("b5a684" if white else "10232c",tint.a*(.56 if white else .84)))
			return
		var tex := texture(c.id,sym,int(c.instance.get("ratio",0)))
		if tex!=null:
			composite.render(target,tex,rect,m,tint,bias,masks)
			if equipment:
				ui.equip_paper(self,c.id,m*rect)

func story_ink(ink: Color) -> Color:
	# Preserve the authored tint and fade timing on both dark and bright cuts.
	return ink.lerp(Color("ffe7bc",ink.a),.8*(1.-smoothstep(.22,.68,ink.get_luminance())))

func draw_records(target: CanvasItem, m: Transform2D, runs: Array, tint: Color, equipment: bool, bias:=Color(0,0,0,0)) -> void:
	# X and Y are baseline positions in twips. Advance is independent of the new font.
	target.draw_set_transform_matrix(m*Transform2D.IDENTITY.scaled(Vector2.ONE/3))
	for run in runs:
		var ink := Color8(int(run.ink[0]),int(run.ink[1]),int(run.ink[2]),int(run.ink[3]))
		if equipment:
			ink=ui.GOLD
		var at := Vector2(run.x,run.y)*.15
		var px := maxi(1,roundi(float(run.height)*.15))
		var color_ink := ink*tint+bias
		if hd and not equipment:
			color_ink=story_ink(color_ink)
		for i in run.steps.size():
			if hd and not equipment:
				target.draw_char_outline(FONT,at,run.text[i],px,4,Color("0a1820",color_ink.a))
			target.draw_char(FONT,at,run.text[i],px,color_ink)
			at.x+=float(run.steps[i])*.15

func paint_static(c: Stage.Clip, base: Transform2D, tint: Color, target: CanvasItem, bias: Color, masks: Array) -> void:
	if target==null:
		target=self
	# A button visual record can itself contain a sprite. Drawing must not
	# execute a second copy of its scripts.
	var change: Array = stage.timelines[str(c.id)].changes.get("1",[[],[]])
	for state in change[1]:
		var child := make_button_child(c,state)
		if stage.timelines.has(str(child.id)):
			paint_static(child,base*c.local_transform(),tint,target,bias,masks)
		else:
			paint(child,base*c.local_transform(),tint,target,bias,masks)
