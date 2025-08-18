extends Node2D

@export var game_of_life: GameOfLife
@export var color: Color = Color(1, 0.2, 0.2, 0.7)
@export var line_width: float = 2.0

var _visible_on_board := false
var _cell_pos: Vector2i = Vector2i.ZERO
var _side: int = 1
var _preview_tex: ImageTexture = null
var _preview_src_tex: Texture2D = null

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	set_process(true)
	# Use nearest filtering for pixel-perfect preview
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _ensure_preview_texture() -> void:
	# Build a cached, alpha-masked texture for preview so black becomes transparent.
	if game_of_life == null or not game_of_life.has_brush_shape():
		_preview_tex = null
		_preview_src_tex = null
		return
	var src: Texture2D = game_of_life.get_brush_shape_texture()
	if src == null:
		_preview_tex = null
		_preview_src_tex = null
		return
	if src == _preview_src_tex and _preview_tex != null:
		return
	var img: Image = src.get_image()
	if img == null:
		_preview_tex = null
		_preview_src_tex = null
		return
	# Convert to RGBA and set alpha=0 for black (r < 0.5), alpha=1 for white
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var c: Color = img.get_pixel(x, y)
			var a := 0.0 if c.r < 0.5 else 1.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_preview_tex = ImageTexture.create_from_image(img)
	_preview_src_tex = src

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	if game_of_life == null or game_of_life.display == null:
		_visible_on_board = false
		queue_redraw()
		return
	# read brush size
	_side = max(1, game_of_life.brush_side)
	# ensure preview texture is up-to-date (only rebuilds when source changes)
	_ensure_preview_texture()

	# Determine target cell: follow mouse or use locked brush cell from GameOfLife
	var g: int = game_of_life.grid_size
	var cell: Vector2i
	if game_of_life.get_brush_follow_mouse():
		var pos: Vector2 = game_of_life.display.get_local_mouse_position()
		var size: Vector2 = game_of_life.display.size
		if pos.x < 0 or pos.y < 0 or pos.x >= size.x or pos.y >= size.y:
			_visible_on_board = false
			queue_redraw()
			return
		var uv: Vector2 = pos / size
		cell = Vector2i(floor(uv.x * g), floor(uv.y * g))
	else:
		cell = game_of_life.get_brush_cell()
		if cell.x < 0:
			_visible_on_board = false
			queue_redraw()
			return

	# center the preview around the cell under the mouse. If a brush shape is active,
	# use its actual width/height in cells; otherwise use the square brush_side.
	if game_of_life.has_brush_shape():
		var shape_size: Vector2i = game_of_life.get_brush_shape_size()
		var halfsx: int = int(floor(float(max(1, shape_size.x)) * 0.5))
		var halfsy: int = int(floor(float(max(1, shape_size.y)) * 0.5))
		_cell_pos = Vector2i(cell.x - halfsx, cell.y - halfsy)
	else:
		var halfs: int = int(floor(float(_side) * 0.5))
		_cell_pos = Vector2i(cell.x - halfs, cell.y - halfs)
	_visible_on_board = true
	queue_redraw()

func _draw() -> void:
	if not _visible_on_board or game_of_life == null:
		return
	var g: int = game_of_life.grid_size
	if g <= 0:
		return

	# convert grid cells to pixels in the display TextureRect
	var size: Vector2 = game_of_life.display.size
	var cell_px: Vector2 = size / float(g)

	var rect_pos: Vector2 = Vector2(_cell_pos) * cell_px
	var rect_size: Vector2
	if game_of_life.has_brush_shape():
		var shape_size: Vector2i = game_of_life.get_brush_shape_size()
		rect_size = Vector2(max(1, shape_size.x), max(1, shape_size.y)) * cell_px
	else:
		rect_size = Vector2(_side, _side) * cell_px

	# Snap to integer pixels for pixel-perfect rendering
	rect_pos = Vector2(round(rect_pos.x), round(rect_pos.y))
	rect_size = Vector2(max(1, round(rect_size.x)), max(1, round(rect_size.y)))

	# If a brush shape texture is provided, draw it scaled to the brush cell area
	if game_of_life.has_brush_shape():
		var shape_size: Vector2i = game_of_life.get_brush_shape_size()
		if shape_size.x > 0 and shape_size.y > 0:
			var dest_rect = Rect2(rect_pos, rect_size)
			# Prefer the cached preview texture (with transparency for black)
			if _preview_tex != null:
				draw_texture_rect(_preview_tex, dest_rect, false)
			else:
				# Fallback to the raw texture if preview not ready
				var tex: Texture2D = game_of_life.get_brush_shape_texture()
				if tex:
					draw_texture_rect(tex, dest_rect, false)
			return

	# draw outline square indicating brush area
	draw_rect(Rect2(rect_pos, rect_size), color, false, line_width)
