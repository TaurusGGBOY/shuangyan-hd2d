extends RefCounted
## One local folder per part. Store original sfz_data and all seven sfz_itm_* tables.
var folder: String
var required := {}
var slot := 1

func _init(part: String, base := "user://") -> void:
	assert(part in ["part1","part2"])
	folder = base.path_join(part)
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s/save_fields.json" % part))
	for row in spec.writes:
		var pair: PackedStringArray = row.name.split(".")
		if not required.has(pair[0]):
			required[pair[0]] = []
		required[pair[0]].append(pair[1])

func complete(data: Dictionary) -> bool:
	for key in required:
		if not data.get(key) is Dictionary:
			return false
		for field in required[key]:
			if not data[key].has(field):
				return false
	return true

func path() -> String:
	return folder.path_join("slot_%02d.json" % slot)

func load_slot() -> Dictionary:
	if not FileAccess.file_exists(path()):
		return {}
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path()))
	return doc if doc is Dictionary and complete(doc) else {}

func save(data: Dictionary) -> Error:
	if not complete(data):
		return ERR_INVALID_DATA
	return write_document(path(),data)

func write_document(file: String, data: Dictionary) -> Error:
	var dir := ProjectSettings.globalize_path(file.get_base_dir())
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		return err
	var target := ProjectSettings.globalize_path(file)
	var out := FileAccess.open(target+".tmp",FileAccess.WRITE)
	if out == null:
		return FileAccess.get_open_error()
	out.store_string(JSON.stringify(data,"",true,true))
	out.flush()
	err = out.get_error()
	out.close()
	if err != OK:
		return err
	return DirAccess.rename_absolute(target+".tmp",target)

# Completion data is independent of the player's normal save. Both source
# tables use identical ids for all upper equipment (including empty slots).
const CARRY_STATS := ["lev","exp","min_lif","min_mag","pow","we","he","ar","gl","bo","ay"]

func clear_path() -> String:
	return folder.get_base_dir().path_join("part1").path_join("clear_%02d.json"%slot)

func carried(group: String, field: String) -> bool:
	if group=="sfz_itm_esp":
		return false
	if group!="sfz_data":
		return true
	if field in ["itm_zxc","itm_hld"]:
		return true
	return field.left(3) in ["qs_","yh_"] and field.substr(3) in CARRY_STATS

func capture_clear(stage: RefCounted) -> Error:
	if stage.part!="part1" or stage.root.frame!=4131 or stage.root.fields.get("scen")!=15:
		return ERR_INVALID_DATA
	var payload := {}
	for group in required:
		for field in required[group]:
			if carried(group,field):
				payload[field]=stage.root.fields.get(field)
	return write_document(clear_path(),{"scen":15,"fields":payload})

func load_clear() -> Dictionary:
	if not FileAccess.file_exists(clear_path()):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(clear_path()))
	if not data is Dictionary or data.get("scen")!=15 or not data.get("fields") is Dictionary:
		return {}
	for group in required:
		for field in required[group]:
			if carried(group,field) and not data.fields.has(field):
				return {}
	return data.fields

func inherit_at_start(stage: RefCounted, transfer: Dictionary) -> bool:
	if stage.part!="part2" or stage.root.frame!=348 or stage.root.fields.get("scen")!=0 or transfer.is_empty():
		return false
	var data := {}
	for group in required:
		data[group]={}
		for field in required[group]:
			var value: Variant = stage.root.fields.get(field)
			if carried(group,field):
				if not transfer.has(field):
					return false
				value=transfer[field]
			elif field in ["map_x","map_y"]:
				value=stage.resolve(stage.root,"rw._"+field.right(1))
			data[group][field]=value
	# Native Continue reads sfz_data beginning on frame 142. This is a
	# temporary in-memory input, never an implicit write to the lower slot.
	stage.shared.data=data
	stage.root.playing=true
	stage.seek(stage.root,142)
	stage.flush()
	return true
