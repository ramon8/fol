class_name Wire extends Node2D

signal wire_clicked(wire)

@export var sprite: Sprite2D
@export var area: Area2D
@export var state: Globals.WIRE_STATE = Globals.WIRE_STATE.EMPTY

func _ready() -> void:
	area.connect("input_event", _on_area_input_event)

func set_state(new_state: Globals.WIRE_STATE) -> void:
	state = new_state
	match state:
		Globals.WIRE_STATE.CONDUCTOR:
			sprite.texture = preload("res://Assets/conductor.png")
		Globals.WIRE_STATE.HEAD:
			sprite.texture = preload("res://Assets/head.png")
		Globals.WIRE_STATE.TAIL:
			sprite.texture = preload("res://Assets/tail.png")
		Globals.WIRE_STATE.EMPTY:
			sprite.texture = preload("res://Assets/empty.png")

func _on_area_input_event(_viewport, event, _shape_idx):
	if event is InputEventMouseButton and event.pressed:
		emit_signal("wire_clicked", self)
