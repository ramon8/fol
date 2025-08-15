class_name Cell extends Node2D

signal mouse_down(cell)
signal mouse_up(cell)
signal mouse_move(cell)

@export var sprite: Sprite2D
@export var area: Area2D
@export var state: Globals.CELL_STATE = Globals.CELL_STATE.DEAD

func _ready() -> void:
	area.connect("input_event", _on_area_input_event)

func set_state(new_state: Globals.CELL_STATE) -> void:
	state = new_state
	match state:
		Globals.CELL_STATE.ALIVE:
			sprite.texture = preload("res://Assets/alive.png")
		Globals.CELL_STATE.DEAD:
			sprite.texture = preload("res://Assets/dead.png")

func _on_area_input_event(_viewport, event, _shape_idx):
	# Mouse button events
	if event is InputEventMouseButton:
		if event.pressed:
			# preserve existing clicked behavior
			emit_signal("mouse_down", self)
		else:
			emit_signal("mouse_up", self)
	# Mouse motion events
	elif event is InputEventMouseMotion:
		emit_signal("mouse_move", self)
