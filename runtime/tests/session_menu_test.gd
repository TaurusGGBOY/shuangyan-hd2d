extends SceneTree
## godot --headless --audio-driver Dummy --path game --script res://tests/session_menu_test.gd
## Metal: omit --headless, append -- /tmp/codextmp/sy-menu.<run>. No OS input.
const GAME := preload("res://scenes/shuangyan_hd2d.tscn")
const Store := preload("res://src/shared/save_store.gd")
var boot: Variant
var view: Variant
var saves := "/tmp/codextmp/sy-menu-test-%d"%OS.get_process_id()
var shots := ""
var checks := 0
var errors := 0

func _initialize() -> void:
	if AudioServer.get_driver_name()!="Dummy" or DirAccess.dir_exists_absolute(saves):
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		shots=args[0].simplify_path()
		if shots.get_base_dir()!="/tmp/codextmp" or not shots.get_file().begins_with("sy-menu."):
			quit(2)
			return
		DirAccess.make_dir_recursive_absolute(shots)
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",what," frame=",view.stage.root.frame," page=",view.ui.page," tip=",view.tip)

func key(code: Key, ctrl := false) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode=code
		event.pressed=pressed
		event.ctrl_pressed=ctrl
		root.push_input(event,true)

func pointer(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position=view.get_global_transform_with_canvas()*point
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=pressed
	root.push_input(event,true)

func center(id: String) -> Vector2:
	if id=="menu":
		var rect: Rect2=view.ui.menu_rect(view)
		check(rect.has_area(),"visible game menu")
		return rect.get_center()
	for cell in view.ui.cells(view):
		if cell[0]==id:
			return cell[1].get_center()
	check(false,"missing "+id)
	return Vector2(-1,-1)

func click(id: String) -> void:
	var point := center(id)
	pointer(point,true)
	pointer(point,false)

func shot(name_: String) -> void:
	if shots=="":
		return
	view.queue_redraw()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_jpg(shots.path_join(name_+".jpg"),.94)==OK,"screenshot")
	print("SY_MENU_SHOT ",name_," ",image.get_size())

func advance_to_map(upper: bool) -> void:
	for i in 2400:
		if view.stage.root.frame==(535 if upper else 348) and view.in_exploration():
			return
		if i%6==0 and view.stage.root.frame not in [51,142]:
			key(KEY_SPACE)
		view.step_game()
	check(false,"reach exploration")

