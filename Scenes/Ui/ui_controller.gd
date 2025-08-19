extends CanvasLayer

const SPEED_MAX := 240

@onready var right_menu: PanelContainer = $RightMenu
@onready var add_btn: Button = $RightMenu/VBox/AddPatternButton
@onready var save_btn: Button = $RightMenu/VBox/SaveButton
@onready var cancel_btn: Button = $RightMenu/VBox/CancelButton
@export var selector: Selector
@export var patterns_vbox: VBoxContainer

# Selection state
var selecting: bool = false
var selection_active: bool = false
var sel_start_cell: Vector2i
var sel_end_cell: Vector2i
var selection_finished: bool = false

# Data sink
var saved_patterns: Array = [] # stores matrices

@export var game_of_life: GameOfLife
var _pattern_list_path: String = "pattern_list.json"

# UI: dynamically created button to stop using a pattern
var stop_use_btn: Button
var _current_pattern_idx: int = -1
var speed_hbox: HBoxContainer
var speed_slider: HSlider
var speed_value: Label



func _ready() -> void:
	add_btn.pressed.connect(_on_add_pressed)
	save_btn.pressed.connect(_on_save_pressed)
	cancel_btn.pressed.connect(_on_cancel_pressed)
	# Create "Stop Using Pattern" button in the right menu
	var menu_vbox: VBoxContainer = add_btn.get_parent()
	stop_use_btn = Button.new()
	stop_use_btn.text = "Stop using pattern"
	stop_use_btn.pressed.connect(_on_stop_use_pressed)
	menu_vbox.add_child(stop_use_btn)

	# Create Generations Speed slider (1..60 gen/s)
	speed_hbox = HBoxContainer.new()
	var speed_lbl := Label.new()
	speed_lbl.text = "Speed"
	speed_hbox.add_child(speed_lbl)
	speed_slider = HSlider.new()
	speed_slider.min_value = 1
	speed_slider.max_value = SPEED_MAX
	speed_slider.step = 1
	speed_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_slider.value_changed.connect(_on_speed_changed)
	speed_hbox.add_child(speed_slider)
	speed_value = Label.new()
	speed_value.text = "" # will be set below
	speed_hbox.add_child(speed_value)
	menu_vbox.add_child(speed_hbox)
	# Initialize slider/value from current game speed
	if game_of_life:
		var v = clamp(int(round(game_of_life.gens_per_second)), 1, SPEED_MAX)
		speed_slider.value = v
		_update_speed_label(v)
	set_process_input(true)
	set_process_unhandled_input(true)
	# ensure selector starts hidden
	if selector:
		selector.remove_rect()
	# load persisted patterns and refresh UI
	_load_patterns_from_disk()
	_refresh_patterns_ui()
	_update_menu()


func _load_patterns_from_disk() -> void:
	saved_patterns.clear()
	var path = ProjectSettings.globalize_path("res://") + _pattern_list_path
	var f = FileAccess.open(path, FileAccess.READ)
	if not f:
		var user_path = "user://" + _pattern_list_path
		f = FileAccess.open(user_path, FileAccess.READ)
	if not f:
		return
	var text = f.get_as_text()
	f.close()
	var arr = JSON.parse_string(text)
	if typeof(arr) != TYPE_ARRAY:
		return
	for entry in arr:
		if typeof(entry) == TYPE_DICTIONARY and entry.has("matrix"):
			saved_patterns.append(entry["matrix"])

func _input(event: InputEvent) -> void:
	# Intercept Ctrl+C early so it doesn't propagate (prevents GameOfLife from clearing the board)
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		if kev.keycode == KEY_C and kev.ctrl_pressed:
			if selection_active or selection_finished:
				_copy_selection_to_brush()
				# End selection mode after copying and re-enable painting
				selecting = false
				selection_active = false
				selection_finished = false
				if game_of_life:
					game_of_life.brush_enabled = true
				if selector:
					selector.remove_rect()
				_update_menu()
				get_viewport().set_input_as_handled() # stop further handling
				return

