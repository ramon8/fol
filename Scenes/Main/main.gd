extends Node2D

@export var game_of_life: GameOfLife

@export var selector: Selector;

@export var start_stop_btn: Button
@export var clear_btn: Button
@export var step_btn: Button
@export var add_template: Button

@export var ghost_template: GhostTemplate

@export var template_container: VBoxContainer

var last_selection: Array = []
var template_card_scene: PackedScene = preload("res://Scenes/Main/TemplateCard/TemplateCard.tscn")
const TEMPLATE_LIST_PATH := "res://template_list.json"
var ghost_grid: Array = []
var ghost_alive_tex = preload("res://Assets/alive.png")

func _input(event):
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_SPACE:
			game_of_life.step()
		elif event.keycode == KEY_S:
			game_of_life.start_simulation()
		elif event.keycode == KEY_P:
			game_of_life.stop_simulation()
		elif event.keycode == KEY_C:
			game_of_life.clear_grid()

func _ready() -> void:
	game_of_life.connect("cell_clicked", _on_game_cell_clicked)
	game_of_life.connect("selection_started", _on_game_selection_started)
	game_of_life.connect("selection_changed", _on_game_selection_changed)
	game_of_life.connect("selection_ended", _on_game_selection_ended)

	start_stop_btn.pressed.connect(_on_start_stop_btn_click)
	clear_btn.pressed.connect(game_of_life.clear_grid)
	step_btn.pressed.connect(game_of_life.step)
	add_template.pressed.connect(_on_add_template_pressed)

	# load templates from disk and populate UI
	_load_templates_from_file()

func _on_start_stop_btn_click():
	if game_of_life.is_running:
		start_stop_btn.text = "Start"
		game_of_life.stop_simulation()
	else:
		start_stop_btn.text = "Stop"
		game_of_life.start_simulation()

func _on_game_cell_clicked(x, y):
	# If a ghost is active, apply the template at the clicked grid coords and remove the ghost
	if ghost_grid.size() > 0:
		_apply_template_at_coords(x, y, ghost_grid)
		ghost_template.clear()
		ghost_grid = []
		return

	selector._end_selection()
	# Toggle cell state on click (game_of_life now stores ints)
	var current = game_of_life.grid[y][x]
	if current == Globals.CELL_STATE.ALIVE:
		game_of_life.grid[y][x] = Globals.CELL_STATE.DEAD
	else:
		game_of_life.grid[y][x] = Globals.CELL_STATE.ALIVE
	# refresh texture
	if game_of_life.has_method("_update_texture"):
		game_of_life._update_texture()

func _apply_template_at_coords(start_x: int, start_y: int, template_grid: Array) -> void:
	# apply template cells to the game grid at given grid indices, clamped to bounds
	for ty in range(template_grid.size()):
		for tx in range(template_grid[ty].size()):
			var gx = start_x + tx
			var gy = start_y + ty
			if gx >= 0 and gx < game_of_life.grid_size and gy >= 0 and gy < game_of_life.grid_size:
				var state_val = template_grid[ty][tx]
				game_of_life.grid[gy][gx] = state_val
	# refresh texture
	if game_of_life.has_method("_update_texture"):
		game_of_life._update_texture()

func _on_game_selection_started(start_x, start_y, end_x, end_y):
	# show and position/resize selector; create temporary nodes with position for existing rect util
	selector._start_selection()
	var cs = game_of_life.cell_size
	var step = cs + game_of_life.gap
	var a = Node2D.new()
	a.position = Vector2(start_x * step, start_y * step)
	var b = Node2D.new()
	b.position = Vector2(end_x * step, end_y * step)
	_update_selector_rect(a, b)

func _on_game_selection_changed(start_x, start_y, end_x, end_y):
	var cs = game_of_life.cell_size
	var step = cs + game_of_life.gap
	var a = Node2D.new()
	a.position = Vector2(start_x * step, start_y * step)
	var b = Node2D.new()
	b.position = Vector2(end_x * step, end_y * step)
	_update_selector_rect(a, b)

func _on_game_selection_ended(start_x, start_y, end_x, end_y):
	# Compute selected rectangle indices directly from coordinates
	var x1 = min(start_x, end_x)
	var x2 = max(start_x, end_x)
	var y1 = min(start_y, end_y)
	var y2 = max(start_y, end_y)

	# clamp to grid bounds
	x1 = clamp(x1, 0, game_of_life.grid_size - 1)
	x2 = clamp(x2, 0, game_of_life.grid_size - 1)
	y1 = clamp(y1, 0, game_of_life.grid_size - 1)
	y2 = clamp(y2, 0, game_of_life.grid_size - 1)

	var sel: Array = []
	for y in range(y1, y2 + 1):
		var row: Array = []
		for x in range(x1, x2 + 1):
			row.append(game_of_life.grid[y][x])
		sel.append(row)

	# store selection and log to console for now
	last_selection = sel
	print("Selection ended. Selected array:", last_selection)

