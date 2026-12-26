extends Node3D
## The root timeline supplies dialogue, fades, waits, branch choices and cues.
## Scenery and actors belong to the exploration renderer, never to a canvas.
const Cues = preload("res://view/sy_cutscene_cues.gd")
const PAPER := Color("faedcc")
const GOLD := Color("ffd98e")
const JADE := Color("a4e1cb")
const INK := Color("07151e")
const CURTAIN_COLOR := Color(0.025, 0.045, 0.068)
const TRAVEL := {716:"竹林",717:"码头",718:"无极顶",731:"竹林",732:"码头"}

static var _speaker_data := {}
static var _speaker_by_frame := {}
var cues: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_cutscenes.json"))
var current := ""
var _curtain_layer: CanvasLayer
var _curtain_rect: ColorRect
var _suppressed_fades := []
var _bound_view: Control

func _ensure_layers() -> void:
	if _curtain_layer != null or not is_inside_tree():
		return
	# Full-viewport transition curtain (layer 2: strictly above boot_scene's
	# CanvasLayer(1) SourceView so scene fades cover 100% of every aspect ratio
	# seamlessly with zero 500×350 box seam).
	_curtain_layer = CanvasLayer.new()
	_curtain_layer.name = "TransitionCurtainLayer"
	_curtain_layer.layer = 2
	_curtain_layer.visible = false
	_curtain_rect = ColorRect.new()
	_curtain_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain_rect.color = Color(CURTAIN_COLOR.r, CURTAIN_COLOR.g, CURTAIN_COLOR.b, 0.0)
	_curtain_layer.add_child(_curtain_rect)
	add_child(_curtain_layer)

static func is_travel_map(stage: Variant) -> bool:
	if stage == null or stage.root == null or stage.part != "part1":
		return false
	var f: int = stage.root.frame
	return f >= 545 and f <= 547 and stage.root.named.has("big_cj")

static func is_pure_black_frame(stage: Variant) -> bool:
	if stage == null or stage.root == null:
		return false
	var f: int = stage.root.frame
	var upper: bool = stage.part == "part1"
	return ((f >= 531 and f <= 533) or f == 544 or (f >= 548 and f <= 552)) if upper \
		else ((f >= 344 and f <= 346) or f == 357 or (f >= 367 and f <= 372))

static func cutscene_scene_key(stage: Variant) -> String:
	if stage == null or stage.root == null:
		return ""
	var shot := Cues.at(stage.part,stage.root.frame)
	return "" if shot.is_empty() else "%s/map/%d" % [stage.part,shot[2]]

static func _ensure_speakers() -> void:
	if not _speaker_data.is_empty():
		return
	var raw := FileAccess.get_file_as_string("res://data/hd2d_cutscene_speakers.json")
	var parsed: Variant = JSON.parse_string(raw)
	if not parsed is Dictionary:
		return
	_speaker_data = parsed
	for part in ["part1", "part2"]:
		var map := {}
		var section: Dictionary = _speaker_data.get(part, {})
		for k in section:
			var row: Dictionary = section[k]
			var init_f := int(row.get("init", int(k)))
			var check_f := int(row.get("check", init_f + 2))
			for f in range(init_f, check_f + 1):
				map[f] = row
		_speaker_by_frame[part] = map

static func movie_line_entry(stage: Variant) -> Dictionary:
	if stage == null or stage.root == null:
		return {}
	_ensure_speakers()
	var part_map: Dictionary = _speaker_by_frame.get(stage.part, {})
	return part_map.get(int(stage.root.frame), {})

# Adjacent lines are separated by one script-only tick. Hold the gaze
# through it without letting this presentation hint replay audio or input.
static func previous_gaze(stage: Variant) -> Dictionary:
	var rows: Dictionary = _speaker_by_frame.get(stage.part, {})
	var f: int = stage.root.frame
	return rows.get(f-1, {}) if rows.has(f+1) else {}

static var _static_speakers := {}