func _unhandled_input(event: InputEvent) -> void:
	# Prevent GameOfLife from reacting to UI mouse interactions
	if right_menu.visible:
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			var mp = get_viewport().get_mouse_position()
			if right_menu.get_global_rect().has_point(mp):
				get_viewport().set_input_as_handled()
				# don't return; still allow our own handlers below if needed
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			# ESC: first remove active pattern from mouse; if none, close the menu if open
			if game_of_life and game_of_life.has_brush_shape():
				_on_stop_use_pressed()
				get_viewport().set_input_as_handled()
				return
			elif right_menu.visible:
				right_menu.visible = false
				get_viewport().set_input_as_handled()
				return
		elif event.keycode == KEY_R and right_menu.visible:
			# When menu is open, R rotates active pattern instead of randomizing the board
			_rotate_active_pattern_90()
			get_viewport().set_input_as_handled()
			return
		elif event.keycode == KEY_F and right_menu.visible:
			# When menu is open, F flips the active pattern horizontally
			_flip_active_pattern_h()
			get_viewport().set_input_as_handled()
			return
	if not selecting:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_begin_selection()
		elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_end_selection()
	elif event is InputEventMouseMotion and selection_active:
		_update_selection_to_mouse()

func _on_add_pressed() -> void:
	# If a pattern is currently active on the mouse, clear it when starting a new selection
	if game_of_life and game_of_life.has_brush_shape():
		game_of_life.clear_brush_shape()
	selecting = true
	selection_active = false
	selection_finished = false
	sel_start_cell = Vector2i.ZERO
	sel_end_cell = Vector2i.ZERO
	game_of_life.brush_enabled = false
	selector.remove_rect()
	_update_menu()

func _copy_selection_to_brush() -> void:
	# Determine selection bounds: if dragging, use current mouse as end
	var a: Vector2i = sel_start_cell
	var b: Vector2i = sel_end_cell
	if selection_active:
		var mc = _mouse_cell()
		if mc.x >= 0:
			b = mc
	# Build matrix
	var mat = _extract_selection_matrix(a, b)
	if mat.size() == 0:
		return
	# Convert to image (white opaque for 1, black opaque for 0 since shader uses R; transparency not needed here)
	var h: int = mat.size()
	var w: int = mat[0].size()
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			var v = mat[y][x]
			img.set_pixel(x, y, Color(1,1,1,1) if v == 1 else Color(0,0,0,1))
	# Apply as brush shape
	if game_of_life:
		game_of_life.set_brush_shape_from_image(img)
	# Keep selection and canvas unchanged (copy, not cut); do not re-enable painting or close selection

func _on_save_pressed() -> void:
	# allow saving after selection finished
	if not selection_finished:
		return
	var mat = _extract_selection_matrix(sel_start_cell, sel_end_cell)
	if mat.size() > 0:
		saved_patterns.append(mat)
		# persist to disk
		_save_patterns_to_disk()
		_refresh_patterns_ui()
	selecting = false
	selection_active = false
	selection_finished = false
	game_of_life.brush_enabled = true
	if selector:
		selector.remove_rect()
	_update_menu()

func _on_cancel_pressed() -> void:
	selecting = false
	selection_active = false
	selection_finished = false
	game_of_life.brush_enabled = true
	if selector:
		selector.remove_rect()
	_update_menu()

func _process(_dt: float) -> void:
	# While mouse is over UI, disable painting to avoid accidental draws
	if game_of_life == null:
		return
	var ui_hover := _is_mouse_over_ui()
	# Preserve selection disable, otherwise enable only if not hovering UI
	game_of_life.brush_enabled = (not selecting) and (not ui_hover)

func _is_mouse_over_ui() -> bool:
	if not right_menu or not right_menu.visible:
		return false
	var mp = get_viewport().get_mouse_position()
	return right_menu.get_global_rect().has_point(mp)

func _save_patterns_to_disk() -> void:
	var arr := []
	for i in range(saved_patterns.size()):
		var entry = {"name": "pattern%d" % i, "matrix": saved_patterns[i]}
		arr.append(entry)
	var json = JSON.stringify(arr)
	var path = ProjectSettings.globalize_path("res://") + _pattern_list_path
	var ok = false
	# Try to write in project root; if not writable, fallback to user://
	var f = FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(json)
		f.close()
		ok = true
	else:
		var user_path = "user://" + _pattern_list_path
		var fu = FileAccess.open(user_path, FileAccess.WRITE)
		if fu:
			fu.store_string(json)
			fu.close()
			ok = true
	if not ok:
		push_warning("Failed to save pattern list to disk")

