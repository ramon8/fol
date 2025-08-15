class_name Selector extends Node2D

@export var nine_patch_rect: NinePatchRect

func _ready() -> void:
	visible = false

func _set_size(size: Vector2) -> void:
	nine_patch_rect.size = size

func _set_position(_position: Vector2) -> void:
	position = _position

func _start_selection() -> void:
	visible = true

func _end_selection() -> void:
	visible = false
