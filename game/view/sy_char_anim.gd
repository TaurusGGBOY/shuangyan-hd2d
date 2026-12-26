class_name SYCharAnim
extends RefCounted
## Owned by Figures, so the last preview releases all images, textures and mesh RIDs.
## A cell is sliced once. Colour, relief and sole coordinates always travel together.
const ROOT := "res://assets/hd2d/"
const PHASES := ["idle","attack","cast","guard","dodge","hit","item","victory"]
const STORY := ["kneel","point","bow","pray"]
var directory: String
var info := {}
var carrier: Mesh
var _clips := {}
var _poses := {}
var _sources := {}
var _tracks := {}
var _weapons := {}
var _weapon_textures := {}


static func _optional_table(path: String) -> Dictionary:
	if FileAccess.file_exists(path):
		var table: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if table is Dictionary:
			return table
	return {}


func _init(base := ROOT) -> void:
	directory = base
	_tracks = _optional_table("res://data/weapon_track.json")
	_weapons = _optional_table("res://data/hd2d_weapons.json").get("weapons",{})
	var manifest := _optional_table(base.path_join("anim/manifest.json"))
	info = manifest.get("anims",manifest)
	var model := "res://models/".path_join("sy_cast_relief.glb")
	if ResourceLoader.exists(model):
		var scene := load(model) as PackedScene
		if scene:
			var node := scene.instantiate()
			var mesh := node.find_child("*",true,false) as MeshInstance3D
			if mesh:
				carrier = mesh.mesh
			node.free()
	if not carrier:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.subdivide_width = 15
		quad.subdivide_depth = 11
		carrier = quad


func _image(path: String) -> Image:
	# Exported PCKs may contain only the imported texture. Loose test sheets
	# and freshly baked art can also be read before an editor import.
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var texture := load(path) as Texture2D
		if texture:
			var image := texture.get_image()
			if image and (not image.is_compressed() or image.decompress() == OK):
				return image
	if FileAccess.file_exists(path):
		var image := Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			return image
	return null


func _weapon_texture(id: String) -> Texture2D:
	# Never probe the filesystem for a non-layered cell. Cache misses too:
	# an unfinished set of weapons is normal during an incremental art bake.
	if not _weapon_textures.has(id):
		var image := _image(directory.path_join("weapons/"+id+".png"))
		_weapon_textures[id] = ImageTexture.create_from_image(image) if image else null
	return _weapon_textures[id]


# Clip defaults can be overridden by frame_meta[i], or by the third element
# of a sprite's [atlas_index, sole_x, metadata] tuple. Rig points use the
# original 256x192 canvas. Explicit per-cell coordinates are already native.
func _attach(cell: Dictionary, row: Dictionary, meta: Dictionary, action: String,
		index: int, count: int, base_fit := -1.) -> void:
	if not meta.get("layered_weapon",row.get("layered_weapon",false)):
		return
	var settings := row if meta.is_empty() else row.merged(meta,true)
	var id: Variant = settings.get("weapon_id")
	if not id is String or id.is_empty():
		return
	var texture := _weapon_texture(id)
	if not texture:
		return
	var rig: String = settings.get("rig_template","human_35")
	var tracks: Dictionary = _tracks.get(rig,{})
	# sy_char_a1_heroes bakes right-facing cells by mirroring the left walk.
	# This is independent of the display list's runtime flip.
	var reflected := action=="walk_right" and not tracks.has(action)
	var track: Array = tracks.get("walk_left" if reflected else action,[])
	var point := {}
	if not track.is_empty():
		# Four-cell enemy attacks sample beats 0, 2, 5, 7 of the eight-cell rig.
		var beat := roundi(float(index)*(track.size()-1)/maxi(1,count-1))
		point = track[beat]
	var canvas: Array = _tracks.get("cell_size",[256,192])
	var scale: Vector2 = cell.texture.get_size()/Vector2(canvas[0],canvas[1])
	var anchors: Array = settings.get("weapon_anchors",[])
	var hand: Array = settings.get("hand_pivot_px",anchors[index] if index<anchors.size()
			else point.get("hand_pivot_px",[]))
	if hand.size()!=2:
		return
	var pivot := Vector2(hand[0],hand[1])
	if not settings.has("hand_pivot_px") and index>=anchors.size():
		if reflected:
			pivot.x = canvas[0]-pivot.x
		pivot *= scale
	var angle := float(point.get("angle_deg",0.))
	if reflected and not settings.has("angle_deg"):
		angle = 180.-angle
		cell.weapon_reflected = true
	var grip: Array = _weapons.get(id,{}).get("grip_px",[8,32])
	var ref_fit: float = float(cell.fit) if base_fit <= 0. else base_fit
	cell.grip_px = Vector2(grip[0],grip[1])
	cell.weapon_scale = scale.y * (float(cell.fit) / maxf(1., ref_fit))
	cell.weapon = {
		"texture":texture, "hand_pivot_px":pivot,
		"angle_deg":float(settings.get("angle_deg",angle)),
		"z_order":settings.get("z_order",point.get("z_order","in_front")),
		"visible":settings.get("visible",point.get("visible",true))
	}


func _relief(folder: String, filename: String, size: Vector2i) -> Image:
	var path := "relief/%s/%s_relief.png" % [folder,filename.get_basename()]
	var image := _image(directory.path_join(path))
	return image if image and image.get_size()==size else null


