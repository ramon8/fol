class_name GhostTemplate extends Node2D

@export var cell_size: int = 8
@export var gap: int = 1
@export var alive_color: Color = Color(1, 1, 1, 1)
@export var bg_color: Color = Color(0, 0, 0, 0)
@export var preview_scale: float = 1.0

@export var grid: Array = []
var _preview: Sprite2D

func _ready() -> void:
	visible = false
	# ensure there's a Sprite2D child we can use for the generated texture
	if has_node("Preview") and get_node("Preview") is Sprite2D:
		_preview = get_node("Preview")
	else:
		_preview = Sprite2D.new()
		_preview.name = "Preview"
		add_child(_preview)
	_preview.centered = false
	_preview.texture = null 
	if grid:
		_update_texture()

func set_grid(p_grid: Array) -> void:
	grid = p_grid
	_update_texture()

func _update_texture() -> void:
	# clear when empty
	visible = true
	if grid == null or grid.size() == 0:
		_preview.texture = null
		return

	var rows: int = grid.size()
	var cols: int = 0
	if rows > 0:
		cols = grid[0].size()

	var step: int = cell_size + gap
	var tex_w: int = cols * step - max(gap, 0)
	var tex_h: int = rows * step - max(gap, 0)

	if tex_w <= 0 or tex_h <= 0:
		_preview.texture = null
		return

	var img: Image = Image.create_empty(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	img.fill(bg_color)

	# paint alive cells
	for y in range(rows):
		# guard variable row shape
		if typeof(grid[y]) != TYPE_ARRAY:
			continue
		for x in range(grid[y].size()):
			var state = grid[y][x]
			if state == Globals.CELL_STATE.ALIVE:
				var sx := x * step
				var sy := y * step
				# fill the rectangle of pixels for this cell
				for py in range(sy, sy + cell_size):
					# bounds check (defensive)
					if py < 0 or py >= tex_h:
						continue
					for px in range(sx, sx + cell_size):
						if px < 0 or px >= tex_w:
							continue
						img.set_pixel(px, py, alive_color)

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_preview.texture = tex
	# prefer nearest sampling so small patterns stay crisp
	_preview.texture_filter = TextureFilter.TEXTURE_FILTER_NEAREST
	_preview.scale = Vector2(preview_scale, preview_scale)

func clear() -> void:
	visible = false
	grid = []
	_preview.texture = null
