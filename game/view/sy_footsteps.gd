extends RefCounted
## Keep one instance per view. Call update(stage, rack) after each exploration
## tick, including stationary ticks. Call reset() on reload or switching to classic.
## All voices belong to SoundRack, including stop_all(), controls() and drain().


const STRIDE := 45.0 # calmer pacing matched to 2.4x live move speed & 1.35 cycles/s gait
const MIN_STEP_INTERVAL_MS := 360
const BANK := "res://data/hd2d_audio_map.json"
var _rng := RandomNumberGenerator.new()
var _scene := ""
var _position := Vector2.ZERO
var _distance := 0.0
var _last_step_ms := -1
var _last := {}
var _clips := {}
var _surfaces: Dictionary
var _steps: Dictionary


func _init() -> void:
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BANK))
	_surfaces = bank.terrain
	_steps = bank.footsteps


func reset() -> void:
	_scene = ""
	_distance = 0.0


func update(stage: Variant, rack: Variant, surface_at_feet := "") -> String:
	if rack == null or rack.closing or rack.frozen or rack.retro or stage == null or stage.root == null:
		reset()
		return ""
	var root: Variant = stage.root
	var field: bool = stage.part == "part2" and root.frame in [359, 360, 361]
	var walking: bool = (root.frame in [535, 536, 537] if stage.part == "part1"
			else root.frame in [348, 349, 350])
	if not (walking or field) or not root.named.has("rw") or root.fields.get("talk_fn", 0) != 0:
		reset()
		return ""
	var backdrop: Variant = root.named.get("zd_map" if field else "bj_d")
	if backdrop == null:
		reset()
		return ""
	var key := "%s/%s/%d" % [stage.part, "field" if field else "map", backdrop.frame]
	var here: Vector2 = root.named.rw.local_transform().origin
	if field:
		here -= backdrop.local_transform().origin
	var travel := here.distance_to(_position)
	_position = here
	if key != _scene or travel > STRIDE or not _surfaces.has(key):
		_scene = key
		_distance = 0.0
		return ""
	_distance += travel
	if _distance < STRIDE:
		return ""
	var now_ms := Time.get_ticks_msec()
	if _last_step_ms >= 0 and now_ms - _last_step_ms < MIN_STEP_INTERVAL_MS:
		_distance = minf(_distance, STRIDE)
		return ""
	_distance -= STRIDE
	_last_step_ms = now_ms
	if rack.silent or rack.levels.effects <= 0.0:
		return ""
	var surface: String = surface_at_feet if _steps.has(surface_at_feet) else _surfaces[key]
	var index := _rng.randi_range(0, 2)
	if index == _last.get(surface, -1):
		index = (index + _rng.randi_range(1, 2)) % 3
	_last[surface] = index
	var path: String = _steps[surface][index]
	if not _clips.has(path):
		_clips[path] = load(path)
	if _clips[path] == null:
		return ""
	var label := path.get_file().get_basename()
	Voice.start(rack, _clips[path], label, "effects", _rng.randf_range(0.94, 1.06))
	return label


class Voice:
	static func start(rack: Variant, stream: AudioStream, label: String, group: String,
			pitch := 1.0, offset := 0.0, fade_in := false) -> AudioStreamPlayer:
		if rack.closing:
			return null
		var player := AudioStreamPlayer.new()
		rack.add_child(player)
		player.stream = stream
		player.pitch_scale = pitch
		rack.voices[player] = {"label": label, "group": group, "loops": 1, "clip": null,
				"fade": 0.0 if fade_in else 1.0}
		player.finished.connect(rack.finished.bind(player))
		rack.apply_level(player)
		rack.play_tracked(player, offset)
		return player


## Crossfade both banks. Pass the resolved path once per
## change ("" for silence), before any classic stop_all, then advance each frame.
## A hard stop or a drain still retires every voice through the rack immediately.
class MusicTransition:
	const FADE_SECONDS := 0.45
	var _target: AudioStreamPlayer
	var _gains := {}

	func change(rack: Variant, path: String, offset := 0.0) -> void:
		if rack.closing:
			return
		if path.is_empty():
			_target = null
			return
		if is_instance_valid(_target) and rack.voices.has(_target) and rack.voices[_target].label == path:
			return
		for player in _gains:
			if is_instance_valid(player) and rack.voices.has(player) and rack.voices[player].label == path:
				_target = player
				return
		var source: AudioStreamOggVorbis = rack.recording(path)
		if source == null:
			return
		var loop := source.duplicate() as AudioStreamOggVorbis
		loop.loop = true
		_target = Voice.start(rack, loop, path, "music", 1.0, fposmod(offset, loop.get_length()), true)
		_gains[_target] = 0.0

	func advance(rack: Variant, delta: float) -> void:
		for player in _gains.keys():
			if not is_instance_valid(player) or not rack.voices.has(player):
				_gains.erase(player)
				continue
			var to := 1.0 if player == _target else 0.0
			var t := move_toward(float(_gains[player]), to, delta / FADE_SECONDS)
			if t == 0.0 and player != _target:
				_gains.erase(player)
				rack.retire(player)
				continue
			_gains[player] = t
			rack.voices[player].fade = sin(t * PI * 0.5)
			rack.apply_level(player)
