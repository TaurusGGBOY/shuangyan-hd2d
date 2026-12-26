extends Node3D
## Both presentations share the original stage and inputs.
const SourceView = preload("res://src/shared/source_view.gd")
var view := SourceView.new()
var closing := false

func _ready() -> void:
	get_tree().auto_accept_quit=false
	var canvas := CanvasLayer.new()
	add_child(canvas)
	canvas.add_child(view)
	view.hd="--source" not in OS.get_cmdline_user_args()
	view.quit_requested.connect(shutdown)
	view.initialize("part2" if "--part2" in OS.get_cmdline_user_args() else "part1",view.save_root)
	if view.hd:
		var preview: Node3D=load("res://view/environment_preview.gd").new()
		add_child(preview)
		preview.call("setup",view)
	preload("res://view/sy_debug_modifier.gd").mount(self,view)

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not closing:
		if view.hd and not view.at_title():
			if view.debug_layer and view.debug_layer.visible:
				view.debug_layer.close_panel()
			view.ui.session.ask(view,"quit")
			view.battle.visible=false
			view.rack.controls(view.ui,true)
		else:
			shutdown()

func shutdown() -> void:
	if closing:
		return
	closing=true
	view.paused=true
	view.set_process_input(false)
	var ok := true
	if view.rack!=null:
		ok=await view.rack.drain()
	get_tree().quit(0 if ok else 1)
