extends Node2D

@export var zoom_min: float = 0.5
@export var zoom_max: float = 5.0
@export var zoom_step: float = 0.1

var _zoom: float = 1.0

var _panning := false
var _pan_start_mouse := Vector2.ZERO
var _pan_start_pos := Vector2.ZERO

func _ready() -> void:
	_zoom = scale.x

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_apply_zoom_at_mouse(zoom_step, event.position)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_apply_zoom_at_mouse(-zoom_step, event.position)
			elif event.button_index == MOUSE_BUTTON_MIDDLE:
				_panning = true
				_pan_start_mouse = event.position
				_pan_start_pos = position
		else:
			if event.button_index == MOUSE_BUTTON_MIDDLE:
				_panning = false
	elif event is InputEventMouseMotion and _panning:
		position = _pan_start_pos + (event.position - _pan_start_mouse)

func _apply_zoom_at_mouse(delta_zoom: float, _viewport_mouse_pos: Vector2) -> void:
	var new_zoom = clamp(_zoom + delta_zoom, zoom_min, zoom_max)
	if is_equal_approx(new_zoom, _zoom):
		return
	# pivot on mouse position in viewport
	# compute the local point under the mouse before scaling
	var gmouse: Vector2 = get_global_mouse_position()
	var local_before: Vector2 = to_local(gmouse)

	_zoom = new_zoom
	scale = Vector2(_zoom, _zoom)

	# find where that same local point maps after scaling, in global space
	var after_global: Vector2 = to_global(local_before)
	# adjust position so the point under the mouse stays fixed in viewport
	var delta: Vector2 = gmouse - after_global
	position += delta
