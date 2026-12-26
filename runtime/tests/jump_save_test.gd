extends "res://tests/session_menu_test.gd"
## Round trips use the real menu, AS save and AS Continue. No user's save root.
func run() -> void:
	boot=GAME.instantiate()
	view=boot.view
	view.save_root=saves
	root.add_child(boot)
	view.set_process(false)
	for part in ["part1","part2"]:
		var upper:bool=part=="part1"
		view.initialize(part,saves)
		view.store.slot=1
		key(KEY_ENTER)
		advance_to_map(upper)
		check(view.save_from_menu(),"normal save")
		var original: Dictionary=view.store.load_slot()
		check(not original.is_empty() and not original.has("sy_jump"),"normal payload")
		var m:int=19 if upper else 2
		check(view.debug_layer.jump(part,"map",m),"jump to map")
		check(view.jump_save and not view.stage.saved.is_valid(),"no autosave")
		check(not view.save_from_menu(),"explicit confirm required")
		view.stage.root.fields.itm_zxc=12
		key(KEY_F5)
		check(view.ui.page=="save","open save slots")
		key(KEY_ENTER)
		check(view.ui.page=="confirm" and not view.ui.session.accept_selected,"protect occupied slot")
		key(KEY_ENTER)
		check(view.ui.page=="save" and view.store.load_slot()==original,"cancel protects original")
		key(KEY_F3)
		key(KEY_ENTER)
		check(view.ui.page=="confirm" and not FileAccess.file_exists(view.store.path()),"empty slot confirm")
		await shot(part+"-jump")
		key(KEY_RIGHT)
		key(KEY_ENTER)
		var data:Dictionary=view.store.load_slot()
		check(view.ui.page=="" and data.get("sy_jump",false),"jump payload complete")
		check(not view.stage.saved.is_valid(),"no automatic writes after save")
		if errors: break
		view.stage.root.fields.itm_zxc=1
		key(KEY_L)
		check("直跳" in view.ui.session.slot_times[2],"marked load slot")
		await shot(part+"-marked")
		key(KEY_F3)
		key(KEY_ENTER)
		key(KEY_RIGHT)
		key(KEY_ENTER)
		advance_to_map(upper)
		check(view.stage.root.fields.map_n==m and view.stage.root.fields.itm_zxc==12,"recover party and map")
		check(view.jump_save and view.debug_layer.isolated() and not view.stage.saved.is_valid(),"marked session")
		key(KEY_L)
		key(KEY_F1)
		key(KEY_ENTER)
		key(KEY_RIGHT)
		key(KEY_ENTER)
		advance_to_map(upper)
		check(not view.jump_save and view.stage.saved.is_valid() and not view.debug_layer.isolated(),"normal slot restores")
		check(view.store.load_slot()==original,"original unchanged")
	cleanup()
	check(await view.rack.drain(),"drain")
	boot.queue_free()
	await process_frame
	await process_frame
	print("SY_JUMP_SAVE checks=",checks," errors=",errors)
	quit(1 if errors else 0)
