extends Node2D

@export var gens_per_second: float = 10.0 # ← custom speed (generations per second)
@export var vp_a: SubViewport
@export var vp_b: SubViewport
@export var rect_a: ColorRect
@export var rect_b: ColorRect
@export var display: TextureRect

var current_is_a := true # cuál es el "estado actual" que se muestra
var running := false # start/stop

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
	mat.set_shader_parameter("brush_uv", uv)
	mat.set_shader_parameter("brush_down", left or right)
	mat.set_shader_parameter("erase", right)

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

	# Only advance on tick; otherwise shader copies state (frozen but editable)
	mat.set_shader_parameter("paused", !step_now)
	# ---------------------

	# Ping-pong swap each frame (fine: paused path just copies)
	(dst_rect.material as ShaderMaterial).set_shader_parameter("paused", !step_now)
	(src_rect.material as ShaderMaterial).set_shader_parameter("paused", true) # always frozen
	current_is_a = !current_is_a
	display.texture = dst_vp.get_texture()


func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			running = !running # Start/Stop con Space
		elif event.keycode == KEY_R:
			_randomize_board()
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
