extends RefCounted
## One source alpha atlas per part. Each canvas has its own per-draw color and mask rows.
const SHADER=preload("res://view/shaders/flash_composite.gdshader")
const BATCH := &"flash_effects"
var atlas: ImageTexture
var tiles := {}
var labels := {}
var surfaces := []

func load_part(view: Variant) -> void:
	for viewport in surfaces:
		viewport.queue_free()
	surfaces.clear()
	labels.clear()
	tiles.clear()
	var spec: Dictionary=view.stage.read_table(view.stage.part,"mask_layers")
	var size := Vector2i(spec.size[0],spec.size[1])
	var sheet := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	for tile in spec.tiles:
		var id := int(tile[0])
		var slot := int(tile[1])
		var symbol: Dictionary=view.stage.library[str(id)]
		var entry: Array=symbol.images[slot] if symbol.type=="morph" else [symbol.start,symbol.size]
		var source := Image.new()
		var err := source.load_png_from_buffer(view.pack.slice(int(entry[0]),int(entry[0]+entry[1])))
		if err!=OK:
			view.stage.faults.append("Mask PNG "+str(id))
			continue
		source.convert(Image.FORMAT_RGBA8)
		var pos := Vector2i(tile[2],tile[3])
		sheet.blit_rect(source,Rect2i(Vector2i.ZERO,source.get_size()),pos)
		tiles[Vector2i(id,slot)]=Color((pos.x+.5)/size.x,(pos.y+.5)/size.y,(tile[4]-1)/size.x,(tile[5]-1)/size.y)
	atlas=ImageTexture.create_from_image(sheet)
	# Static labels under dynamic masks need the same texture sampling path as artwork.
	for key in spec.text:
		var symbol: Dictionary=view.stage.library[str(int(key))]
		var rect: Rect2=view.stage.symbol_rect(symbol).grow(4)
		rect.size=rect.size.ceil()
		var vp := SubViewport.new()
		vp.disable_3d=true
		vp.gui_disable_input=true
		vp.transparent_bg=true
		vp.size=Vector2i(rect.size*3)
		var ink := Node2D.new()
		vp.add_child(ink)
		var base := Transform2D.IDENTITY.translated(-rect.position).scaled(Vector2.ONE*3)
		ink.draw.connect(Callable(view,"draw_records").bind(ink,base,symbol.runs,Color.WHITE,false))
		view.add_child(vp)
		vp.render_target_update_mode=SubViewport.UPDATE_ONCE
		surfaces.append(vp)
		labels[int(key)]=[vp.get_texture(),rect]

func collect(stage: Variant, clip: Variant, parent: Transform2D, group: Array) -> void:
	var m: Transform2D=parent*clip.local_transform()
	var sym: Dictionary=stage.library.get(str(clip.id),{})
	if sym.is_empty():
		for sub in clip.layers.values():
			collect(stage,sub,m,group)
		return
	var slot := roundi(float(clip.instance.get("ratio",0))*9/65535) if sym.type=="morph" else 0
	var rect: Rect2=stage.symbol_rect(sym)
	var uv := m*Transform2D(Vector2(rect.size.x,0),Vector2(0,rect.size.y),rect.position)
	if is_zero_approx(uv.determinant()):
		return
	var back := uv.affine_inverse()
	group.append(Color(back.x.x,back.y.x,back.origin.x,1.0 if group.is_empty() else 0.0))
	group.append(Color(back.x.y,back.y.y,back.origin.y,0))
	group.append(tiles[Vector2i(clip.id,slot)])

func render(target: CanvasItem, tex: Texture2D, rect: Rect2, m: Transform2D, tint: Color, bias: Color, stack: Array) -> void:
	if stack.is_empty() and bias==Color(0,0,0,0):
		target.draw_set_transform_matrix(m)
		target.draw_texture_rect(tex,rect,false,tint)
		return
	if is_zero_approx(m.determinant()):
		return
	if not target.has_meta(BATCH):
		var mat := ShaderMaterial.new()
		mat.shader=SHADER
		target.material=mat
		target.set_meta(BATCH,{"rows":[],"width":2,"tex":null})
	var batch: Dictionary=target.get_meta(BATCH)
	var row: Array=[tint,bias]
	for entry in stack:
		if entry.group.is_empty():
			return
		row.append_array(entry.group)
	row[1].a=(row.size()-2)/3.0
	batch.width=maxi(batch.width,row.size())
	# Only these quads have negative U. Its integer part selects the data row
	# and the remaining half unit spans the unmodified horizontal texture axis.
	var u := -1.0-float(batch.rows.size())
	batch.rows.append(row)
	target.draw_set_transform_matrix(Transform2D.IDENTITY)
	var a := rect.position
	var b := rect.end
	target.draw_polygon(PackedVector2Array([m*a,m*Vector2(b.x,a.y),m*b,m*Vector2(a.x,b.y)]),
		PackedColorArray([Color.WHITE]),
		PackedVector2Array([Vector2(u,0),Vector2(u-.5,0),Vector2(u-.5,1),Vector2(u,1)]),tex)

func finish(target: CanvasItem) -> void:
	if not target.has_meta(BATCH):
		return
	var batch: Dictionary=target.get_meta(BATCH)
	if batch.rows.is_empty():
		return
	var tex: ImageTexture=batch.tex
	var width := maxi(batch.width,tex.get_width() if tex else 2)
	var height := maxi(batch.rows.size(),tex.get_height() if tex else 1)
	var data := Image.create_empty(width,height,false,Image.FORMAT_RGBAF)
	for y in batch.rows.size():
		var row: Array=batch.rows[y]
		for x in row.size():
			data.set_pixel(x,y,row[x])
	if tex==null or tex.get_width()!=width or tex.get_height()!=height:
		batch.tex=ImageTexture.create_from_image(data)
		target.material.set_shader_parameter("draw_data",batch.tex)
	else:
		tex.update(data)
	target.material.set_shader_parameter("atlas",atlas)
	batch.rows.clear()