func _refresh_patterns_ui() -> void:
	# Clear existing
	for child in patterns_vbox.get_children():
		child.queue_free()
	# Populate with saved_patterns (dummy cards)
	for i in range(saved_patterns.size()):
		var h = HBoxContainer.new()
		# Optional tiny preview if pattern is small
		var mat = saved_patterns[i]
		var ph = mat.size() if typeof(mat) == TYPE_ARRAY else 0
		var pw = mat[0].size() if ph > 0 and typeof(mat[0]) == TYPE_ARRAY else 0
		if pw > 0 and ph > 0:
			var img := Image.create(pw, ph, false, Image.FORMAT_RGBA8)
			for yy in range(ph):
				for xx in range(pw):
					var v = mat[yy][xx]
					# white for live, transparent for dead
					img.set_pixel(xx, yy, Color(1, 1, 1, 1) if v == 1 else Color(0, 0, 0, 0))
			# Fit into a small square while preserving aspect; nearest for pixel look
			var max_side: int = 48
			var max_dim: int = max(pw, ph)
			var scale_exact: float = float(max_side) / float(max(1, max_dim))
			var nw: int
			var nh: int
			if scale_exact >= 1.0:
				# upscale with integer scale for pixel-perfect
				var int_scale: int = max(1, int(floor(scale_exact)))
				nw = max(1, pw * int_scale)
				nh = max(1, ph * int_scale)
			else:
				# downscale with nearest neighbor to fit
				nw = max(1, int(round(float(pw) * scale_exact)))
				nh = max(1, int(round(float(ph) * scale_exact)))
			img.resize(nw, nh, Image.INTERPOLATE_NEAREST)
			var tex := ImageTexture.create_from_image(img)
			var tex_rect := TextureRect.new()
			tex_rect.texture = tex
			# tex_rect.custom_min_size = Vector2(max_side, max_side)
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP
			tex_rect.expand_mode = TextureRect.EXPAND_KEEP_SIZE
			tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			h.add_child(tex_rect)

		var lbl = Label.new()
		lbl.text = "pattern%d" % i
		h.add_child(lbl)
		var use_btn = Button.new()
		use_btn.text = "Use"
		use_btn.pressed.connect(func():
			_use_pattern(i)
		)
		h.add_child(use_btn)
		var rem_btn = Button.new()
		rem_btn.text = "Remove"
		rem_btn.pressed.connect(func():
			_remove_pattern(i)
		)
		h.add_child(rem_btn)
		patterns_vbox.add_child(h)

func _remove_pattern(idx: int) -> void:
	if idx < 0 or idx >= saved_patterns.size():
		return
	saved_patterns.remove_at(idx)
	_save_patterns_to_disk()
	_refresh_patterns_ui()

func _use_pattern(idx: int) -> void:
	if idx < 0 or idx >= saved_patterns.size():
		return
	var mat = saved_patterns[idx]
	# Build an Image where R channel 1.0 = live
	var h = mat.size()
	if h == 0:
		return
	var w = mat[0].size()
	var img = Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			var v = mat[y][x]
			var c = Color(1,1,1,1) if v == 1 else Color(0,0,0,1)
			img.set_pixel(x, y, c)
	# set as brush shape in game
	if game_of_life:
		game_of_life.set_brush_shape_from_image(img)
	_current_pattern_idx = idx
	_update_menu()

func _on_stop_use_pressed() -> void:
	if game_of_life:
		game_of_life.clear_brush_shape()
	_current_pattern_idx = -1
	_update_menu()

func _update_menu() -> void:
	add_btn.visible = not selecting
	save_btn.visible = selecting and selection_finished
	cancel_btn.visible = selecting
	if stop_use_btn:
		stop_use_btn.visible = game_of_life != null and game_of_life.has_brush_shape()
	# keep speed slider in sync when menu refreshes
	if speed_slider and game_of_life:
		var v = clamp(int(round(game_of_life.gens_per_second)), 1, SPEED_MAX)
		if int(speed_slider.value) != v:
			speed_slider.value = v
			_update_speed_label(v)

func _on_speed_changed(value: float) -> void:
	var v: int = clamp(int(round(value)), 1, SPEED_MAX)
	_update_speed_label(v)
	if game_of_life:
		game_of_life.gens_per_second = float(v)

func _update_speed_label(v: int) -> void:
	if speed_value:
		speed_value.text = "%d/s" % v