static func derive_relief(image: Image, pad: int) -> Image:
	# Small height field for the unbaked path only. Native resampling smooths
	# the mask; sprite pixels themselves are never resampled.
	var size := image.get_size()
	var small := image.duplicate() as Image
	var w := mini(size.x,64)
	var h := mini(size.y,64)
	small.resize(w,h,Image.INTERPOLATE_BILINEAR)
	var depth := PackedFloat32Array()
	var pitch := w+2
	depth.resize(pitch*(h+2))
	for y in h:
		var foot := smoothstep(0.,.13,1.-float(y+1)/h-float(pad)/size.y)
		for x in w:
			var c := small.get_pixel(x,y)
			depth[(y+1)*pitch+x+1] = c.a*(.52+.45*c.get_luminance())*foot
	var result := Image.create_empty(w,h,false,Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var i := (y+1)*pitch+x+1
			var n := Vector3(depth[i-1]-depth[i+1],depth[i+pitch]-depth[i-pitch],.87).normalized()
			result.set_pixel(x,y,Color(.5+.5*n.x,.5+.5*n.y,.5+.5*n.z,depth[i]))
	result.resize(size.x,size.y,Image.INTERPOLATE_BILINEAR)
	return result


static func _slice(sheet: Image, relief: Image, rect: Rect2i, pivot: float, pad: int, fit: float) -> Dictionary:
	var color := sheet.get_region(rect)
	var normal := relief.get_region(rect) if relief else derive_relief(color,pad)
	return {"texture":ImageTexture.create_from_image(color),"relief":ImageTexture.create_from_image(normal),
		"pivot":pivot,"pad":pad,"fit":fit}


func sprite(actor: String, atlas: Texture2D, data: Dictionary, pose: String, pad: int) -> Dictionary:
	if not _poses.has(actor):
		var source := atlas.get_image()
		if source.is_compressed():
			source.decompress()
		_sources[actor] = [source,_relief("sprites",actor+".png",source.get_size())]
		_poses[actor] = {}
	var frames: Dictionary = _poses[actor]
	if not frames.has(pose):
		var frame: Array = data.frames[pose]
		var i := int(frame[0])
		var cols := int(data.columns)
		var cell := Vector2i(int(data.size[0]),int(data.size[1]))
		var rect := Rect2i(Vector2i(i%cols,i/cols)*cell,cell)
		var pair: Array = _sources[actor]
		var meta: Dictionary = frame[2] if frame.size()>2 and frame[2] is Dictionary else {}
		var base_fit := float(data.fit)
		var frame_fit := float(meta.get("fit",base_fit))
		frames[pose] = _slice(pair[0],pair[1],rect,float(frame[1]),pad,frame_fit)
		if data.get("layered_weapon",false) or not meta.is_empty():
			var facing := pose.get_slice("_",0)
			var cycle: Array = data.get("walk_cycles",{}).get(facing,[])
			var beat := cycle.find(pose)
			if beat>=0:
				_attach(frames[pose],data,meta,"walk_"+facing,beat,cycle.size(),base_fit)
			elif pose in STORY:
				_attach(frames[pose],data,meta,"story",STORY.find(pose),STORY.size(),base_fit)
			else:
				_attach(frames[pose],data,meta,pose,0,1,base_fit)
		if frames.size()==data.frames.size():
			_sources.erase(actor)
	return frames[pose]


func _load_clip(id: String, pad: int, fit: float) -> Array:
	if not info.has(id):
		return []
	var row: Dictionary = info[id]
	var file := str(row.get("file",id+".png"))
	var sheet := _image(directory.path_join("anim/"+file))
	if not sheet:
		return []
	var count := int(row.get("frames",0))
	var cols := int(row.get("columns",row.get("cols",0)))
	if cols<=0 or count<=0:
		return []
	var rows := ceili(float(count)/cols)
	var size: Array = row.get("size",[row.get("cell_w",sheet.get_width()/cols),row.get("cell_h",sheet.get_height()/rows)])
	var cell := Vector2i(int(size[0]),int(size[1]))
	if sheet.get_size()!=Vector2i(cols,rows)*cell:
		return []
	var relief := _relief("anim",file,sheet.get_size())
	var cells := []
	pad = int(row.get("padding",pad))
	var pivots: Array = row.get("pivots",[])
	var fits: Array = row.get("fits",[])
	var base_fit := fit
	var clip_fit := float(row.get("fit",base_fit))
	var metadata: Array = row.get("frame_meta",row.get("frame_metadata",[]))
	var action: String = row.get("phase",id.get_slice("_",id.get_slice_count("_")-1))
	for i in count:
		var rect := Rect2i(Vector2i(i%cols,i/cols)*cell,cell)
		var pivot := float(pivots[i]) if i<pivots.size() else float(row.get("pivot",cell.x*.5))
		var meta: Dictionary = metadata[i] if i<metadata.size() and metadata[i] is Dictionary else {}
		var frame_fit := float(meta.get("fit",fits[i] if i<fits.size() else clip_fit))
		var frame := _slice(sheet,relief,rect,pivot,pad,frame_fit)
		frame.index = i
		_attach(frame,row,meta,action,i,count,base_fit)
		cells.append(frame)
	return cells


func frame_index(id: String, progress: float, clock: float, phase_seed: float, contact := false) -> int:
	var row: Dictionary = info.get(id,{})
	var count := maxi(1,int(row.get("frames",1)))
	if contact:
		return clampi(int(row.get("contact_frame",5 if count==8 else 2)),0,count-1)
	if id.ends_with("_idle") or row.get("loop",false):
		return posmod(floori((clock+phase_seed)*float(row.get("fps",6))),count)
	return clampi(floori(progress*count),0,count-1)


func sample(id: String, progress: float, clock: float, seed_offset: float, pad: int, fit: float,
		contact := false) -> Dictionary:
	if not _clips.has(id):
		_clips[id] = _load_clip(id,pad,fit)
	var cells: Array = _clips[id]
	if cells.is_empty():
		return {}
	return cells[frame_index(id,progress,clock,seed_offset,contact)]
