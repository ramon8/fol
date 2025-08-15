@tool
class_name GameOfLife extends Node2D

signal generation_stepped(game_of_life)
signal cell_clicked(x, y)
signal selection_started(start_x, start_y, end_x, end_y)
signal selection_changed(start_x, start_y, end_x, end_y)
signal selection_ended(start_x, start_y, end_x, end_y)

@export var grid_size: int = 10
@export var cell_size: int = 8

@export var gap: int = 1 # gap in pixels between cells
@export var time_scale: float = 0.2 # seconds per step


var grid: Array = [] # will hold ints: Globals.CELL_STATE.DEAD or ALIVE
var timer: Timer
var is_running: bool = false
var generation: int = 0
var previous_grid: Array = []
var pressed_cell = null # will store Vector2(x,y) or null
var selection_active: bool = false
var selection_start = null # Vector2(x,y)
var selection_end = null # Vector2(x,y)

# Sprite used to render the whole grid as a single texture
var _grid_sprite: Sprite2D
# internal flag to trigger redraw

# No CellProxy: grid handled internally as integers


func _ready() -> void:
	_grid_sprite = Sprite2D.new()
	_grid_sprite.centered = false
	add_child(_grid_sprite)

	_create_grid()

	# enable input processing so we can convert clicks to grid coordinates
	set_process_input(true)
	timer = Timer.new()
	timer.wait_time = time_scale
	timer.one_shot = false
	timer.connect("timeout", step)
	add_child(timer)

func _create_grid():
	# build a lightweight proxy grid (no node instances per cell)
	grid.clear()
	for y in range(grid_size):
		var row: Array = []
		for x in range(grid_size):
			row.append(Globals.CELL_STATE.DEAD)
		grid.append(row)
	# initial full redraw
	print(grid)
	_update_texture()

## Click logic is intentionally emitted as a signal so other scenes (like Main) can handle it.
## The actual toggle behavior has been moved out of this node.

func _input(event) -> void:
	# handle mouse events against the grid texture
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var mouse_global = event.position
			var local = to_local(mouse_global)
			var cs = cell_size
			var step_size = cs + gap
			var gx = int(local.x / step_size)
			var gy = int(local.y / step_size)
			# clamp
			gx = clamp(gx, 0, grid_size - 1)
			gy = clamp(gy, 0, grid_size - 1)
			if event.pressed:
				pressed_cell = Vector2(gx, gy)
				selection_active = false
				selection_start = null
				selection_end = null
			else:
				# release
				if selection_active:
					emit_signal("selection_ended", int(selection_start.x), int(selection_start.y), int(selection_end.x), int(selection_end.y))
				else:
					if pressed_cell != null and int(pressed_cell.x) == gx and int(pressed_cell.y) == gy:
						emit_signal("cell_clicked", gx, gy)
				pressed_cell = null
				selection_active = false
				selection_start = null
				selection_end = null
	elif event is InputEventMouseMotion:
		# handle selection when dragging
		if pressed_cell != null:
			var mouse_global = event.position
			var local = to_local(mouse_global)
			var cs = cell_size
			var step_size = cs + gap
			var gx = int(local.x / step_size)
			var gy = int(local.y / step_size)
			gx = clamp(gx, 0, grid_size - 1)
			gy = clamp(gy, 0, grid_size - 1)
			var cell_coord = Vector2(gx, gy)
			if int(cell_coord.x) != int(pressed_cell.x) or int(cell_coord.y) != int(pressed_cell.y):
				if not selection_active:
					selection_active = true
					selection_start = pressed_cell
					selection_end = cell_coord
					emit_signal("selection_started", int(selection_start.x), int(selection_start.y), int(selection_end.x), int(selection_end.y))
				else:
					if int(cell_coord.x) != int(selection_end.x) or int(cell_coord.y) != int(selection_end.y):
						selection_end = cell_coord
						emit_signal("selection_changed", int(selection_start.x), int(selection_start.y), int(selection_end.x), int(selection_end.y))

func _get_alive_neighbors(x: int, y: int) -> int:
	var count = 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx = x + dx
			var ny = y + dy
			if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
				if grid[ny][nx] == Globals.CELL_STATE.ALIVE:
					count += 1
	return count

func step():
	# Store previous grid state
	previous_grid = []
	for y in range(grid_size):
		var row = []
		for x in range(grid_size):
			row.append(grid[y][x])
		previous_grid.append(row)

	var new_states = []
	for y in range(grid_size):
		var row = []
		for x in range(grid_size):
			var cell_val = grid[y][x]
			var alive_neighbors = _get_alive_neighbors(x, y)
			var new_state = cell_val
			if cell_val == Globals.CELL_STATE.ALIVE:
				if alive_neighbors < 2 or alive_neighbors > 3:
					new_state = Globals.CELL_STATE.DEAD
			else:
				if alive_neighbors == 3:
					new_state = Globals.CELL_STATE.ALIVE
			row.append(new_state)
		new_states.append(row)
	# Update cell states and mark for redraw
	for y in range(grid_size):
		for x in range(grid_size):
			grid[y][x] = new_states[y][x]
	_update_texture()
	generation += 1
	emit_signal("generation_stepped", self)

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
			grid[y][x] = Globals.CELL_STATE.DEAD
	generation = 0
	previous_grid = []

func set_grid_state(state_array: Array):
	# state_array should be grid_size x grid_size, with values of Globals.CELL_STATE
	for y in range(min(grid_size, state_array.size())):
		for x in range(min(grid_size, state_array[y].size())):
			grid[y][x] = state_array[y][x]
	_update_texture()

func _update_texture() -> void:
	# build an Image from the grid and assign to _grid_sprite
	var rows: int = grid_size
	var cols: int = grid_size
	var step_size: int = cell_size + gap
	var tex_w: int = cols * step_size - max(gap, 0)
	var tex_h: int = rows * step_size - max(gap, 0)
	if tex_w <= 0 or tex_h <= 0:
		_grid_sprite.texture = null
		return

	var img: Image = Image.create_empty(tex_w, tex_h, false, Image.FORMAT_RGBA8)
	# transparent bg by default
	img.fill(Color(0, 0, 0, 1))

	for y in range(rows):
		for x in range(cols):
			if grid[y][x] == Globals.CELL_STATE.ALIVE:
				var sx = x * step_size
				var sy = y * step_size
				for py in range(sy, sy + cell_size):
					if py < 0 or py >= tex_h:
						continue
					for px in range(sx, sx + cell_size):
						if px < 0 or px >= tex_w:
							continue
						# paint alive pixel; color can be customized later
						img.set_pixel(px, py, Color(1, 1, 1, 1))

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_grid_sprite.texture = tex
	_grid_sprite.texture_filter = TextureFilter.TEXTURE_FILTER_NEAREST