# Flash title cards, book pages and dream voices are text symbols, not
# mov_word loops. A single root frame may hold an entire child timeline.
static func static_line_entry(stage: Variant) -> Dictionary:
	if stage == null or stage.root == null:
		return {}
	# The possessed Li Ji interjection is inside a battle child timeline.
	if not active(stage) and not (stage.part == "part2" and stage.root.fields.get("emb_n") == 14 and stage.root.named.has("qs_img")):
		return {}
	if _static_speakers.is_empty():
		const PATH := "res://data/hd2d_speakers.json"
		if not FileAccess.file_exists(PATH):
			return {}
		_static_speakers = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var rows: Dictionary = _static_speakers.get(stage.part, {}).get("static", {})
	if rows.is_empty():
		return {}
	return _visible_line(stage, stage.root, Transform2D.IDENTITY, rows)

static func _visible_line(stage: Variant, clip: Variant, base: Transform2D, rows: Dictionary) -> Dictionary:
	if not clip.fields.get("_visible", true) or clip.instance.has("mask_to"):
		return {}
	var alpha: float = clip.fields.get("_alpha", clip.instance.get("color", {}).get("alphaMultTerm", 256))
	if alpha <= 0.0:
		return {}
	var m: Transform2D = base * clip.local_transform()
	var symbol_id := str(clip.id)
	if rows.has(symbol_id):
		# The last book page remains in the display list under the next line.
		# It is no longer the foreground narration after the root resumes.
		if rows[symbol_id].get("kind")=="book" and stage.root.frame>int(rows[symbol_id].init):
			return {}
		var sym: Dictionary = stage.library[symbol_id]
		if (m * stage.symbol_rect(sym)).intersects(Rect2(0, 0, 500, 350)):
			var row: Dictionary = rows[symbol_id].duplicate()
			row.id = int(clip.id)
			return row
	var children: Array = clip.layers.values()
	children.sort_custom(func(a,b): return a.instance.get("placed",0) > b.instance.get("placed",0))
	for child in children:
		var row := _visible_line(stage, child, m, rows)
		if not row.is_empty():
			return row
	return {}

static func _resolve_speaker(stage: Variant, _text: String) -> Dictionary:
	var entry := movie_line_entry(stage)
	if entry.is_empty():
		entry = static_line_entry(stage)
	if not entry.is_empty():
		var key := str(entry.get("key", ""))
		if key == "qs" and stage.part == "part2" and stage.root.fields.get("scen_e", 1) == 0:
			key = "qs2"
		return {"key": key, "name": str(entry.get("name", "")), "right": bool(entry.get("right", false))}
	return {"key":"","name":"","right":false}

# Old nested animation strips can keep one root frame stopped for hundreds
# of ticks. Only compress the *unspoken* part. Every AS tick still runs,
# including the child that resumes the parent. Never accelerate text or input.
const PACE := {
	"part1":[
		[114,530,3.0], [774,916,2.25],
		[949,1257,4.0], [1258,1369,26.0], [1370,1495,8.0],
		[1496,1637,3.5], [1662,1699,1.5], [1786,1798,1.5],
		[1940,2218,2.4], [2435,2497,2.5], [2559,2714,1.8],
		[2804,2940,2.0], [3200,3419,1.7], [3499,3823,3.0],
		[4055,4130,1.8]],
	"part2":[
		[506,602,2.5], [1593,1593,3.0], [1912,1971,1.8],
		[2245,2411,1.8], [2568,2633,1.8], [2726,2871,2.3],
		[2979,3067,3.0], [4076,4153,1.7], [4288,4384,2.0],
		[4547,4630,2.0], [4939,4939,1.6], [5188,5223,2.4],
		[5676,5752,2.3], [6057,6192,2.5], [6292,6388,2.5],
		[6437,7180,3.5], [7266,7543,3.0]]
}
const HOLDS := {"part1":{1157:24.,2467:32.},"part2":{6536:12.}}

static func story_motion(stage: Variant) -> bool:
	var f: int=stage.root.frame
	return f>=774 and f<4131 if stage.part=="part1" else f>=506 and f<7840

