extends Node2D

@export var gens_per_second: float = 10.0 # ← custom speed (generations per second)
@export var vp_a: SubViewport
@export var vp_b: SubViewport
@export var rect_a: ColorRect
@export var rect_b: ColorRect
@export var display: TextureRect

var current_is_a := true # cuál es el "estado actual" que se muestra
var running := false # start/stop
var step := false # step

# --- Shape stamp support ---
var _shape_enabled: bool = false
var _shape_size: Vector2i = Vector2i.ZERO
var _shape_tex: Texture2D
var _force_stamp: bool = false
var _force_uv: Vector2 = Vector2(-1, -1)
var _force_erase: bool = false

# --- Zoom config ---
@export var grid_size: int = 1000
@export var zoom_min: float = 0.5
@export var zoom_max: float = 5.0
@export var zoom_step: float = 0.1
var _zoom: float = 1.0
var _base_display_size: Vector2
var _panning := false
var _pan_start_mouse := Vector2.ZERO
var _pan_start_pos := Vector2.ZERO

func _apply_zoom():
	_zoom = clamp(_zoom, zoom_min, zoom_max)
	if display:
		display.size = _base_display_size * _zoom

func _apply_zoom_with_pivot(uv: Vector2, viewport_mouse_pos: Vector2):
	# uv is expected in [0..1] relative to display, viewport_mouse_pos is in viewport coords
	_zoom = clamp(_zoom, zoom_min, zoom_max)
	if not display:
		return
	var new_size := _base_display_size * _zoom
	# If uv is invalid, just apply without pivot
	if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
		display.size = new_size
		return
	# Maintain the point under the mouse stable in viewport space
	var new_pos := viewport_mouse_pos - (uv * new_size)
	display.position = new_pos
	display.size = new_size

func _ready():
	# Ajustes de los viewports (500x500)
	vp_a.size = Vector2i(grid_size, grid_size)
	vp_b.size = Vector2i(grid_size, grid_size)
	await get_tree().process_frame

	# Enlazamos cada material con la textura del otro viewport (ping-pong)
	(rect_a.material as ShaderMaterial).set_shader_parameter("state_tex", vp_b.get_texture())
	(rect_b.material as ShaderMaterial).set_shader_parameter("state_tex", vp_a.get_texture())

	# Mostramos A inicialmente
	display.texture = vp_a.get_texture()
	display.size = Vector2(grid_size, grid_size)
	_base_display_size = display.size
	_apply_zoom()

var _acc := 0.0

func _process(dt):
	var src_vp: SubViewport = vp_a if current_is_a else vp_b
	var dst_rect: ColorRect = rect_b if current_is_a else rect_a
	var dst_vp: SubViewport = vp_b if current_is_a else vp_a
	var src_rect: ColorRect = rect_a if current_is_a else rect_b

	var mat := dst_rect.material as ShaderMaterial
	mat.set_shader_parameter("state_tex", src_vp.get_texture())
	mat.set_shader_parameter("grid", grid_size)

	# Mouse brush (unchanged)
	var uv = _mouse_uv_on_display()
	var left = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var right = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	# Allow one-off forced stamps (e.g., via hotkey) overriding mouse for this frame
	var use_uv: Vector2 = _force_uv if _force_stamp else uv
	var use_down: bool = (left or right) or _force_stamp
	var use_erase: bool = _force_erase if _force_stamp else right
	mat.set_shader_parameter("brush_uv", use_uv)
	mat.set_shader_parameter("brush_down", use_down)
	mat.set_shader_parameter("erase", use_erase)
	mat.set_shader_parameter("brush_side", 50)

	# Ensure shape uniforms are kept in sync (no-op if none set)
	# We mirror to both materials elsewhere when loading a shape.

	# --- speed control ---
	var step_now := false
	if running and gens_per_second > 0.0:
		_acc += dt
		var interval := 1.0 / gens_per_second
		if _acc >= interval:
			step_now = true
			_acc -= interval # keep leftover for stable timing
	else:
		_acc = 0.0

	step_now = step_now || step
	# Only advance on tick; otherwise shader copies state (frozen but editable)
	mat.set_shader_parameter("paused", !step_now)
	# ---------------------

	# Ping-pong swap each frame (fine: paused path just copies)
	(dst_rect.material as ShaderMaterial).set_shader_parameter("paused", !step_now)
	(src_rect.material as ShaderMaterial).set_shader_parameter("paused", true) # always frozen
	current_is_a = !current_is_a
	display.texture = dst_vp.get_texture()
	step = false
	_force_stamp = false # consume one-off stamp


