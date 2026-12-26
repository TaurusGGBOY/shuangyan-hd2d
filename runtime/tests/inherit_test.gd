extends SceneTree
const View = preload("res://src/shared/source_view.gd")
const Store = preload("res://src/shared/save_store.gd")
var view := View.new()
var errors := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		errors+=1
		printerr("FAIL ",label," frame=",view.stage.root.frame)

func send(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode=code
	e.pressed=true
	view._input(e)

func until(frame: int, limit: int) -> bool:
	for t in limit:
		if view.stage.root.frame==frame and not view.stage.root.playing and not view.importing and view.transfer.is_empty():
			return true
		if t%6==0:
			send(KEY_SPACE)
		view.step_game()
	return false

func _initialize() -> void:
	run_test.call_deferred()

func run_test() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=2 or args[0].get_base_dir() not in ["/tmp/codextmp","C:/tmp/codextmp"] \
			or not args[0].get_file().begins_with("sy-save.") or args[0]!=args[0].simplify_path() \
			or args[1] not in ["write","read"]:
		quit(1)
		return
	var base := args[0]
	var write := args[1]=="write"
	var upper := Store.new("part1",base)
	var lower := Store.new("part2",base)
	upper.slot=2
	lower.slot=2
	root.add_child(view)
	view.paused=true
	if write:
		view.initialize("part1",base)
		send(KEY_F2)
		check(until(41,160),"title")
		send(KEY_ENTER)
		check(until(535,1100),"upper start")
		check(upper.capture_clear(view.stage)==ERR_INVALID_DATA,"refuse incomplete run")
		# Boundary fixture for a nontrivial save; full ending reached without
		# injection separately in walk_part1_test.
		view.stage.root.fields.merge({"scen":15,"qs_lev":4,"qs_exp":17.5,"itm_zxc":7,
			"itm_we_n5":3,"itm_we_m5":"铁剑","itm_we_r5":1,"itm_esp_n1":99},true)
		view.stage.seek(view.stage.root,4131)
		view.step_game()
		check(view.completed and not upper.load_clear().is_empty(),"completion")
		check(Store.new("part1",base).load_clear().is_empty(),"other slot")
		send(KEY_TAB)
		check(view.stage.part=="part2" and view.store.slot==2,"slot carried")
		check(until(132,260),"lower title")
		send(KEY_I)
		check(until(348,1800),"inherit")
		check(lower.load_slot().is_empty(),"no autosave")
	else:
		view.initialize("part2",base)
		check(until(132,260),"cold title")
		send(KEY_I)
		check(view.at_title() and view.transfer.is_empty(),"empty clear slot")
		send(KEY_F2)
		check(lower.complete(view.stage.shared.data),"lower complete")
		check(view.stage.button_event(view.find_id(view.stage.root,96),"release"),"continue")
		check(until(348,100),"cold load")
	var v := view.stage.root.fields
	check(v.get("qs_lev")==4 and v.get("qs_exp")==17.5 and v.get("qs_lif")==105,"native recalculation "+str([v.get("qs_lev"),v.get("qs_exp"),v.get("qs_lif")]))
	check(v.get("itm_mon")==3000 and v.get("itm_zxc")==7 and v.get("itm_esp_n1")!=99,"money and medicines")
	check(v.get("itm_we_n5")==3 and v.get("itm_we_m5")=="铁剑","gear")
	check(v.get("scen")==0 and v.get("map_n")==1 and v.get("jiaose2")==0 and v.get("scen_e")==1,"story")
	check(view.stage.resolve(view.stage.root,"rw._x")==319,"map coordinate")
	if write:
		send(KEY_S)
		for i in 16:
			view.step_game()
		check(lower.complete(lower.load_slot()),"lower wrote S")
	check(view.stage.faults.is_empty(),str(view.stage.faults))
	print("SY_INHERIT ",args[1]," errors=",errors)
	view.queue_free()
	await process_frame
	quit(1 if errors else 0)
