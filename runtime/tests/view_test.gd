extends SceneTree
const View = preload("res://src/shared/source_view.gd")
var view := View.new()
var errors := 0
var folder := OS.get_cmdline_user_args()[0]

func _initialize() -> void:
	probe.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ",label)
		errors += 1

func capture(label: String) -> void:
	view.queue_redraw()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.save_png(folder.path_join(label+".png"))==OK, label)
	print(label," frame=",view.stage.root.frame," size=",img.get_size()," cache=",view.textures.size())

func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	view._input(e)
	e.pressed = false
	view._input(e)

func advance(frame: int, limit: int) -> void:
	for i in limit:
		if view.stage.root.frame==frame and not view.stage.root.playing:
			return
		if i%7==0:
			key(KEY_SPACE)
		view.stage.step()
	check(false,"failed to reach "+str(frame))

func probe() -> void:
	root.add_child(view)
	view.paused = true
	view.initialize("part1",folder)
	advance(41,60)
	for i in 40:
		view.stage.step()
	await capture("title")
	var button := view.pick(view.stage.root,Vector2(260.75,245.2))
	check(button!=null and button.id==28,"new game hit area")
	check(view.stage.button_event(button,"release"),"release")
	advance(540,700)
	check(view.stage.root.fields.get("all_talk")=="嗯？……","text")
	for i in 20:
		view.stage.step()
	await capture("dialogue")
	advance(535,220)
	for i in 18:
		view.stage.step()
	await capture("map15")
	key(KEY_Z)
	for i in 12:
		view.stage.step()
	await capture("gear")
	check(view.stage.root.frame>=4189,"gear")
	check(view.stage.faults.is_empty(),str(view.stage.faults))
	print("SY_WINDOW errors=",errors)
	view.queue_free()
	await process_frame
	quit(1 if errors else 0)
