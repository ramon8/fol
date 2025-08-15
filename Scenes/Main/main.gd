extends Node2D

@export var gens_per_second: float = 10.0  # ← custom speed (generations per second)
@export var vp_a: SubViewport
@export var vp_b: SubViewport
@export var rect_a: ColorRect
@export var rect_b: ColorRect
@export var display: TextureRect

var current_is_a := true # cuál es el "estado actual" que se muestra
var running := false # start/stop

var grid_size = 50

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
	display.size = Vector2(grid_size, grid_size) * 10

var _acc := 0.0

func _process(dt):
	var src_vp  : SubViewport =  vp_a if current_is_a else vp_b
	var dst_rect: ColorRect   = rect_b if current_is_a else rect_a
	var dst_vp  : SubViewport = vp_b if current_is_a else vp_a

	var mat := dst_rect.material as ShaderMaterial
	mat.set_shader_parameter("state_tex", src_vp.get_texture())
	mat.set_shader_parameter("grid", grid_size)

	# Mouse brush (unchanged)
	var uv = _mouse_uv_on_display()
	var left  = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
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
			_acc -= interval			# keep leftover for stable timing
	else:
		_acc = 0.0

	# Only advance on tick; otherwise shader copies state (frozen but editable)
	mat.set_shader_parameter("paused", !step_now)
	# ---------------------

	# Ping-pong swap each frame (fine: paused path just copies)
	current_is_a = !current_is_a
	display.texture = dst_vp.get_texture()


func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			running = !running # Start/Stop con Space

func _mouse_uv_on_display() -> Vector2:
	# UV en [0..1] sobre el TextureRect; devuelve (-1,-1) si el ratón está fuera
	var pos = display.get_local_mouse_position()
	if pos.x < 0 or pos.y < 0 or pos.x >= display.size.x or pos.y >= display.size.y:
		return Vector2(-1, -1)
	return pos / display.size
