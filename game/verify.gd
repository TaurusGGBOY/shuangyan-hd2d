extends SceneTree

var failures := 0

func check(result: bool, message: String) -> void:
	if not result:
		push_error(message)
		failures += 1

func _initialize() -> void:
	verify.call_deferred()

func verify() -> void:
	var scene = preload("res://gallery.tscn").instantiate()
	root.add_child(scene)
	for i in scene.COUNT:
		scene.select(i)
		check(scene.item.mesh != null and scene.item.mesh.get_surface_count() > 0, "Missing surface")
		check(scene.item.transform.is_finite() and scene.pivot.transform.is_finite(), "Invalid transform")
		check(scene.caption.text.ends_with(scene.order[i]) and not scene.NAMES[scene.order[i]].is_empty(), "Incorrect label")
	scene.select(-1)
	check(scene.cursor == scene.COUNT - 1, "Wraparound")
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_RIGHT
	scene._unhandled_key_input(event)
	check(scene.cursor == 0, "Next")
	event.keycode = KEY_SPACE
	scene._unhandled_key_input(event)
	check(not scene.spinning, "Pause")
	scene.free()
	core_checks()
	print("Public checks: ", failures, " failures")
	quit(0 if failures == 0 else 1)

func core_checks() -> void:
	const Stage = preload("res://src/shared/sy_stage.gd")
	const MapBuilder = preload("res://view/sy_map_builder_3d.gd")
	var stage := Stage.new()
	stage.timelines = {"0":{"length":2,"changes":{},"scripts":{"1":["init"],"2":["next"]}}}
	stage.actions = {"init":[["=","sample",7]],"next":[["+=","sample",3]]}
	stage.seek(stage.root, 1)
	check(stage.root.fields.sample == 7, "First frame")
	stage.seek(stage.root, 2)
	check(stage.root.fields.sample == 10 and stage.faults.is_empty(), "Second frame")
	stage.seek(stage.root, 1)
	check(stage.root.fields.sample == 7, "Seek backwards")
	var row := {"grid":["sb"],"levels":["20"]}
	check(is_equal_approx(MapBuilder.level(row, 0, 0), 2.0 * MapBuilder.TERRACE), "Terrace")
	check(is_equal_approx(MapBuilder.level(row, 1, 0), MapBuilder.WATER), "Water")