static func pace(stage: Variant) -> float:
	if not story_motion(stage) and not is_opening_storyboard(stage):
		return 1.
	var f: int=stage.root.frame
	for span: Array in PACE[stage.part]:
		if f<span[0]:
			break
		if f<=span[1]:
			if not movie_line_entry(stage).is_empty() or not static_line_entry(stage).is_empty():
				return 1.
			return HOLDS[stage.part].get(f,span[2])
	return 1.

# SourceView owns the key. A separate opening shortcut used to skip all
# remaining subtitles before the current line could consume the press.
static func advance_line(view: Variant) -> bool:
	var stage: Variant = view.stage
	var entry := movie_line_entry(stage)
	if not entry.is_empty():
		_advance_movie_line(view, entry)
		# Adjacent dialogue has a single script-only frame in between.
		# Settle on the next line now so rapid taps cannot hit the gap.
		if stage.root.playing and not previous_gaze(stage).is_empty():
			view.step_game()
		return true
	var page := static_line_entry(stage)
	var opening := is_opening_storyboard(stage)
	if page.is_empty() and not opening and not story_motion(stage):
		return false
	if not view.ui.cutscene_buttons(view).is_empty():
		return false
	# Root stop() can leave a book, dream or another child timeline playing.
	# Follow ticks, including their sounds and actions, until this symbol
	# changes. An opening without a caption stops on its first spoken line.
	# 1260 ticks in the longest uninterrupted passage (the flute). The
	# bound guards against a malformed script that never resumes the root.
	var limit := 1600
	if not page.is_empty():
		limit = int(page.end) - int(page.init) + 1
		for child in page.child:
			limit += int(child[2]) - int(child[1]) + 1
	for i in limit:
		view.step_game()
		if not active(stage) or not movie_line_entry(stage).is_empty():
			break
		if not is_opening_storyboard(stage) and not story_motion(stage):
			break
		if static_line_entry(stage).get("id") != page.get("id"):
			break
		if not view.ui.cutscene_buttons(view).is_empty():
			break
	return true

static func _advance_movie_line(view: Variant, entry: Dictionary) -> void:
	var stage: Variant = view.stage
	var check_f := int(entry.check)
	stage.root.fields.mov_talk = str(entry.text)
	stage.root.fields.word_num = int(entry.threshold) + 1
	if stage.root.frame < check_f:
		stage.root.playing = true
	# init -> character -> check -> next. The auto-advance row (part 2,
	# frame 611) does not stop at check, so it needs no injected key.
	for i in 3:
		if stage.root.frame == check_f and not stage.root.playing:
			stage.keypress("Space", 32, true)
			stage.keypress("Space", 32, false)
		view.step_game()
		if stage.root.frame < int(entry.init) or stage.root.frame > check_f:
			break

static func active(stage: Variant) -> bool:
	var root: Variant = stage.root
	var upper: bool = stage.part == "part1"
	return root.frame != (41 if upper else 132) and root.frame < (4189 if upper else 7847) \
			and not root.named.has("bj_d") and not root.named.has("zd_map") \
			and not root.named.has("qs_img") and not (upper and root.frame == 696)

static func is_opening_storyboard(stage: Variant) -> bool:
	if stage == null or stage.root == null:
		return false
	var f: int = stage.root.frame
	if stage.part == "part1":
		return f >= 114 and f <= 530
	return f >= 205 and f <= 342

static func is_save_error_frame(stage: Variant) -> bool:
	if stage == null or stage.root == null:
		return false
	var f: int = stage.root.frame
	return (f >= 42 and f <= 113) if stage.part == "part1" else (f >= 133 and f <= 204)

static func _clip_alpha(clip: Variant) -> float:
	if clip == null or not clip.fields.get("_visible", true):
		return 0.0
	var base_a: float = float(clip.instance.get("color", {}).get("alphaMultTerm", 256)) * 100.0 / 256.0
	var a: float = clampf(float(clip.fields.get("_alpha", base_a)) * 0.01, 0.0, 1.0)
	if a <= 0.001:
		return 0.0
	# If this is a 10-frame fade ramp sprite (part1:44, part2:104), multiply by inner black clip alpha.
	if clip.layers.size() > 0:
		var inner_max := 0.0
		for child in clip.layers.values():
			inner_max = maxf(inner_max, _clip_alpha(child))
		return a * inner_max
	return a

