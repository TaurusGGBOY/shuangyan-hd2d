extends SubViewport
## Compatible with SourceView.gallery. PNGs are already painted and transparent.
## The source shapes are only lookup keys. No Flash texture or offscreen render.
static var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_portraits.json"))
static var speakers: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/hd2d_speakers.json"))
var cache := {}

static func choice_for(part: String, code: Variant, frame: int) -> Dictionary:
	var audited: Dictionary=speakers[part].map.get(str(frame),{})
	if not audited.is_empty():
		return audited
	var section: Dictionary=data.parts[part]
	var fallback: Dictionary=section.dispatch.get(str(int(code)) if code!=null else "",{})
	return section.frames.get(str(frame),fallback)

func portrait(key: String) -> Texture2D:
	if not data.portraits.has(key):
		return null
	if not cache.has(key):
		cache[key]=load(data.portraits[key].path)
	return cache[key]

func build(view: Variant) -> void:
	disable_3d=true
	gui_disable_input=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	var section: Dictionary=data.parts[view.stage.part]
	for id in section.shapes:
		view.textures[Vector2i(int(id),0)]=portrait(section.shapes[id])