func _rotate_active_pattern_90() -> void:
	if game_of_life == null:
		return
	if not game_of_life.has_brush_shape():
		return
	# get current brush as image, rotate 90° clockwise, and set back
	var tex: Texture2D = game_of_life.get_brush_shape_texture()
	if tex == null:
		return
	var src: Image = tex.get_image()
	if src == null:
		return
	var w: int = src.get_width()
	var h: int = src.get_height()
	if w <= 0 or h <= 0:
		return
	var dst: Image = Image.create(h, w, false, src.get_format())
	for y in range(h):
		for x in range(w):
			var c: Color = src.get_pixel(x, y)
			var nx: int = y
			var ny: int = (w - 1) - x
			dst.set_pixel(nx, ny, c)
	game_of_life.set_brush_shape_from_image(dst)

func _flip_active_pattern_h() -> void:
	if game_of_life == null:
		return
	if not game_of_life.has_brush_shape():
		return
	var tex: Texture2D = game_of_life.get_brush_shape_texture()
	if tex == null:
		return
	var src: Image = tex.get_image()
	if src == null:
		return
	var w: int = src.get_width()
	var h: int = src.get_height()
	if w <= 0 or h <= 0:
		return
	var dst: Image = Image.create(w, h, false, src.get_format())
	for y in range(h):
		for x in range(w):
			var c: Color = src.get_pixel(x, y)
			var nx: int = (w - 1) - x
			dst.set_pixel(nx, y, c)
	game_of_life.set_brush_shape_from_image(dst)

func _begin_selection() -> void:
	# If a finished selection exists, start a new one when the user clicks the canvas
	if selection_finished:
		selection_finished = false
		if selector:
			selector.remove_rect()
	var cell = _mouse_cell()
	if cell.x < 0:
		return
	sel_start_cell = cell
	sel_end_cell = cell
	selection_active = true
	if selector:
		selector.draw_selection(sel_start_cell, sel_end_cell)
	_update_menu()

func _end_selection() -> void:
	if not selection_active:
		return
	sel_end_cell = _mouse_cell()
	if sel_end_cell.x < 0:
		# ended outside display: cancel
		selection_active = false
		_update_menu()
		return
	# finalize selection and keep it visible until user saves/cancels or re-enters add mode
	selection_active = false
	selection_finished = true
	if selector:
		selector.update_selection(sel_start_cell, sel_end_cell)
	_update_menu()

func _update_selection_to_mouse() -> void:
	var cell = _mouse_cell()
	if cell.x < 0:
		return
	sel_end_cell = cell
	if selector:
		selector.update_selection(sel_start_cell, sel_end_cell)

func _mouse_cell() -> Vector2i:
	var pos = game_of_life.display.get_local_mouse_position()
	var size = game_of_life.display.size
	if pos.x < 0 or pos.y < 0 or pos.x >= size.x or pos.y >= size.y:
		return Vector2i(-1, -1)
	var uv = pos / size
	var g = game_of_life.grid_size
	return Vector2i(int(floor(uv.x * g)), int(floor(uv.y * g)))

func _extract_selection_matrix(a: Vector2i, b: Vector2i) -> Array:
	var minx = min(a.x, b.x)
	var miny = min(a.y, b.y)
	var maxx = max(a.x, b.x)
	var maxy = max(a.y, b.y)
	var w = max(0, maxx - minx + 1)
	var h = max(0, maxy - miny + 1)
	if w == 0 or h == 0:
		return []
	var mat: Array = []
	mat.resize(h)
	# Sample current state by reading the vp texture via shader readback is not trivial; instead,
	# we can rely on the state texture colors in the display. For now, we ask the shader definition:
	# state is stored in R channel 0/1. Use get_texture().get_image() on the active viewport.
	var active_vp: SubViewport = game_of_life.vp_a if game_of_life.current_is_a else game_of_life.vp_b
	var img: Image = active_vp.get_texture().get_image()
	for y in range(h):
		var row: Array = []
		row.resize(w)
		for x in range(w):
			var cx = clamp(minx + x, 0, game_of_life.grid_size - 1)
			var cy = clamp(miny + y, 0, game_of_life.grid_size - 1)
			var col: Color = img.get_pixel(cx, cy)
			row[x] = 1 if col.r >= 0.5 else 0
		mat[y] = row
	return mat

# drawing moved to SelectionOverlay
