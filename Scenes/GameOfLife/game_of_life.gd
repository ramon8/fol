@tool
class_name GameOfLife extends Node2D

@export var gens_per_second: float = 10.0 # ← custom speed (generations per second)
@export var vp_a: SubViewport
@export var vp_b: SubViewport
@export var rect_a: ColorRect
@export var rect_b: ColorRect
@export var display: TextureRect
@export var brush_side: int = 1 # variable brush size in cells
@export var brush_enabled: bool = true # disable painting when selecting
@export var brush_follow_mouse: bool = true # if false, use brush_cell as anchor

var brush_cell: Vector2i = Vector2i(-1, -1) # center cell for brush when keyboard-controlled

var current_is_a := true # cuál es el "estado actual" que se muestra
var running := false # start/stop
var step := false # step

@export var grid_size: int = 1000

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

var _acc := 0.0
var _brush_shape_image: Image = null
var _brush_shape_tex: ImageTexture = null
var _has_brush_shape: bool = false
var _brush_shape_w: int = 0
var _brush_shape_h: int = 0

func _process(dt):
	var src_vp: SubViewport = vp_a if current_is_a else vp_b
	var dst_rect: ColorRect = rect_b if current_is_a else rect_a
	var dst_vp: SubViewport = vp_b if current_is_a else vp_a
	var src_rect: ColorRect = rect_a if current_is_a else rect_b

	var mat := dst_rect.material as ShaderMaterial
	mat.set_shader_parameter("state_tex", src_vp.get_texture())
	mat.set_shader_parameter("grid", grid_size)

	# Mouse/keyboard brush: prefer mouse when following and inside display; otherwise use locked cell
	var uv_mouse = _mouse_uv_on_display()
	var uv: Vector2
	if brush_follow_mouse and uv_mouse.x >= 0.0:
		uv = uv_mouse
	elif brush_cell.x >= 0:
		var gsize := float(grid_size)
		uv = (Vector2(brush_cell) + Vector2(0.5, 0.5)) / gsize
	else:
		uv = Vector2(-1, -1)
	var left = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var right = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var can_paint := brush_enabled
	mat.set_shader_parameter("brush_uv", uv)
	mat.set_shader_parameter("brush_down", can_paint and (left or right))
	mat.set_shader_parameter("erase", right)
	mat.set_shader_parameter("brush_side", clamp(brush_side, 1, grid_size))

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
	# nothing to consume


func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			running = !running # Start/Stop con Space
		elif event.keycode == KEY_Q:
			_randomize_board()
		elif event.keycode == KEY_S:
			step = true
		elif event.keycode == KEY_C:
			_clear_board()
		elif event.keycode == KEY_PLUS or event.keycode == KEY_KP_ADD or event.keycode == KEY_EQUAL:
			brush_side = clamp(brush_side + 1, 1, grid_size)
		elif event.keycode == KEY_MINUS or event.keycode == KEY_KP_SUBTRACT:
			brush_side = clamp(brush_side - 1, 1, grid_size)
		elif event.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
			_nudge_brush_by_key(event.keycode)
	elif event is InputEventMouseMotion:
		# Only switch back when there is actual movement (not just clicks)
		if event.relative.length() > 0.0 and display:
			var pos = display.get_local_mouse_position()
			var size = display.size
			if pos.x >= 0 and pos.y >= 0 and pos.x < size.x and pos.y < size.y:
				brush_follow_mouse = true


func _mouse_uv_on_display() -> Vector2:
	# UV en [0..1] sobre el TextureRect; devuelve (-1,-1) si el ratón está fuera
	var pos = display.get_local_mouse_position()
	if pos.x < 0 or pos.y < 0 or pos.x >= display.size.x or pos.y >= display.size.y:
		return Vector2(-1, -1)
	return pos / display.size

func _mouse_cell_on_display() -> Vector2i:
	var pos = display.get_local_mouse_position()
	if pos.x < 0 or pos.y < 0 or pos.x >= display.size.x or pos.y >= display.size.y:
		return Vector2i(-1, -1)
	var uv = pos / display.size
	var g = grid_size
	return Vector2i(int(floor(uv.x * g)), int(floor(uv.y * g)))

func _nudge_brush_by_key(keycode: int) -> void:
	var g = grid_size
	# initialize brush_cell from mouse if not set or following mouse
	if brush_cell.x < 0 or brush_follow_mouse:
		var mc = _mouse_cell_on_display()
		brush_cell = mc if mc.x >= 0 else Vector2i(0, 0)
		brush_follow_mouse = false
	var dx := 0
	var dy := 0
	if keycode == KEY_LEFT:
		dx = -1
	elif keycode == KEY_RIGHT:
		dx = 1
	elif keycode == KEY_UP:
		dy = -1
	elif keycode == KEY_DOWN:
		dy = 1
	brush_cell.x = clamp(brush_cell.x + dx, 0, g - 1)
	brush_cell.y = clamp(brush_cell.y + dy, 0, g - 1)

func get_brush_follow_mouse() -> bool:
	return brush_follow_mouse

func get_brush_cell() -> Vector2i:
	return brush_cell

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

func set_brush_shape_from_image(img: Image) -> void:
	if not img:
		clear_brush_shape()
		return
	_brush_shape_image = img
	_brush_shape_w = img.get_width()
	_brush_shape_h = img.get_height()
	# create a texture with nearest sampling (no filtering) so texels map 1:1 to cells
	var tex = ImageTexture.create_from_image(img)
	_brush_shape_tex = tex
	_has_brush_shape = true
	_push_shape_to_materials()

func clear_brush_shape() -> void:
	_brush_shape_image = null
	_brush_shape_tex = null
	_has_brush_shape = false
	_brush_shape_w = 0
	_brush_shape_h = 0
	_push_shape_to_materials()

func _push_shape_to_materials() -> void:
	var mats = [rect_a.material as ShaderMaterial, rect_b.material as ShaderMaterial]
	for mat in mats:
		mat.set_shader_parameter("has_brush_shape", _has_brush_shape)
		if _has_brush_shape and _brush_shape_tex:
			mat.set_shader_parameter("brush_shape_tex", _brush_shape_tex)
			mat.set_shader_parameter("brush_shape_w", _brush_shape_w)
			mat.set_shader_parameter("brush_shape_h", _brush_shape_h)

func has_brush_shape() -> bool:
	return _has_brush_shape

func get_brush_shape_texture() -> Texture2D:
	return _brush_shape_tex

func get_brush_shape_size() -> Vector2i:
	return Vector2i(_brush_shape_w, _brush_shape_h)

func _clear_board():
	var mat_a = rect_a.material as ShaderMaterial
	var mat_b = rect_b.material as ShaderMaterial

	for mat in [mat_a, mat_b]:
		mat.set_shader_parameter("clear_all", true)

	await get_tree().process_frame
	await get_tree().process_frame

	for mat in [mat_a, mat_b]:
		mat.set_shader_parameter("clear_all", false)
