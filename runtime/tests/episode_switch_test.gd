extends SceneTree
const View = preload("res://src/shared/source_view.gd")
var errors := 0

func _initialize() -> void:
	test.call_deferred()

func test() -> void:
	var view := View.new()
	root.add_child(view)
	view.paused=true
	view.initialize("part1","user://sy-read-only-fixture")
	for episode in ["part1","part2","part1"]:
		for tick in 240:
			if view.at_title():
				break
			view.stage.step()
		if not view.at_title() or view.stage.part!=episode or not view.stage.faults.is_empty():
			errors+=1
		var pointer := Vector2(260.75,245.2) if episode=="part1" else Vector2(257.8,215.2)
		var button := view.pick(view.stage.root,pointer)
		if not button or button.id!=(28 if episode=="part1" else 91):
			errors+=1
		var key := InputEventKey.new()
		key.keycode=KEY_TAB
		key.pressed=true
		view._input(key)
	view.queue_free()
	await process_frame
	print("SY_EPISODE_SWITCH errors=",errors)
	quit(1 if errors else 0)
