extends SubViewport
## Render a subtree of the live display list. Never advance a second timeline.
var canvas := Node2D.new()
var owner_view: Control
var clip: Variant
var base := Transform2D.IDENTITY
var paper := false

func configure(source: Control, resolution: Vector2i, opaque := false) -> void:
	owner_view=source
	paper=opaque
	size=resolution
	transparent_bg=not opaque
	disable_3d=true
	gui_disable_input=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(canvas)
	canvas.draw.connect(redraw)

func refresh(node: Variant, transform: Transform2D) -> void:
	clip=node
	base=transform
	canvas.queue_redraw()
	render_target_update_mode=SubViewport.UPDATE_ONCE

func redraw() -> void:
	if paper:
		canvas.draw_rect(Rect2(Vector2.ZERO,Vector2(size)),Color.WHITE)
	if clip!=null and is_instance_valid(owner_view):
		owner_view.call("paint_projected",clip,base,canvas)
		owner_view.get("composite").finish(canvas)