func _find_transition_curtain(stage: Variant) -> Dictionary:
	# Returns {"alpha": float, "clips": Array} for full-viewport black transitions.
	var root: Variant = stage.root
	var upper: bool = stage.part == "part1"
	var f: int = root.frame
	var ramp_id := 44 if upper else 104
	var sheet_id := 43 if upper else 2
	var shape_id := 42 if upper else 1
	var best_alpha := 0.0
	var clips := []

	# Pure black bridge frames between scenes (never show clipped 500×350 box or background CG).
	var pure_black: bool = (f >= 531 and f <= 533) or f == 544 or (f >= 548 and f <= 552) if upper \
			else (f >= 344 and f <= 346) or f == 357 or (f >= 367 and f <= 372)
	if pure_black:
		best_alpha = 1.0

	var in_world: bool = root.named.has("bj_d") or root.named.has("zd_map")
	var in_story: bool = is_opening_storyboard(stage)
	var in_save_err: bool = is_save_error_frame(stage)

	if not in_save_err:
		for clip in root.layers.values():
			var cid: int = clip.id
			if cid == ramp_id:
				var a := _clip_alpha(clip)
				if a > 0.001:
					best_alpha = maxf(best_alpha, a)
					clips.append(clip)
			elif cid == sheet_id or cid == shape_id:
				# On world maps, cutscenes with fade-outs (opening f114..133, f466..491,
				# travel f706..731), or non-active black bridge frames, elevate to full viewport.
				var is_opening_fade: bool = upper and ((f >= 114 and f <= 133) or (f >= 466 and f <= 491))
				if in_world or is_opening_fade or pure_black or not active(stage):
					var a := _clip_alpha(clip)
					if a > 0.001:
						best_alpha = maxf(best_alpha, a)
						clips.append(clip)
	elif not in_story:
		# Save/load init frames (44 / 104 ramp right after clicking New Game or Load Game).
		for clip in root.layers.values():
			if clip.id == ramp_id:
				var a := _clip_alpha(clip)
				if a > 0.001:
					best_alpha = maxf(best_alpha, a)
					clips.append(clip)

	return {"alpha": clampf(best_alpha, 0.0, 1.0), "clips": clips}

func _sync_suppressed_fades(new_clips: Array) -> void:
	if _bound_view == null or not is_instance_valid(_bound_view):
		_suppressed_fades.clear()
		return
	var projected: Variant = _bound_view.get("projected")
	if not (projected is Dictionary):
		return
	for old_clip in _suppressed_fades:
		if not (old_clip in new_clips) and projected.has(old_clip):
			projected.erase(old_clip)
	for c in new_clips:
		if not projected.has(c):
			projected[c] = true
			_bound_view.queue_redraw()
	_suppressed_fades = new_clips.duplicate()

func _resolve_view() -> Control:
	if _bound_view != null and is_instance_valid(_bound_view):
		return _bound_view
	var lens_node := get_parent()
	if lens_node != null:
		var preview := lens_node.get_parent()
		if preview != null:
			var v: Variant = preview.get("view")
			if v is Control:
				_bound_view = v
	return _bound_view

func sync(stage: Variant, _lens: Camera3D, _viewport: Vector2, _delta: float) -> void:
	_ensure_layers()
	_resolve_view()
	visible = active(stage)
	current = cutscene_scene_key(stage) if visible else ""
	var curtain := _find_transition_curtain(stage)
	var curtain_alpha: float = curtain.alpha
	_sync_suppressed_fades(curtain.clips)
	if _curtain_layer != null:
		_curtain_layer.visible = curtain_alpha > 0.004 and (_bound_view == null or _bound_view.get("ui").page == "")
		if _curtain_layer.visible:
			_curtain_rect.color = Color(CURTAIN_COLOR.r, CURTAIN_COLOR.g, CURTAIN_COLOR.b, curtain_alpha)

