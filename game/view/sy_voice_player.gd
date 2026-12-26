extends Node
## One interruptible voice channel. The rack adds bgm_duck_db to its normal music gain.
signal ducking_changed(db: float)
signal drain_finished

const MANIFEST := "res://data/hd2d_voice_manifest.json"
const POWER := -1
const HURT := -2
const VICTORY := -3
const CUT_SECONDS := 0.025

const STORY_SECTIONS := ["movie_p1", "movie_p2", "static_p1", "static_p2", "core_p1", "core_p2"]
var current_part := "part2"
var companion_actor := "yh"
var _core_ids := {}
var basic_probability := 0.55
var bgm_duck_db := 0.0
var retired: Array[WeakRef] = []
var closing := false
var drained := false
var released := false

var _draining := false
var _book: Dictionary = {}
var _player: AudioStreamPlayer
var _gain := 1.0
var _muted := false
var _last_part := ""
var _last_frame := -1
var _pending := ""
var _fade := 0.0
var _dialogue := false
# Independent from the battle and encounter random sequences.
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not data is Dictionary:
		push_error("Invalid voice manifest")
		return
	_book = data
	for section in ["core_p1", "core_p2"]:
		var ids := {}
		for id in _book.get(section, {}):
			ids[str(_book[section][id].text).strip_edges()] = id
		_core_ids[section] = ids
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(_finished)
	set_process(false)


func on_dialogue_frame(part: String, frame: int) -> bool:
	if closing or not _book.has(part) or part not in ["part1", "part2"]:
		stop_voice()
		return false
	current_part = part
	if part == _last_part and frame == _last_frame:
		return _dialogue and is_speaking()
	_last_part = part
	_last_frame = frame
	var row: Dictionary = _book[part].get(str(frame), {})
	return _request(row.get("path", ""), true)


func core_id(part: String, words: String) -> String:
	return _core_ids.get("core_p1" if part == "part1" else "core_p2", {}).get(words.strip_edges(), "")


func on_movie_frame(section: String, id: String) -> bool:
	# Source ids may overlap dialogue frames and are local to each episode.
	_last_part = ""
	_last_frame = -1
	if section not in STORY_SECTIONS or id.is_empty():
		return false
	var row: Dictionary = _book.get(section, {}).get(id, {})
	return _request(row.get("path", ""), true)


func line(part: String, frame: int) -> Dictionary:
	return _book.get(part,{}).get(str(frame),{})

func has_line(part: String, frame: int) -> bool:
	return not str(line(part,frame).get("path","")).is_empty()

func replay_dialogue(part: String, frame: int) -> bool:
	if closing or part not in ["part1", "part2"]:
		return false
	var row: Dictionary = _book.get(part, {}).get(str(frame), {})
	# Replaying history must not move the live dialogue cursor.
	return _request(row.get("path", ""), true)


func play_combat_bark(actor: String, action_id: int, powered := false) -> bool:
	if closing or _muted or _gain <= 0.0 or (_dialogue and is_speaking()):
		return false
	if actor in ["boss_1", "boss_2"]:
		actor = "boss"
	if actor == "qs2":
		actor = "qs"
	var action := action_id
	if actor != "boss":
		# In part 1, qs 2 is guard and yh 1 is a normal attack.
		if current_part == "part1":
			if actor == "qs" and action == 2:
				return false
			if actor == "yh" and action == 1:
				action = 0
		var basic := (actor == "qs" and action == 1) or (actor == "yh" and action == 0)
		if powered and basic:
			action = POWER
		elif basic and _rng.randf() >= basic_probability:
			return false
		if action == HURT and is_speaking():
			return false
	if actor=="yh" and current_part=="part2":
		actor=companion_actor
	var variants: Array = _book.get("actions", {}).get(actor, {}).get(str(action), [])
	if variants.is_empty():
		return false
	var key: String = variants[_rng.randi_range(0, variants.size() - 1)]
	return _request(_book.barks[key].path, false)


func set_voice_volume(linear_gain: float, muted: bool) -> void:
	_gain = clampf(linear_gain, 0.0, 1.0)
	_muted = muted
	if _muted or _gain <= 0.0:
		stop_voice()
	elif _player != null:
		_apply_gain()


func is_speaking() -> bool:
	return not closing and not _muted and _gain > 0 and _player != null and _player.playing


func _apply_gain() -> void:
	var amplitude := _gain
	if _fade > 0.0:
		amplitude *= _fade / CUT_SECONDS
	_player.volume_db = linear_to_db(maxf(0.00001, amplitude))


func _request(path: String, dialogue: bool) -> bool:
	if closing or _player == null or _muted or _gain <= 0.0:
		return false
	_dialogue = dialogue and not path.is_empty()
	if is_speaking():
		# Keep only the most recent request when several frames arrive within one fade.
		_pending = path
		if _fade <= 0:
			_fade = CUT_SECONDS
		return not path.is_empty()
	_pending = ""
	_fade = 0
	return _start(path)


func _start(path: String) -> bool:
	collect()
	if path.is_empty() or not ResourceLoader.exists(path):
		return false
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null:
		push_error("Invalid voice stream " + path)
		return false
	stream.loop = false
	_player.stream = stream
	_apply_gain()
	_player.play()
	if not _player.playing:
		_player.stream = null
		return false
	var playback := _player.get_stream_playback()
	if playback != null:
		retired.append(weakref(playback))
	set_process(true)
	return true


func _finished() -> void:
	if closing or _player.playing:
		return
	_player.stream = null
	if _fade > 0:
		_switch()


func _switch() -> void:
	var path := _pending
	_pending = ""
	_fade = 0
	_player.stop()
	_player.stream = null
	_start(path)


func _process(delta: float) -> void:
	if _fade > 0:
		_fade -= delta
		if _fade <= 0:
			_switch()
		else:
			_apply_gain()
	var target := -4.0 if is_speaking() else 0.0
	var next := move_toward(bgm_duck_db, target, delta * (50.0 if target < 0 else 16.0))
	if next != bgm_duck_db:
		bgm_duck_db = next
		ducking_changed.emit(next)
	if not is_speaking() and bgm_duck_db == 0.0 and collect() == 0:
		set_process(false)


func stop_voice() -> void:
	_last_frame = -1
	_last_part = ""
	_pending = ""
	_dialogue = false
	_fade = 0
	if _player != null:
		_player.stop()
		_player.stream = null
	collect()


func collect() -> int:
	for i in range(retired.size() - 1, -1, -1):
		if retired[i].get_ref() == null:
			retired.remove_at(i)
	return retired.size()


func release() -> void:
	if closing:
		return
	closing = true
	stop_voice()
	set_process(false)
	if _player != null:
		_player.finished.disconnect(_finished)
		_player.queue_free()
		_player = null
	_book.clear()
	if bgm_duck_db != 0.0:
		bgm_duck_db = 0.0
		ducking_changed.emit(0.0)


func drain() -> bool:
	if drained:
		return released
	if _draining:
		await drain_finished
		return released
	_draining = true
	release()
	var tree := get_tree() if is_inside_tree() else null
	if tree != null:
		var until := Time.get_ticks_msec() + 2500
		await tree.process_frame
		while collect() > 0 and Time.get_ticks_msec() < until:
			await tree.process_frame
	released = collect() == 0 and _player == null and _pending.is_empty()
	drained = true
	drain_finished.emit()
	if not released:
		push_error("SY_VOICE unreleased playbacks=%d" % retired.size())
	return released


func _exit_tree() -> void:
	release()