func exercise(upper: bool) -> void:
	var part := "part1" if upper else "part2"
	var chapter := "上部" if upper else "下部"
	check(view.stage.part==part and view.at_title(),"title "+part)
	key(KEY_L)
	check(view.ui.slot_cards==["空槽","空槽","空槽"],"empty slots isolated")
	key(KEY_ENTER)
	check(view.at_title() and view.ui.page=="load" and "空槽" in view.tip,"empty title slot")
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	advance_to_map(upper)
	if errors:
		return
	var initial_stage: Variant=view.stage
	var xy: Vector2=view.stage.root.named.rw.local_transform().origin
	var curr_map: int=view.stage.root.fields.map_n
	var initial_slot: int=view.store.slot
	view.tip_until=0
	if upper:
		await shot("map")
	click("menu")
	check(view.paused and view.ui.page=="settings","mouse opens menu")
	var labels := {}
	for cell in view.ui.cells(view):
		labels[cell[0]]=cell[2]
	check([labels.save,labels.load,labels.title,labels.quit]==["存档","读档","返回主菜单","结束游戏"],"four buttons")
	check("继续游戏" in labels.close,"resume")
	if upper:
		await shot("menu")
		click("mute")
		check(view.ui.muted and view.rack.silent,"mute from game menu")
		await shot("muted")
		click("mute")
		check(not view.ui.muted and not view.rack.silent,"restore sound")
	click("load")
	click("slot2")
	click("confirm")
	check(view.ui.page=="load" and view.stage==initial_stage and "空槽" in view.tip,"empty slot keeps gameplay")
	click("close")
	check(view.ui.page=="settings" and view.store.slot==initial_slot,"cancel restores slot and parent")
	click("history")
	key(KEY_ESCAPE)
	check(view.ui.page=="settings","history returns to parent")
	click("close")
	check(view.in_exploration() and not view.paused,"resume")
	var store := Store.new(part,saves)
	var records := []
	for i in 3:
		store.slot=i+1
		view.stage.root.fields.qs_exp=(10 if upper else 20)+i+.5
		view.stage.root.fields.itm_zxc=4+i
		view.stage.root.named.rw.fields._x=xy.x-5*i
		if not upper:
			view.stage.root.fields.itm_mon=752+i
		if i==0:
			key(KEY_ESCAPE)
			key(KEY_TAB)
			key(KEY_ENTER)
		elif i==1:
			key(KEY_S,true)
		else:
			key(KEY_F5)
		check(view.ui.page=="save","open save")
		if i==1:
			click("slot2")
			click("confirm")
		else:
			key(KEY_F1+i)
			key(KEY_ENTER)
		var data := store.load_slot()
		check(store.complete(data) and not view.paused and "已保存" in view.tip,"immediate complete save")
		check(view.ui.menu_rect(view).has_area(),"menu remains clickable beside the save notice")
		if upper and i==0:
			await shot("saved")
		if data.is_empty():
			return
		check(data.sfz_data.map_x==xy.x-5*i and data.sfz_data.map_n==curr_map,"map and position persisted")
		records.append(data)
	# Overwrite needs a second explicit action and defaults to keeping the file.
	view.stage.root.fields.qs_exp=999
	key(KEY_F5)
	key(KEY_ENTER)
	check(view.ui.page=="confirm" and not view.ui.session.accept_selected,"overwrite defaults to cancel")
	key(KEY_ENTER)
	check(view.ui.page=="save" and store.load_slot()==records[2],"cancel overwrite")
	key(KEY_ESCAPE)
	view.stage.root.fields.qs_exp=records[2].sfz_data.qs_exp
	click("menu")
	click("save")
	click("slot3")
	click("confirm")
	click("accept")
	check(view.in_exploration() and store.load_slot()==records[2],"mouse overwrite confirmed")
	for i in 3:
		view.stage.root.fields.qs_exp=999
		var before: Variant=view.stage
		if i==0:
			key(KEY_ESCAPE)
			click("load")
		else:
			key(KEY_L)
		check(view.ui.page=="load","load opened")
		if i==1:
			click("slot2")
			if not upper:
				await shot("load")
			click("confirm")
		else:
			key(KEY_F1+i)
			key(KEY_ENTER)
		check(view.ui.page=="confirm" and not view.ui.session.accept_selected,"load defaults to cancel")
		if not upper and i==1:
			await shot("read-warning")
		key(KEY_H)
		key(KEY_F5)
		key(KEY_ENTER)
		check(view.ui.page=="load" and view.stage==before and view.stage.root.fields.qs_exp==999,"cancel restores gameplay")
		click("confirm")
		if i==1:
			click("accept")
		else:
			key(KEY_RIGHT)
			key(KEY_ENTER)
		check(view.stage!=before and not view.paused and view.ui.page=="","load restarts cleanly")
		advance_to_map(upper)
		var f: Dictionary=view.stage.root.fields
		var saved: Dictionary=records[i].sfz_data
		check(view.store.slot==i+1 and view.stage.part==part,"correct chapter and slot")
		check(f.map_n==saved.map_n and view.stage.resolve(view.stage.root,"rw._x")==saved.map_x and view.stage.resolve(view.stage.root,"rw._y")==saved.map_y,"loaded map position")
		check(f.qs_exp==saved.qs_exp and f.itm_zxc==saved.itm_zxc and f.scen==saved.scen,"loaded stats and story")
		if not upper:
			check(f.itm_mon==saved.itm_mon,"lower money")
		check(view.stage.faults.is_empty() and view.ui.logbook.is_empty(),"no stale history or faults")
		print("SY_MENU_READ ",chapter," slot=",i+1," map=",f.map_n," x=",saved.map_x," exp=",f.qs_exp," herbs=",f.itm_zxc)
		if errors:
			return
	var current: Variant=view.stage
	key(KEY_L)
	key(KEY_F1)
	key(KEY_ENTER)
	store.slot=1
	var invalid := FileAccess.open(store.path(),FileAccess.WRITE)
	invalid.store_string("{}")
	invalid.close()
	click("accept")
	check(view.stage==current and view.ui.page=="load" and "无法读取" in view.tip,"invalid file at confirmation")
	check(store.save(records[0])==OK,"restore test record")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	click("title")
	key(KEY_ESCAPE)
	check(view.stage==current and view.ui.page=="settings","cancel title")
	click("quit")
	pointer(center("accept"),true)
	pointer(center("cancel"),false)
	check(not boot.closing and view.ui.page=="confirm","release outside cannot quit")
	click("cancel")
	check(view.ui.page=="settings" and view.stage==current and not boot.closing,"cancel quit")
	key(KEY_ESCAPE)
	boot.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(view.ui.page=="confirm" and view.paused and not boot.closing,"guard system close")
	key(KEY_ESCAPE)
	check(view.in_exploration() and view.stage==current,"cancel system close")
	# Trigger a real authored dialogue on the running stage.
	current.root.fields.word_lab="lab_ta1"
	current.seek(current.root,538 if upper else 351)
	current.flush()
	for i in 4:
		view.step_game()
	var line := str(current.root.fields.get("all_talk",""))
	check(line!="" and view.rack.voice_player.is_speaking(),"spoken dialogue active")
	key(KEY_F5)
	check(view.ui.page=="" and "对话" in view.tip,"dialogue F5 feedback")
	click("menu")
	click("save")
	check(view.ui.page=="settings" and "对话" in view.ui.session.save_reason(view),"blocked save")
	view.tip_until=0
	if upper:
		await shot("dialogue")
	click("title")
	click("accept")
	check(view.at_title() and not view.paused and not view.rack.voice_player.is_speaking(),"title restores menu and stops speech")
	check(view.stage.part==part and view.ui.page=="" and not boot.closing,"title does not quit")
	key(KEY_L)
	key(KEY_F2)
	key(KEY_ENTER)
	advance_to_map(upper)
	check(view.stage.root.fields.qs_exp==records[1].sfz_data.qs_exp,"title continue")
	await exercise_interruptions(upper)
	for i in 3:
		store.slot=i+1
		check(store.load_slot()==records[i],"no unintended writes")
	if upper:
		key(KEY_ESCAPE)
		click("title")
		key(KEY_RIGHT)
		key(KEY_ENTER)
		key(KEY_TAB)