static func collect(v: Variant, clip: Variant, base: Transform2D, lines: Array, controls: Array = []) -> void:
	if not clip.fields.get("_visible",true) or clip.instance.has("mask_to"):
		return
	var alpha: float = clip.fields.get("_alpha",clip.instance.get("color",{}).get("alphaMultTerm",256))
	if alpha <= 0.:
		return
	var stage: Variant = v.stage
	var upper: bool = stage.part == "part1"
	# Loading counters, advertising (including the split glyph logo), and
	# Flash Player diagnostics. Keep the actual restart control below.
	if clip.id in ([15,17,19,92,93,94,95,647,652,1658,1659,1985] if upper else
			[23,25,27,52,54,98,100,101,157,158,159,160,1159,1161,1162,1165,3693,3695,3696]):
		return
	var m: Transform2D = base * clip.local_transform()
	var sym: Dictionary = stage.library.get(str(clip.id),{})
	if sym.is_empty():
		var children: Array = clip.layers.values()
		# Overlapping fades sometimes place the newer phrase at lower depth.
		children.sort_custom(func(a,b):return a.instance.get("placed",0)<b.instance.get("placed",0))
		for child in children:
			collect(v,child,m,lines,controls)
		return
	if sym.type == "button":
		var restart: bool = clip.id == (98 if upper else 163)
		if restart or (upper and TRAVEL.has(clip.id)):
			var hit := Rect2()
			for state in sym.states:
				if "HitTest" in state.states:
					hit = stage.bounds(v.make_button_child(clip,state))
					break
			if hit.has_area():
				controls.append([hit,clip.hover,"重新开始" if restart else TRAVEL[clip.id]])
		return
	if sym.type != "text" or not (m * stage.symbol_rect(sym)).intersects(Rect2(0,0,500,350)):
		return
	if upper and clip.id in [734,735,736]:
		return
	var words: String = sym.text
	if sym["var"] != "":
		if sym["var"] != "mov_talk":
			return
		var live: Variant = stage.resolve(clip.parent.get_ref(),"mov_talk")
		words = "" if live == null else str(live)
	elif sym.has("runs"):
		words = ""
		for run in sym.runs:
			words += run.text
	words = words.strip_edges()
	if words.is_empty() or words in lines or ".com" in words.to_lower():
		return
	lines.append(words)

