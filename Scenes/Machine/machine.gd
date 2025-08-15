class_name Machine extends Node2D

@export var game_of_life: GameOfLife
@export var time_scale: float = 1.0

@export var time_scale_label: Label
@export var time_scale_slider: HSlider

@export var generation_label: Label
@export var energy_label: Label

@export var start_stop_button: Button
@export var clear_button: Button
@export var close_button: Button

func _ready() -> void:
	game_of_life.time_scale = time_scale

	time_scale_label.text = "Time Scale: " + str(time_scale)
	time_scale_slider.connect("value_changed", on_time_scale_change)
	start_stop_button.connect("pressed", on_click_start_stop_button)
	clear_button.connect("pressed", game_of_life.clear_grid)
	game_of_life.connect("generation_stepped", _on_generation_stepped)

func _on_generation_stepped(game_of_life_instance):
	generation_label.text = "Generation: " + str(game_of_life_instance.generation)
	var grid = game_of_life_instance.grid
	var previous_grid = game_of_life_instance.previous_grid
	var unchanged := true
	var empty := true
	var energy := 0

	if previous_grid.size() == grid.size():
		for y in range(grid.size()):
			for x in range(grid[y].size()):
				var current_state = grid[y][x].state
				var prev_state = previous_grid[y][x]
				if current_state != prev_state:
					unchanged = false
					energy += 1
				if current_state == Globals.CELL_STATE.ALIVE:
					empty = false
	else:
		unchanged = false
		empty = false

	energy_label.text = "Energy: " + str(energy)
	if unchanged or empty:
		game_of_life_instance.stop_simulation()
		start_stop_button.text = "Start"

func on_time_scale_change(value: float) -> void:
	time_scale = value
	game_of_life.set_time_scale(time_scale)
	time_scale_label.text = "Time Scale: " + str(time_scale)

func on_click_start_stop_button() -> void:
	if game_of_life.is_running:
		game_of_life.stop_simulation()
		start_stop_button.text = "Start"
	else:
		game_of_life.start_simulation()
		start_stop_button.text = "Stop"