func exercise_interruptions(upper: bool) -> void:
	var stage: Variant=view.stage
	stage.root.fields.jiaose=3
	if upper:
		stage.run("DefineSprite_733/frame_76/DoAction.as",stage.Clip.new())
	else:
		stage.root.fields.merge({"ema_n":3,"emb_n":1,"emc_n":1,"bat_bj_n":2},true)
	stage.seek(stage.root,531 if upper else 368)
	stage.root.playing=true
	stage.flush()
	key(KEY_ESCAPE)
	check(view.ui.page=="settings" and view.paused,"transition menu")
	if upper:
		await shot("transition")
		if shots!="":
			check(not view.environment_preview.movie._curtain_layer.visible,"transition curtain does not cover menu")
	key(KEY_ESCAPE)
	for i in 140:
		if view.ui.hud.is_battle(stage) and not view.ui.hud.commands(view).is_empty():
			break
		view.step_game()
	check(view.ui.hud.is_battle(stage),"battle reached")
	click("menu")
	click("save")
	check(view.paused and view.ui.page=="settings" and "战斗" in view.ui.session.save_reason(view),"battle blocks save")
	click("load")
	click("slot2")
	click("confirm")
	click("accept")
	advance_to_map(upper)
	check(view.in_exploration() and not view.ui.hud.is_battle(view.stage),"load out of battle")
	stage=view.stage
	stage.seek(stage.root,917 if upper else 260)
	stage.flush()
	check(view.Cutscene.active(stage),"cutscene reached")
	var before: int=stage.root.frame
	click("menu")
	click("save")
	check(view.paused and view.ui.page=="settings" and not view.ui.session.save_reason(view).is_empty(),"cutscene blocks save")
	click("title")
	key(KEY_ENTER)
	click("close")
	check(not view.paused and view.stage==stage and stage.root.frame==before,"cancel returns to same cutscene")
	key(KEY_L)
	key(KEY_F2)
	key(KEY_ENTER)
	key(KEY_RIGHT)
	key(KEY_ENTER)
	advance_to_map(upper)
	check(view.in_exploration() and view.stage!=stage,"load out of cutscene")

func cleanup() -> void:
	for part in ["part1","part2"]:
		var store := Store.new(part,saves)
		for slot in [1,2,3]:
			store.slot=slot
			if FileAccess.file_exists(store.path()):
				DirAccess.remove_absolute(store.path())
		if DirAccess.dir_exists_absolute(store.folder):
			DirAccess.remove_absolute(store.folder)
	if DirAccess.dir_exists_absolute(saves):
		DirAccess.remove_absolute(saves)

func run() -> void:
	boot=GAME.instantiate()
	view=boot.view
	view.save_root=saves
	root.add_child(boot)
	view.set_process(false)
	check(view.store.folder==saves.path_join("part1"),"isolated saves")
	if not errors:
		await exercise(true)
	if not errors:
		await exercise(false)
	cleanup()
	check(not DirAccess.dir_exists_absolute(saves),"no retained test saves")
	if not errors:
		key(KEY_BACKSPACE)
		if shots=="":
			key(KEY_TAB)
			for i in 3:
				key(KEY_DOWN)
			key(KEY_ENTER)
		else:
			click("quit")
		check(view.ui.page=="confirm" and view.ui.session.pending=="quit","quit confirmation")
		await shot("quit")
		view.rack.drain_finished.connect(func():
			print("SY_MENU_DRAIN released=",view.rack.released)
		)
		if shots=="":
			key(KEY_RIGHT)
			key(KEY_ENTER)
		else:
			click("accept")
		check(boot.closing and view.paused and not view.is_processing_input(),"real process exit")
	print("SY_SESSION_MENU checks=",checks," errors=",errors)
	if errors:
		await view.rack.drain()
		quit(1)