func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			running = !running # Start/Stop con Space
		elif event.keycode == KEY_R:
			_randomize_board()
		elif event.keycode == KEY_S:
			step = true
		elif event.keycode == KEY_P:
			# Demo: place a glider shape under the mouse once when pressing P
			var uv := _mouse_uv_on_display()
			if uv.x >= 0.0:
				_use_demo_glider(uv)
		elif event.keycode == KEY_O:
			# Clear custom shape usage
			clear_shape()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom += zoom_step
			var uv := _mouse_uv_on_display()
			_apply_zoom_with_pivot(uv, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom -= zoom_step
			var uv := _mouse_uv_on_display()
			_apply_zoom_with_pivot(uv, event.position)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = true
			_pan_start_mouse = event.position
			_pan_start_pos = display.position
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = false
	elif event is InputEventMouseMotion and _panning:
		display.position = _pan_start_pos + (event.position - _pan_start_mouse)


func _mouse_uv_on_display() -> Vector2:
	# UV en [0..1] sobre el TextureRect; devuelve (-1,-1) si el ratón está fuera
	var pos = display.get_local_mouse_position()
	if pos.x < 0 or pos.y < 0 or pos.x >= display.size.x or pos.y >= display.size.y:
		return Vector2(-1, -1)
	return pos / display.size

func _randomize_board():
	var mat_a = rect_a.material as ShaderMaterial
	var mat_b = rect_b.material as ShaderMaterial

	var seed_val = randf() * 1000.0
	for mat in [mat_a, mat_b]:
		mat.set_shader_parameter("randomize", true)
		mat.set_shader_parameter("rand_seed", seed_val)

	await get_tree().process_frame # let both viewports render once
	await get_tree().process_frame # let both viewports render once

	for mat in [mat_a, mat_b]:
		mat.set_shader_parameter("randomize", false)


# --- Public API: set any shape from a 0/1 matrix ---
func set_shape_from_matrix(matrix: Array) -> void:
	# matrix is expected as Array of Arrays; values truthy=>alive(1), falsy=>dead(0)
	if matrix.is_empty():
		clear_shape()
		return
	var h: int = matrix.size()
	var w: int = 0
	for row in matrix:
		if row is Array and row.size() > w:
			w = row.size()
	if w <= 0 or h <= 0:
		clear_shape()
		return
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var row: Array = matrix[y] if y < matrix.size() else []
		for x in range(w):
			var v := 0
			if x < row.size():
				v = int(row[x])
			var col := Color(1,1,1,1) if v != 0 else Color(0,0,0,1)
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_shape_tex = tex
	_shape_size = Vector2i(w, h)
	_shape_enabled = true
	_apply_shape_uniforms()

func clear_shape():
	_shape_enabled = false
	_shape_size = Vector2i.ZERO
	_apply_shape_uniforms()

func _apply_shape_uniforms():
	var mats: Array = [rect_a.material, rect_b.material]
	for m in mats:
		var sm := m as ShaderMaterial
		if sm == null:
			continue
		sm.set_shader_parameter("shape_use", _shape_enabled)
		sm.set_shader_parameter("shape_size", _shape_size)
		if _shape_tex != null:
			sm.set_shader_parameter("shape_tex", _shape_tex)

# Helper: demo shape and one-off stamp at UV
func _use_demo_glider(uv: Vector2):
	var glider := [
		[0,1,0],
		[0,0,1],
		[1,1,1],
	]
	set_shape_from_matrix(glider)
	_force_uv = uv
	_force_erase = false
	_force_stamp = true