static func draw_travel_map(v: Variant, controls: Array) -> void:
	var stage: Variant = v.stage
	var world: Variant = stage.root.named.get("big_cj")
	var traveling: bool = world != null and world.playing
	var t := Time.get_ticks_msec() * 0.001
	var pulse := 0.5 + 0.5 * sin(t * 3.8)

	# Atmospheric translucent cloud-sea backdrop framing the 仙界云海缩略舆图.
	var map_rect := Rect2(44, 40, 412, 296)
	v.ui.panel(v, map_rect, Color("0d2229d8"))
	# Layered soft cloud-sea & ink mountain ridge silhouettes inside the scroll.
	var ridge_a := PackedVector2Array([Vector2(48, 260), Vector2(96, 178), Vector2(154, 212), Vector2(216, 134), Vector2(290, 186), Vector2(362, 128), Vector2(452, 206), Vector2(452, 324), Vector2(48, 324)])
	var ridge_b := PackedVector2Array([Vector2(48, 282), Vector2(118, 224), Vector2(188, 248), Vector2(268, 204), Vector2(342, 232), Vector2(408, 192), Vector2(452, 240), Vector2(452, 324), Vector2(48, 324)])
	v.draw_colored_polygon(ridge_a, Color(0.18, 0.34, 0.40, 0.30))
	v.draw_colored_polygon(ridge_b, Color(0.28, 0.48, 0.54, 0.24))
	# Soft drifting cloud bands across the sea.
	for i in 5:
		var cx := 105.0 + float(i) * 76.0 + sin(t * 0.45 + float(i) * 1.4) * 10.0
		var cy := 96.0 + float(i % 3) * 76.0
		v.draw_circle(Vector2(cx, cy), 30.0, Color(0.84, 0.92, 0.95, 0.065), true, -1, true)
		v.draw_circle(Vector2(cx + 22.0, cy + 4.0), 22.0, Color(0.84, 0.92, 0.95, 0.055), true, -1, true)

	# Canonical 3 cloud-map nodes positioned directly from big_cj's live layout.
	var node_positions := {
		"无极顶": Vector2(276.7, 88.0),
		"竹林": Vector2(263.9, 194.0),
		"码头": Vector2(304.6, 286.0),
	}
	# Map actual hit button centers when present so connecting lines match clickable pills.
	for btn in controls:
		var name_txt: String = btn[2]
		if node_positions.has(name_txt):
			node_positions[name_txt] = btn[0].get_center()

	# Curved golden winding path connecting 无极顶 -> 竹林 -> 码头.
	var p_top: Vector2 = node_positions["无极顶"]
	var p_mid: Vector2 = node_positions["竹林"]
	var p_bot: Vector2 = node_positions["码头"]
	var path_pts := PackedVector2Array([
		p_top,
		p_top.lerp(p_mid, 0.35) + Vector2(-28.0, 0.0),
		p_top.lerp(p_mid, 0.70) + Vector2(18.0, 0.0),
		p_mid,
		p_mid.lerp(p_bot, 0.38) + Vector2(-22.0, 0.0),
		p_mid.lerp(p_bot, 0.72) + Vector2(24.0, 0.0),
		p_bot,
	])
	v.draw_polyline(path_pts, Color(GOLD.r, GOLD.g, GOLD.b, 0.28), 6.5, true)
	v.draw_polyline(path_pts, Color(GOLD.r, GOLD.g, GOLD.b, 0.76), 1.6, true)

	# Decorative side legend card with the 3仙界地标 descriptions.
	v.ui.panel(v, Rect2(60, 74, 134, 146), Color("102a2ec8"))
	v.ui.label(v, Rect2(66, 80, 122, 18), "无极顶 · 山门", 11, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	v.ui.label(v, Rect2(66, 98, 122, 16), "候仙台 / 炎武场", 9, JADE, HORIZONTAL_ALIGNMENT_LEFT)
	v.ui.label(v, Rect2(66, 124, 122, 18), "竹  林 · 翠微", 11, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	v.ui.label(v, Rect2(66, 142, 122, 16), "寒镜湖 / 幽篁径", 9, JADE, HORIZONTAL_ALIGNMENT_LEFT)
	v.ui.label(v, Rect2(66, 168, 122, 18), "码  头 · 渡口", 11, GOLD, HORIZONTAL_ALIGNMENT_LEFT)
	v.ui.label(v, Rect2(66, 186, 122, 16), "流霞渡 / 问道津", 9, JADE, HORIZONTAL_ALIGNMENT_LEFT)

	# Draw the 3 glowing connected destination nodes + clickable button pills.
	var active_labels := {}
	for btn in controls:
		active_labels[btn[2]] = btn
	for node_name in ["无极顶", "竹林", "码头"]:
		var pt: Vector2 = node_positions[node_name]
		var is_active := active_labels.has(node_name)
		var is_hover: bool = is_active and active_labels[node_name][1]
		var ring_r := 11.0 + (3.2 * pulse if is_hover else 1.4 * pulse)
		v.draw_circle(pt, ring_r + 5.0, Color(0.28, 0.90, 0.92, 0.22 if is_active else 0.08), true, -1, true)
		v.draw_arc(pt, ring_r, 0.0, TAU, 36, GOLD if is_hover else Color(JADE.r, JADE.g, JADE.b, 0.78 if is_active else 0.36), 1.6 if is_hover else 1.0, true)
		v.draw_circle(pt, 4.2, GOLD if is_hover else Color(0.95, 0.85, 0.56, 0.85 if is_active else 0.45), true, -1, true)
		if is_active:
			var hit_rect: Rect2 = active_labels[node_name][0]
			var pill := hit_rect
			v.ui.panel(v, pill, v.ui.RED if is_hover else v.ui.INK)
			v.ui.label(v, pill, node_name, 12, PAPER if is_hover else GOLD)
		else:
			v.ui.label(v, Rect2(pt.x - 36, pt.y - 26, 72, 16), node_name + "（当前）", 9, JADE)

	# Live player marker + portrait bust reading big_cj.rw_tx position.
	var marker_pos := p_top
	if world != null and world.named.has("rw_tx"):
		var rw_tx: Variant = world.named["rw_tx"]
		var stage_pt: Vector2 = stage.global_matrix(rw_tx).origin
		marker_pos = Vector2(clampf(stage_pt.x, 76.0, 424.0), clampf(stage_pt.y, 78.0, 298.0))
	var bob_y := sin(t * 4.5) * 2.5
	var m_at := marker_pos + Vector2(0.0, bob_y)
	v.draw_circle(m_at, 16.5 + 2.5 * pulse, Color(GOLD.r, GOLD.g, GOLD.b, 0.28), true, -1, true)
	v.draw_circle(m_at, 13.5, Color("0b2225"), true, -1, true)
	v.draw_arc(m_at, 13.5, 0.0, TAU, 36, GOLD, 1.4, true)
	var jiaose := int(stage.root.fields.get("jiaose", 1))
	var pkey := "yh" if jiaose == 2 else "qs"
	v.ui.bust(v, pkey, Rect2(m_at - Vector2(12, 13), Vector2(24, 25)))
	v.ui.label(v, Rect2(m_at.x - 28, m_at.y + 16, 56, 13), "御风中" if traveling else "当前位置", 8, GOLD)

	# Top banner explaining controls (switches cleanly while big_cj plays travel transition).
	var banner_rect := Rect2(74, 8, 352, 26)
	v.ui.panel(v, banner_rect, Color("102a2ef0"))
	var banner_text := "正在御风前往……" if traveling else "仙界云图 · 方向键选择目的地，Enter/空格启程"
	v.ui.label(v, banner_rect, banner_text, 12, GOLD)

static func captions(v: Variant) -> void:
	var lines := []
	var controls := []
	collect(v,v.stage.root,Transform2D.IDENTITY,lines,controls)
	if is_travel_map(v.stage):
		draw_travel_map(v, controls)
		return
	for button in controls:
		v.ui.panel(v,button[0],v.ui.RED if button[1] else v.ui.INK)
		v.ui.label(v,button[0],button[2],12,GOLD)
	if is_pure_black_frame(v.stage):
		return
	var entry := movie_line_entry(v.stage)
	if lines.is_empty() and entry.is_empty():
		return
	# Source dissolves overlap adjacent phrases for a few ticks. Match the
	# visible text to the exact symbol used for the portrait and voice.
	var page := entry if not entry.is_empty() else static_line_entry(v.stage)
	if page.is_empty() and v.stage.part=="part2" and v.stage.root.frame>=1973 and v.stage.root.frame<=1983:
		return
	var combined := str(page.text).strip_edges() if not page.is_empty() else "\n".join(lines).strip_edges()
	if combined.is_empty():
		return
	var speaker := _resolve_speaker(v.stage, combined)
	var right: bool = speaker.right
	var seconds_now := Time.get_ticks_msec() * 0.001
	var box := Rect2(12, 224, 476, 98)

	# Draw speaker portrait bust rising cleanly above the scroll box when speaker matched.
	if not speaker.key.is_empty():
		var bust_y := 104.0 + 1.4 * sin(seconds_now * 2.1)
		var gutter := minf(53., maxf(0., (v.get_viewport_rect().size.x / v.scale.x - 500.) * .5))
		v.ui.bust(v, speaker.key, Rect2(350+gutter if right else 8-gutter, bust_y, 142, 146), right)

	v.ui.panel(v, box, Color("0c2529f5"))
	if not speaker.name.is_empty():
		var nx := 365 if right else 35
		v.ui.panel(v, Rect2(nx, 210, 100, 25), Color("71342b"))
		v.ui.label(v, Rect2(nx, 210, 100, 25), speaker.name, 14, GOLD)
		v.ui.hud.cloud(v, Vector2(353 if right else 147, 217), -1 if right else 1)
	v.ui.paragraph(v, Rect2(36, 239, 428, 57), combined, 13, 18)
	if not page.is_empty() or is_opening_storyboard(v.stage):
		v.ui.label(v, Rect2(332, 299, 140, 16), "空格/Enter 继续", 9, JADE)
