class_name TemplateCard extends Control

signal use_request(template_name, grid)
signal delete_requested(card)

@export var label: RichTextLabel
@export var delete_btn: Button
@export var use_btn: Button

var template_name: String
var grid: Array

func _ready() -> void:
	label.text = template_name
	# connect buttons if assigned in the scene
	use_btn.pressed.connect(_on_use_button_pressed)
	delete_btn.pressed.connect(_on_delete_button_pressed)

func _on_use_button_pressed() -> void:
	emit_signal("use_request", template_name, grid)

func _on_delete_button_pressed() -> void:
	emit_signal("delete_requested", self)
