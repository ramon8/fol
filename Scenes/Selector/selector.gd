class_name Selector extends Node2D

@export var border_color: Color = Color(0.2, 0.6, 1.0, 0.9)
@export var fill_color: Color = Color(0.2, 0.6, 1.0, 0.12)
@export var line_width: float = 2.0
@export var _game_of_life: GameOfLife

var _visible: bool = false
var _rect: Rect2 = Rect2()

func _ready() -> void:
	pass

func _draw() -> void:
	if not _visible:
		return
	# draw a translucent fill and an outline using explicit lines so we can control width
	draw_rect(_rect, fill_color)
	var p0 = _rect.position
	var p1 = p0 + Vector2(_rect.size.x, 0)
	var p2 = p0 + Vector2(_rect.size.x, _rect.size.y)
	var p3 = p0 + Vector2(0, _rect.size.y)
	draw_line(p0, p1, border_color, line_width)
	draw_line(p1, p2, border_color, line_width)
	draw_line(p2, p3, border_color, line_width)
	draw_line(p3, p0, border_color, line_width)

func set_selection(active: bool, a: Vector2i, b: Vector2i) -> void:
	# Primary API used by UI controller. If active -> draw/update, else remove
	if not active:
		remove_rect()
		return
	draw_selection(a, b)

func draw_selection(a: Vector2i, b: Vector2i) -> void:
	# initial draw (same as update)
	_update_rect_from_cells(a, b)

func update_selection(a: Vector2i, b: Vector2i) -> void:
	_update_rect_from_cells(a, b)

func remove_rect() -> void:
	_visible = false
	queue_redraw()

func _update_rect_from_cells(a: Vector2i, b: Vector2i) -> void:
	# Map cell coordinates (integers in [0..grid_size-1]) into local coordinates
	var minx = min(a.x, b.x)
	var miny = min(a.y, b.y)
	var maxx = max(a.x, b.x)
	var maxy = max(a.y, b.y)

	# cell pixel size in display-local coords: prefer on-screen rect_size (Control), fallback to size
	var dsp_size: Vector2
	if "rect_size" in _game_of_life.display:
		dsp_size = _game_of_life.display.rect_size
	else:
		dsp_size = _game_of_life.display.size
	var cell_px = Vector2(dsp_size.x / float(_game_of_life.grid_size), dsp_size.y / float(_game_of_life.grid_size))

	# top-left and bottom-right in display-local pixels
	var tl_disp = Vector2(minx * cell_px.x, miny * cell_px.y)
	var br_disp = Vector2((maxx + 1) * cell_px.x, (maxy + 1) * cell_px.y)

	# convert to global (world) coordinates using the display global transform (include translation)
	var disp_xform = _game_of_life.display.get_global_transform()
	# Transform2D.xform may not exist in this Godot version; replicate by applying basis_xform and origin
	var tl_global = disp_xform.origin + disp_xform.basis_xform(tl_disp)
	var br_global = disp_xform.origin + disp_xform.basis_xform(br_disp)

	# convert global positions to this node's local coordinates so drawing lines up in scene
	var tl_local = to_local(tl_global)
	var br_local = to_local(br_global)

	# normalize rect so size is positive and position is top-left
	var x0 = min(tl_local.x, br_local.x)
	var y0 = min(tl_local.y, br_local.y)
	var x1 = max(tl_local.x, br_local.x)
	var y1 = max(tl_local.y, br_local.y)
	_rect = Rect2(Vector2(x0, y0), Vector2(x1 - x0, y1 - y0))
	_visible = true
	queue_redraw()
