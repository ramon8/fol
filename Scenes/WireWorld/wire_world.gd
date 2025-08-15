class_name WireWorld extends Node2D

signal generation_stepped(wire_world)

@export var grid_size: int = 10
@export var wire_size: int = 16
@export var wire_scene: PackedScene = preload("res://Scenes/WireWorld/Wire/Wire.tscn")
@export var gap: int = 0 # gap in pixels between wires
@export var time_scale: float = 0.01 # seconds per step

var grid: Array = []
var timer: Timer
var is_running: bool = false
var generation: int = 0
var previous_grid: Array = []

func _ready() -> void:
	_create_grid()
	timer = Timer.new()
	timer.wait_time = time_scale
	timer.one_shot = false
	timer.connect("timeout", step)
	add_child(timer)

func _create_grid():
	grid.clear()
	for y in range(grid_size):
		var row = []
		for x in range(grid_size):
			var wire = wire_scene.instantiate()
			add_child(wire)
			var xpos = x * (wire_size + gap)
			var ypos = y * (wire_size + gap)
			wire.position = Vector2(xpos, ypos)
			wire.connect("wire_clicked", _on_wire_clicked)
			row.append(wire)
		grid.append(row)

func _on_wire_clicked(wire):
	# Cycle wire state on click: EMPTY -> CONDUCTOR -> HEAD -> TAIL -> EMPTY
	match wire.state:
		Globals.WIRE_STATE.EMPTY:
			wire.set_state(Globals.WIRE_STATE.CONDUCTOR)
		Globals.WIRE_STATE.CONDUCTOR:
			wire.set_state(Globals.WIRE_STATE.HEAD)
		Globals.WIRE_STATE.HEAD:
			wire.set_state(Globals.WIRE_STATE.TAIL)
		Globals.WIRE_STATE.TAIL:
			wire.set_state(Globals.WIRE_STATE.EMPTY)

func _get_neighbors(x: int, y: int) -> Array:
	var neighbors = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx = x + dx
			var ny = y + dy
			if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
				neighbors.append(grid[ny][nx])
	return neighbors

func step():
	# Store previous grid state
	previous_grid = []
	for y in range(grid_size):
		var row = []
		for x in range(grid_size):
			row.append(grid[y][x].state)
		previous_grid.append(row)

	var new_states = []
	for y in range(grid_size):
		var row = []
		for x in range(grid_size):
			var wire = grid[y][x]
			var new_state = wire.state
			match wire.state:
				Globals.WIRE_STATE.EMPTY:
					new_state = Globals.WIRE_STATE.EMPTY
				Globals.WIRE_STATE.HEAD:
					new_state = Globals.WIRE_STATE.TAIL
				Globals.WIRE_STATE.TAIL:
					new_state = Globals.WIRE_STATE.CONDUCTOR
				Globals.WIRE_STATE.CONDUCTOR:
					var neighbors = _get_neighbors(x, y)
					var head_count = 0
					for n in neighbors:
						if n.state == Globals.WIRE_STATE.HEAD:
							head_count += 1
					if head_count == 1 or head_count == 2:
						new_state = Globals.WIRE_STATE.HEAD
					else:
						new_state = Globals.WIRE_STATE.CONDUCTOR
			row.append(new_state)
		new_states.append(row)
	# Update wire states
	for y in range(grid_size):
		for x in range(grid_size):
			grid[y][x].set_state(new_states[y][x])
	generation += 1
	emit_signal("generation_stepped", self)

func _input(event):
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_SPACE:
			step()
		elif event.keycode == KEY_S:
			start_simulation()
		elif event.keycode == KEY_P:
			stop_simulation()
		elif event.keycode == KEY_C:
			clear_grid()

func start_simulation():
	if not is_running:
		timer.wait_time = time_scale
		timer.start()
		is_running = true
		generation = 0
		previous_grid = []

func stop_simulation():
	if is_running:
		timer.stop()
		is_running = false
		generation = 0
		previous_grid = []

func set_time_scale(new_time_scale: float):
	time_scale = new_time_scale
	timer.wait_time = time_scale

func clear_grid():
	for y in range(grid_size):
		for x in range(grid_size):
			grid[y][x].set_state(Globals.WIRE_STATE.EMPTY)
	generation = 0
	previous_grid = []

func set_grid_state(state_array: Array):
	# state_array should be grid_size x grid_size, with values of Globals.WIRE_STATE
	for y in range(min(grid_size, state_array.size())):
		for x in range(min(grid_size, state_array[y].size())):
			grid[y][x].set_state(state_array[y][x])