func _on_add_template_pressed() -> void:
	# If there is no selection, do nothing
	if last_selection.size() == 0:
		print("No selection to add as template.")
		return

	var card = template_card_scene.instantiate()
	# generate a name like template1, template2, ...
	var idx = template_container.get_child_count() + 1
	var template_name_str = "template%d" % idx

	# set exported variables on the card instance
	# GDScript instances expose exported vars directly
	card.template_name = template_name_str
	card.grid = last_selection

	# connect delete signal so main can remove the card by node reference
	card.delete_requested.connect(_on_template_delete_requested)
	card.use_request.connect(_on_template_use_requested)
	template_container.add_child(card)

	selector._end_selection()

	# persist templates

	_save_templates_to_file()

func _update_selector_rect(start_cell, end_cell):

	var cs = game_of_life.cell_size
	var gap = game_of_life.gap

	var a = start_cell.position
	var b = end_cell.position

	var top_left = Vector2(min(a.x, b.x), min(a.y, b.y))
	var bottom_right = Vector2(max(a.x, b.x), max(a.y, b.y))

	# Preserve original offset logic but use top_left / bottom_right so size is always positive.
	selector._set_position(top_left + Vector2(cs, cs))
	var size = (bottom_right + Vector2(cs, cs)*2 + Vector2(gap, gap)) - (top_left + Vector2(cs, cs) + Vector2(gap, gap)) + Vector2(gap, gap)

	# Clamp size to non-negative values to avoid negative sizes in edge cases.
	size.x = max(size.x, 0)
	size.y = max(size.y, 0)

	selector._set_size(size)

func _on_template_delete_requested(card) -> void:
	if card.get_parent() == template_container:
		template_container.remove_child(card)
		card.queue_free()
		print("Deleted template card")
		# persist removal
		_save_templates_to_file()
	else:
		print("Requested card is not in template_container")

func _on_template_use_requested(_template_name, grid) -> void:
	ghost_template.set_grid(grid)
	_update_ghost_position()

func _update_ghost_position() -> void:
	var cs = game_of_life.cell_size
	var gap = game_of_life.gap
	var step = cs + gap
	var mouse_global = get_global_mouse_position()
	var local = game_of_life.to_local(mouse_global)
	var gx = int(local.x / step)
	var gy = int(local.y / step)
	# clamp so ghost fits in grid
	var gw = ghost_template.grid.size()
	var gh = 0
	if gw > 0:
		gh = ghost_template.grid[0].size()
	else:
		return
	var max_x = game_of_life.grid_size - gh
	var max_y = game_of_life.grid_size - gw
	gx = clamp(gx, 0, max_x)
	gy = clamp(gy, 0, max_y)

	# place ghost_template so its top-left aligns with cell (no half-cell offset because preview uses top-left)
	ghost_template.position = Vector2(gx * step, gy * step)

func _process(_delta: float) -> void:
	if ghost_template.visible:
		_update_ghost_position()

func _load_templates_from_file() -> void:
	var path = TEMPLATE_LIST_PATH
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		print("No template list found at", path)
		return
	var data = file.get_as_text()
	file.close()
	if not data:
		return
	var arr = JSON.parse_string(data)
	if not arr:
		print("Failed to parse template list:")
		return
	if typeof(arr) != TYPE_ARRAY:
		print("Template list is not an array")
		return
	# clear current UI
	for child in template_container.get_children():
		child.queue_free()

	for item in arr:
		if typeof(item) == TYPE_DICTIONARY and item.has("name") and item.has("grid"):
			var card = template_card_scene.instantiate()
			card.template_name = item["name"]
			card.grid = item["grid"]
			card.delete_requested.connect(_on_template_delete_requested)
			card.use_request.connect(_on_template_use_requested)
			template_container.add_child(card)

func _save_templates_to_file() -> void:
	var out_arr = []
	for child in template_container.get_children():
		if child is TemplateCard:
			var obj = {
				"name": child.template_name,
				"grid": child.grid,
			}
			out_arr.append(obj)
	var json = JSON.stringify(out_arr)
	var path = TEMPLATE_LIST_PATH
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		print("Failed to open file for writing:", path)
		return
	file.store_string(json)
	file.close()
