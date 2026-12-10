extends Node2D
class_name Level

const COLS := 120
const ROWS := 20
const TILE_SIZE := 32
const WORLD_WIDTH := COLS * TILE_SIZE
const WORLD_HEIGHT := ROWS * TILE_SIZE

enum Tile {
	EMPTY = 0,
	GROUND = 1,
	SPIKES = 2,
	SPRING = 3,
	FLAG = 4,
	START = 5,
	CRUMBLE = 6,
	MOVER = 7,
	ICE = 8,
	SWITCH = 9,
	GATE = 10,
	COIN = 11,
	WALKER = 12,
	FLYER = 13,
}

const MAX_COINS := 3

# Design budget: every tile costs points from one budget per level, so teams
# must choose (two Flyers, or springs + Walkers?). Tune numbers here.
const BUDGET := 100
const TILE_COST := {
	Tile.SPIKES: 2,
	Tile.SPRING: 4,
	Tile.CRUMBLE: 2,
	Tile.MOVER: 6,
	Tile.ICE: 1,
	Tile.SWITCH: 4,
	Tile.GATE: 2,
	Tile.WALKER: 7,
	Tile.FLYER: 15,
}


static func cost_of(tile_type: int) -> int:
	return int(TILE_COST.get(tile_type, 0))


func budget_used() -> int:
	var total := 0
	for row in grid:
		for v in row:
			total += cost_of(int(v))
	return total


func emit_budget() -> void:
	budget_changed.emit(budget_used(), BUDGET)

enum LevelTheme {
	MEADOW = 0,
	ICE_CAVE = 1,
	FACTORY = 2,
}

const THEME_NAMES := ["Meadow", "Ice Cave", "Factory"]

signal coin_collected
signal max_coins_reached
signal budget_exceeded(tile_type: int, cost: int, left: int)
signal budget_changed(used: int, budget: int)

const PREMADE_MAP := [
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"........................................",
	"............................##..........",
	"............................##..........",
	"........##..................##..........",
	"..P.....##....^^^........^^^##......F...",
	"########################################",
	"########################################",
	"########################################",
]

# Palette (flat, high contrast for a projector)
const COL_BG := Color("#1d2b53")
const COL_GRID := Color("#29366f")
const COL_GRASS := Color("#7e9c3a")
const COL_DIRT := Color("#5a3d2b")
const COL_SPIKE := Color("#c2c3c7")
const COL_SPRING := Color("#ffa300")
const COL_SPRING_BASE := Color("#83769c")
const COL_FLAG_POLE := Color("#ffffff")
const COL_FLAG_CLOTH := Color("#00e436")
const COL_START := Color("#29adff")
const COL_CRUMBLE := Color("#ab5236")
const COL_CRUMBLE_TOP := Color("#ffccaa")
const COL_MOVER_BODY := Color("#5f574f")
const COL_MOVER_TOP := Color("#29adff")
const COL_ICE_BODY := Color("#5fa8d3")
const COL_ICE_TOP := Color("#cae9ff")
const COL_SWITCH_OFF := Color("#ffec27")
const COL_SWITCH_ON := Color("#00e436")
const COL_GATE_LOCKED := Color("#ff004d")
const COL_COIN := Color("#ffec27")
const COL_COIN_RIM := Color("#ffa300")
const COL_WALKER := Color("#ff004d")
const COL_FLYER := Color("#7e2553")
const COL_DEATH_DOT := Color(1.0, 0.0, 0.302, 0.8) # #ff004d at 80% alpha

var grid: Array = []
var start_cell := Vector2i(2, 16)
var death_dots: Array[Vector2] = []
var is_edit_mode := true
var selected_tile: int = Tile.GROUND
var hover_cell := Vector2i(-1, -1)
var current_theme: int = LevelTheme.MEADOW

# 4-step level design guide (Introduce / Develop / Twist / Conclude).
# The level is split into 4 zones of 30 tiles. Example levels bring their own
# captions; otherwise the generic ones are used.
const GUIDE_ZONE_TILES := 30
const GUIDE_COLORS := [Color("#00e436"), Color("#29adff"), Color("#ffa300"), Color("#ff77a8")]
var guide_on := false
var guide_captions: Array = []

# Pop animation for newly placed tiles: Vector2i -> float (remaining time)
var tile_pops: Dictionary = {}
const POP_DURATION := 0.14

# Spring squash animation: Vector2i -> float (remaining time)
var spring_squashes: Dictionary = {}
const SQUASH_DURATION := 0.22

var _undo_stack: Array = []
const MAX_UNDO := 30

var _physics_container: Node2D


func _ready() -> void:
	_physics_container = Node2D.new()
	_physics_container.name = "PhysicsBodies"
	add_child(_physics_container)
	load_premade_level()


func _process(delta: float) -> void:
	var needs_redraw := false

	if not tile_pops.is_empty():
		var finished_pops: Array[Vector2i] = []
		for cell in tile_pops.keys():
			tile_pops[cell] -= delta
			if tile_pops[cell] <= 0.0:
				finished_pops.append(cell)
		for cell in finished_pops:
			tile_pops.erase(cell)
		needs_redraw = true

	if not spring_squashes.is_empty():
		var finished_springs: Array[Vector2i] = []
		for cell in spring_squashes.keys():
			spring_squashes[cell] -= delta
			if spring_squashes[cell] <= 0.0:
				finished_springs.append(cell)
		for cell in finished_springs:
			spring_squashes.erase(cell)
		needs_redraw = true

	if needs_redraw:
		queue_redraw()


func load_premade_level() -> void:
	grid.clear()
	for y in range(ROWS):
		var row: Array[int] = []
		var line: String = PREMADE_MAP[y]
		for x in range(COLS):
			var ch := line[x] if x < line.length() else "."
			match ch:
				"#":
					row.append(Tile.GROUND)
				"^":
					row.append(Tile.SPIKES)
				"P":
					row.append(Tile.START)
					start_cell = Vector2i(x, y)
				_:
					row.append(Tile.EMPTY)
		grid.append(row)

	# Easier start: the wall at the end of screen 1 is only 2 tiles tall
	# (it was 5, higher than the default 3-tile jump).
	for y in range(12, 15):
		for x in range(28, 30):
			grid[y][x] = Tile.EMPTY

	# Build out Screen 2 (x: 40..79) & Screen 3 (x: 80..119) for a 3-screen showcase
	for x in range(40, 56):
		grid[17][x] = Tile.GROUND
		grid[18][x] = Tile.GROUND
		grid[19][x] = Tile.GROUND
	grid[16][45] = Tile.SPRING
	grid[12][50] = Tile.CRUMBLE
	grid[12][51] = Tile.CRUMBLE
	grid[10][50] = Tile.COIN
	# Movers level with the landing platform, 2 tiles above the ground (was 4).
	grid[15][56] = Tile.MOVER
	grid[15][62] = Tile.MOVER
	for x in range(68, 82):
		grid[15][x] = Tile.GROUND
		grid[16][x] = Tile.GROUND
	grid[14][73] = Tile.WALKER
	grid[10][75] = Tile.FLYER
	grid[12][78] = Tile.COIN

	# Screen 3: Ice + Switch + Gate + Flag
	for x in range(84, 102):
		grid[16][x] = Tile.ICE
	grid[15][92] = Tile.SWITCH
	grid[15][98] = Tile.WALKER
	for x in range(104, 120):
		grid[16][x] = Tile.GROUND
		grid[17][x] = Tile.GROUND
		grid[18][x] = Tile.GROUND
		grid[19][x] = Tile.GROUND
	grid[15][109] = Tile.GATE
	grid[14][109] = Tile.GATE
	grid[13][109] = Tile.GROUND
	grid[12][109] = Tile.GROUND
	grid[13][106] = Tile.COIN
	grid[15][115] = Tile.FLAG
	queue_redraw()
	emit_budget()


# A blank canvas for building: flat floor, Start on the left, Flag on the
# right. Uses none of the design budget.
func load_empty_level() -> void:
	grid.clear()
	for y in range(ROWS):
		var row: Array[int] = []
		for x in range(COLS):
			row.append(Tile.GROUND if y >= 17 else Tile.EMPTY)
		grid.append(row)
	start_cell = Vector2i(3, 16)
	grid[16][3] = Tile.START
	grid[16][COLS - 5] = Tile.FLAG
	guide_captions = []
	death_dots.clear()
	tile_pops.clear()
	spring_squashes.clear()
	queue_redraw()
	emit_budget()


func set_theme(theme_idx: int) -> void:
	current_theme = posmod(theme_idx, THEME_NAMES.size())
	queue_redraw()


func serialize_to_dict(jump_tiles: float) -> Dictionary:
	return {
		"version": 1,
		"theme": current_theme,
		"jump_tiles": jump_tiles,
		"start": [start_cell.x, start_cell.y],
		"grid": grid.duplicate(true),
	}


func load_from_dict(data: Dictionary) -> float:
	current_theme = clampi(int(data.get("theme", LevelTheme.MEADOW)), 0, THEME_NAMES.size() - 1)
	if data.get("captions", null) is Array and data["captions"].size() == 4:
		guide_captions = data["captions"]
		guide_on = true
	else:
		guide_captions = []
	if data.has("grid") and data["grid"] is Array:
		var loaded_grid: Array = data["grid"]
		if loaded_grid.size() == ROWS:
			grid.clear()
			for y in range(ROWS):
				var row: Array[int] = []
				var src_row: Array = loaded_grid[y]
				for x in range(COLS):
					var val := int(src_row[x]) if x < src_row.size() else Tile.EMPTY
					if val == Tile.START:
						start_cell = Vector2i(x, y)
					row.append(val)
				grid.append(row)
	if data.has("start") and data["start"] is Array and data["start"].size() >= 2:
		start_cell = Vector2i(int(data["start"][0]), int(data["start"][1]))
	death_dots.clear()
	tile_pops.clear()
	spring_squashes.clear()
	queue_redraw()
	emit_budget()
	return float(data.get("jump_tiles", 3.0))


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < COLS and cell.y >= 0 and cell.y < ROWS


func screen_to_cell(local_pos: Vector2) -> Vector2i:
	return Vector2i(floori(local_pos.x / TILE_SIZE), floori(local_pos.y / TILE_SIZE))


func get_start_world_pos() -> Vector2:
	# Center horizontally in cell, feet near bottom of cell
	return Vector2(start_cell.x * TILE_SIZE + TILE_SIZE * 0.5, start_cell.y * TILE_SIZE + TILE_SIZE * 0.5)


func get_flag_world_pos() -> Vector2:
	for y in range(ROWS):
		for x in range(COLS):
			if grid[y][x] == Tile.FLAG:
				return Vector2(x * TILE_SIZE + TILE_SIZE * 0.5, y * TILE_SIZE + TILE_SIZE * 0.5)
	return Vector2(-1.0, -1.0)


func set_hover_cell(cell: Vector2i) -> void:
	if hover_cell != cell:
		hover_cell = cell
		if is_edit_mode:
			queue_redraw()


func push_undo() -> void:
	_undo_stack.append(grid.duplicate(true))
	if _undo_stack.size() > MAX_UNDO:
		_undo_stack.pop_front()


func undo() -> bool:
	if _undo_stack.is_empty():
		return false
	grid = _undo_stack.pop_back()
	tile_pops.clear()
	queue_redraw()
	emit_budget()
	return true


func count_coins() -> int:
	var c := 0
	for y in range(ROWS):
		for x in range(COLS):
			if grid[y][x] == Tile.COIN:
				c += 1
	return c


func place_tile(cell: Vector2i, tile_type: int) -> void:
	if not in_bounds(cell):
		return
	if grid[cell.y][cell.x] == Tile.START:
		return
	if grid[cell.y][cell.x] == tile_type:
		return

	if tile_type == Tile.COIN and count_coins() >= MAX_COINS:
		max_coins_reached.emit()
		return

	var extra := cost_of(tile_type) - cost_of(grid[cell.y][cell.x])
	if extra > 0:
		var left := BUDGET - budget_used()
		if extra > left:
			budget_exceeded.emit(tile_type, cost_of(tile_type), left)
			return

	# Only one flag may exist at a time
	if tile_type == Tile.FLAG:
		for y in range(ROWS):
			for x in range(COLS):
				if grid[y][x] == Tile.FLAG:
					grid[y][x] = Tile.EMPTY

	grid[cell.y][cell.x] = tile_type
	if tile_type != Tile.EMPTY:
		tile_pops[cell] = POP_DURATION
	else:
		tile_pops.erase(cell)
	queue_redraw()
	emit_budget()


func erase_tile(cell: Vector2i) -> void:
	place_tile(cell, Tile.EMPTY)


func add_death_dot(local_pos: Vector2) -> void:
	death_dots.append(local_pos)
	queue_redraw()


func clear_death_dots() -> void:
	death_dots.clear()
	queue_redraw()


func trigger_spring_squash(cell: Vector2i) -> void:
	spring_squashes[cell] = SQUASH_DURATION
	queue_redraw()


func set_edit_mode(edit: bool) -> void:
	is_edit_mode = edit
	if edit:
		clear_physics_bodies()
	else:
		build_physics_bodies()
	queue_redraw()


func clear_physics_bodies() -> void:
	for child in _physics_container.get_children():
		child.queue_free()


func build_physics_bodies() -> void:
	clear_physics_bodies()

	var ground_body := StaticBody2D.new()
	ground_body.name = "GroundBody"
	_physics_container.add_child(ground_body)

	var ice_body := StaticBody2D.new()
	ice_body.name = "IceBody"
	ice_body.add_to_group("ice")
	_physics_container.add_child(ice_body)

	var ground_shape := RectangleShape2D.new()
	ground_shape.size = Vector2(TILE_SIZE, TILE_SIZE)

	var spike_shape := RectangleShape2D.new()
	spike_shape.size = Vector2(26.0, 16.0)

	var spring_shape := RectangleShape2D.new()
	spring_shape.size = Vector2(28.0, 16.0)

	var flag_shape := RectangleShape2D.new()
	flag_shape.size = Vector2(22.0, 30.0)

	for y in range(ROWS):
		for x in range(COLS):
			var tile: int = grid[y][x]
			var cell_origin := Vector2(x * TILE_SIZE, y * TILE_SIZE)
			match tile:
				Tile.GROUND:
					var col := CollisionShape2D.new()
					col.shape = ground_shape
					col.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					ground_body.add_child(col)
				Tile.SPIKES:
					var area := Area2D.new()
					area.name = "Spike_%d_%d" % [x, y]
					area.add_to_group("hazard")
					area.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE - 8.0)
					var col := CollisionShape2D.new()
					col.shape = spike_shape
					area.add_child(col)
					_physics_container.add_child(area)
				Tile.SPRING:
					var area := Area2D.new()
					area.name = "Spring_%d_%d" % [x, y]
					area.add_to_group("spring")
					area.set_meta("cell", Vector2i(x, y))
					area.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE - 8.0)
					var col := CollisionShape2D.new()
					col.shape = spring_shape
					area.add_child(col)
					_physics_container.add_child(area)
				Tile.FLAG:
					var area := Area2D.new()
					area.name = "Flag"
					area.add_to_group("goal")
					area.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					var col := CollisionShape2D.new()
					col.shape = flag_shape
					area.add_child(col)
					if Engine.get_meta("lr_fx", true):
						area.add_child(FlagGlow.new())
					_physics_container.add_child(area)
				Tile.CRUMBLE:
					var crumble := CrumblePlatform.new()
					crumble.name = "Crumble_%d_%d" % [x, y]
					crumble.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					_physics_container.add_child(crumble)
				Tile.MOVER:
					var mover := MovingPlatform.new()
					mover.name = "Mover_%d_%d" % [x, y]
					mover.move_dir = -1.0 if x + 4 >= COLS else 1.0
					mover.position = cell_origin + Vector2(TILE_SIZE * 0.5, 9.0)
					_physics_container.add_child(mover)
				Tile.ICE:
					var col := CollisionShape2D.new()
					col.shape = ground_shape
					col.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					ice_body.add_child(col)
				Tile.SWITCH:
					var sw := SwitchTile.new()
					sw.name = "Switch_%d_%d" % [x, y]
					sw.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					_physics_container.add_child(sw)
				Tile.GATE:
					var gate := GateTile.new()
					gate.name = "Gate_%d_%d" % [x, y]
					gate.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					_physics_container.add_child(gate)
				Tile.COIN:
					var coin := CoinTile.new()
					coin.name = "Coin_%d_%d" % [x, y]
					coin.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					coin.collected.connect(func(): coin_collected.emit())
					_physics_container.add_child(coin)
				Tile.WALKER:
					var walker := WalkerEnemy.new()
					walker.name = "Walker_%d_%d" % [x, y]
					walker.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					_physics_container.add_child(walker)
				Tile.FLYER:
					var flyer := FlyerEnemy.new()
					flyer.name = "Flyer_%d_%d" % [x, y]
					flyer.position = cell_origin + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
					_physics_container.add_child(flyer)


func _get_theme_bg() -> Color:
	match current_theme:
		LevelTheme.ICE_CAVE:
			return Color("#102538")
		LevelTheme.FACTORY:
			return Color("#221c28")
		_:
			return COL_BG


func _get_theme_grid() -> Color:
	match current_theme:
		LevelTheme.ICE_CAVE:
			return Color("#1e4363")
		LevelTheme.FACTORY:
			return Color("#3d3047")
		_:
			return COL_GRID


func _get_theme_ground_colors() -> Array[Color]:
	match current_theme:
		LevelTheme.ICE_CAVE:
			return [Color("#2f4f6f"), Color("#cae9ff")]
		LevelTheme.FACTORY:
			return [Color("#43434f"), Color("#ffa300")]
		_:
			return [COL_DIRT, COL_GRASS]


func _draw() -> void:
	# Background
	draw_rect(Rect2(0, 0, COLS * TILE_SIZE, ROWS * TILE_SIZE), _get_theme_bg())

	# Grid lines in Edit mode only
	if is_edit_mode:
		var g_col := _get_theme_grid()
		for x in range(COLS + 1):
			var px := float(x * TILE_SIZE)
			var line_col := Color(1.0, 1.0, 1.0, 0.25) if (x > 0 and x < COLS and x % 40 == 0) else g_col
			var line_w := 2.0 if (x > 0 and x < COLS and x % 40 == 0) else 1.0
			draw_line(Vector2(px, 0), Vector2(px, ROWS * TILE_SIZE), line_col, line_w)
		for y in range(ROWS + 1):
			var py := float(y * TILE_SIZE)
			draw_line(Vector2(0, py), Vector2(COLS * TILE_SIZE, py), g_col, 1.0)

	if guide_on:
		_draw_guide_zones()

	# Placed tiles
	for y in range(ROWS):
		for x in range(COLS):
			var tile: int = grid[y][x]
			if tile == Tile.EMPTY:
				continue
			if not is_edit_mode and (tile == Tile.CRUMBLE or tile == Tile.MOVER or tile == Tile.SWITCH or tile == Tile.GATE or tile == Tile.COIN or tile == Tile.WALKER or tile == Tile.FLYER):
				continue
			var cell := Vector2i(x, y)
			var scale := 1.0
			if tile_pops.has(cell):
				var t: float = tile_pops[cell] / POP_DURATION
				scale = 1.0 + 0.35 * sin(t * PI)
			var squash := 0.0
			if spring_squashes.has(cell):
				var s: float = spring_squashes[cell] / SQUASH_DURATION
				squash = sin(s * PI)
			_draw_tile(cell, tile, 1.0, scale, squash)

	# Ghost preview in Edit mode
	if is_edit_mode and in_bounds(hover_cell):
		if grid[hover_cell.y][hover_cell.x] == Tile.START:
			var rect := Rect2(hover_cell.x * TILE_SIZE, hover_cell.y * TILE_SIZE, TILE_SIZE, TILE_SIZE)
			draw_rect(rect, Color(1.0, 0.2, 0.2, 0.25))
		else:
			_draw_tile(hover_cell, selected_tile, 0.42, 1.0, 0.0)
			var rect := Rect2(hover_cell.x * TILE_SIZE, hover_cell.y * TILE_SIZE, TILE_SIZE, TILE_SIZE)
			draw_rect(rect, Color(1, 1, 1, 0.55), false, 2.0)

	# Death dots (always visible, persist across modes)
	for dot_pos in death_dots:
		draw_circle(dot_pos, 7.0, COL_DEATH_DOT)
		draw_arc(dot_pos, 7.0, 0.0, TAU, 16, Color(1.0, 0.85, 0.85, 0.6), 1.5)

	if guide_on:
		_draw_guide_labels()


func get_guide_captions() -> Array:
	if guide_captions.size() == 4:
		return guide_captions
	return preload("res://scripts/lessons.gd").GENERIC_CAPTIONS


func _draw_guide_zones() -> void:
	var zone_w := float(GUIDE_ZONE_TILES * TILE_SIZE)
	var h := float(ROWS * TILE_SIZE)
	for i in 4:
		var col: Color = GUIDE_COLORS[i]
		draw_rect(Rect2(i * zone_w, 0, zone_w, h), Color(col, 0.07))
		if i > 0:
			draw_dashed_line(Vector2(i * zone_w, 0), Vector2(i * zone_w, h), Color(col, 0.6), 3.0, 12.0)


func _draw_guide_labels() -> void:
	var font := ThemeDB.fallback_font
	var zone_w := float(GUIDE_ZONE_TILES * TILE_SIZE)
	var caps := get_guide_captions()
	for i in 4:
		var col: Color = GUIDE_COLORS[i]
		var x0 := i * zone_w + 16.0
		draw_string_outline(font, Vector2(x0, 84), str(caps[i]["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 8, Color(0, 0, 0, 0.7))
		draw_string(font, Vector2(x0, 84), str(caps[i]["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, col)
		if is_edit_mode:
			draw_multiline_string_outline(font, Vector2(x0, 114), str(caps[i]["text"]), HORIZONTAL_ALIGNMENT_LEFT, zone_w - 40.0, 20, -1, 6, Color(0, 0, 0, 0.7))
			draw_multiline_string(font, Vector2(x0, 114), str(caps[i]["text"]), HORIZONTAL_ALIGNMENT_LEFT, zone_w - 40.0, 20, -1, Color(1, 1, 1, 0.9))


func _draw_tile(cell: Vector2i, tile: int, alpha: float, scale: float, squash: float) -> void:
	var center := Vector2(cell.x * TILE_SIZE + TILE_SIZE * 0.5, cell.y * TILE_SIZE + TILE_SIZE * 0.5)
	var half := TILE_SIZE * 0.5 * scale
	var origin := center - Vector2(half, half)
	var size := TILE_SIZE * scale

	match tile:
		Tile.GROUND:
			var g_cols := _get_theme_ground_colors()
			var dirt_col := Color(g_cols[0], alpha)
			var grass_col := Color(g_cols[1], alpha)
			draw_rect(Rect2(origin.x, origin.y, size, size), dirt_col)
			draw_rect(Rect2(origin.x, origin.y, size, size * 0.24), grass_col)
		Tile.SPIKES:
			var spike_col := Color(COL_SPIKE, alpha)
			var base_y := origin.y + size
			var top_y := origin.y + size * 0.42
			var w_half := size * 0.25
			for i in range(2):
				var cx := origin.x + size * (0.25 + 0.5 * i)
				var pts := PackedVector2Array([
					Vector2(cx - w_half, base_y),
					Vector2(cx, top_y),
					Vector2(cx + w_half, base_y),
				])
				draw_colored_polygon(pts, spike_col)
		Tile.SPRING:
			var base_y := origin.y + size
			var compress := squash * (size * 0.28)
			var pad_top := origin.y + size * 0.45 + compress
			var pad_h := size * 0.22
			# Coiled stem
			draw_rect(
				Rect2(origin.x + size * 0.32, pad_top + pad_h, size * 0.36, base_y - (pad_top + pad_h)),
				Color(COL_SPRING_BASE, alpha)
			)
			# Orange bounce pad
			draw_rect(
				Rect2(origin.x + size * 0.08, pad_top, size * 0.84, pad_h),
				Color(COL_SPRING, alpha)
			)
		Tile.FLAG:
			var pole_col := Color(COL_FLAG_POLE, alpha)
			var flag_col := Color(COL_FLAG_CLOTH, alpha)
			draw_rect(Rect2(origin.x + size * 0.22, origin.y + size * 0.1, size * 0.1, size * 0.9), pole_col)
			var pts := PackedVector2Array([
				Vector2(origin.x + size * 0.32, origin.y + size * 0.12),
				Vector2(origin.x + size * 0.92, origin.y + size * 0.30),
				Vector2(origin.x + size * 0.32, origin.y + size * 0.50),
			])
			draw_colored_polygon(pts, flag_col)
		Tile.START:
			var start_col := Color(COL_START, alpha * (0.85 if is_edit_mode else 0.35))
			draw_rect(Rect2(origin.x + 3, origin.y + size - 6, size - 6, 6), start_col)
			if is_edit_mode:
				draw_rect(Rect2(origin.x + 4, origin.y + 4, size - 8, size - 8), start_col, false, 2.0)
				# Show character preview on Start in Edit mode
				var p_col := Color("#ff77a8", alpha)
				draw_rect(Rect2(origin.x + 6, origin.y + 4, size - 12, size - 10), p_col)
				draw_rect(Rect2(origin.x + size * 0.52, origin.y + 9, 4, 5), Color(1, 1, 1, alpha))
				draw_rect(Rect2(origin.x + size * 0.68, origin.y + 9, 4, 5), Color(1, 1, 1, alpha))
		Tile.CRUMBLE:
			var body_col := Color(COL_CRUMBLE, alpha)
			var top_col := Color(COL_CRUMBLE_TOP, alpha)
			var crack_col := Color(COL_DIRT, alpha)
			draw_rect(Rect2(origin.x, origin.y, size, size), body_col)
			draw_rect(Rect2(origin.x, origin.y, size, size * 0.20), top_col)
			var pts := PackedVector2Array([
				Vector2(origin.x + size * 0.25, origin.y + size * 0.25),
				Vector2(origin.x + size * 0.52, origin.y + size * 0.52),
				Vector2(origin.x + size * 0.38, origin.y + size * 0.72),
				Vector2(origin.x + size * 0.70, origin.y + size * 0.92),
			])
			draw_polyline(pts, crack_col, 2.0)
		Tile.MOVER:
			var body_col := Color(COL_MOVER_BODY, alpha)
			var top_col := Color(COL_MOVER_TOP, alpha)
			var plat_h := size * 0.56
			draw_rect(Rect2(origin.x - size, origin.y, size * 3.0, plat_h), body_col)
			draw_rect(Rect2(origin.x - size, origin.y, size * 3.0, plat_h * 0.32), top_col)
			if is_edit_mode:
				var dir := -1.0 if cell.x + 4 >= COLS else 1.0
				var track_y := origin.y + plat_h * 0.5
				var end_x := center.x + dir * (TILE_SIZE * 3.0)
				draw_dashed_line(Vector2(center.x, track_y), Vector2(end_x, track_y), Color(COL_MOVER_TOP, 0.45 * alpha), 2.0, 5.0)
				draw_circle(Vector2(end_x, track_y), 3.0, Color(COL_MOVER_TOP, 0.55 * alpha))
		Tile.ICE:
			draw_rect(Rect2(origin.x, origin.y, size, size), Color(COL_ICE_BODY, alpha))
			draw_rect(Rect2(origin.x, origin.y, size, size * 0.24), Color(COL_ICE_TOP, alpha))
			var shine_col := Color(1.0, 1.0, 1.0, 0.55 * alpha)
			draw_line(
				Vector2(origin.x + size * 0.22, origin.y + size * 0.78),
				Vector2(origin.x + size * 0.48, origin.y + size * 0.40),
				shine_col,
				2.0
			)
			draw_line(
				Vector2(origin.x + size * 0.54, origin.y + size * 0.80),
				Vector2(origin.x + size * 0.74, origin.y + size * 0.50),
				shine_col,
				2.0
			)
		Tile.SWITCH:
			draw_rect(Rect2(origin.x + size * 0.12, origin.y + size * 0.78, size * 0.76, size * 0.22), Color(COL_MOVER_BODY, alpha))
			draw_rect(Rect2(origin.x + size * 0.18, origin.y + size * 0.56, size * 0.64, size * 0.22), Color(COL_SWITCH_OFF, alpha))
		Tile.GATE:
			var bar_col := Color(COL_MOVER_BODY, alpha)
			var lock_col := Color(COL_GATE_LOCKED, alpha)
			draw_rect(Rect2(origin.x + size * 0.12, origin.y, size * 0.18, size), bar_col)
			draw_rect(Rect2(origin.x + size * 0.41, origin.y, size * 0.18, size), bar_col)
			draw_rect(Rect2(origin.x + size * 0.70, origin.y, size * 0.18, size), bar_col)
			draw_rect(Rect2(origin.x + size * 0.06, origin.y + size * 0.36, size * 0.88, size * 0.28), lock_col)
		Tile.COIN:
			draw_circle(center, size * 0.34, Color(COL_COIN, alpha))
			draw_arc(center, size * 0.22, 0.0, TAU, 16, Color(COL_COIN_RIM, alpha), 2.0)
		Tile.WALKER:
			var w_col := Color(COL_WALKER, alpha)
			draw_rect(Rect2(origin.x + size * 0.12, origin.y + size * 0.25, size * 0.76, size * 0.75), w_col)
			draw_rect(Rect2(origin.x + size * 0.25, origin.y + size * 0.40, size * 0.16, size * 0.18), Color(1, 1, 1, alpha))
			draw_rect(Rect2(origin.x + size * 0.59, origin.y + size * 0.40, size * 0.16, size * 0.18), Color(1, 1, 1, alpha))
		Tile.FLYER:
			FlyerEnemy.draw_flyer(self, center, size / TILE_SIZE, 0.0, alpha)
			if is_edit_mode:
				draw_dashed_line(center + Vector2(0, -48), center + Vector2(0, 48), Color(COL_FLYER, 0.55 * alpha), 2.0, 5.0)


class CrumblePlatform extends StaticBody2D:
	enum State { SOLID, SHAKING, GONE }
	const SHAKE_TIME := 0.45
	const RESPAWN_TIME := 2.5

	var _state := State.SOLID
	var _timer := 0.0
	var _col: CollisionShape2D

	func _ready() -> void:
		var shape := RectangleShape2D.new()
		shape.size = Vector2(TILE_SIZE, TILE_SIZE)
		_col = CollisionShape2D.new()
		_col.shape = shape
		add_child(_col)

		var trigger := Area2D.new()
		trigger.position = Vector2(0, -TILE_SIZE * 0.5 - 3.0)
		var t_col := CollisionShape2D.new()
		var t_shape := RectangleShape2D.new()
		t_shape.size = Vector2(TILE_SIZE - 4.0, 6.0)
		t_col.shape = t_shape
		trigger.add_child(t_col)
		trigger.body_entered.connect(_on_body_entered)
		add_child(trigger)

	func _on_body_entered(body: Node) -> void:
		if _state == State.SOLID and body.is_in_group("player"):
			_state = State.SHAKING
			_timer = SHAKE_TIME
			queue_redraw()
			get_tree().call_group("juice", "event", "crack", global_position, 1.0)

	func _process(delta: float) -> void:
		match _state:
			State.SHAKING:
				_timer -= delta
				queue_redraw()
				if _timer <= 0.0:
					_state = State.GONE
					_timer = RESPAWN_TIME
					_col.set_deferred("disabled", true)
					queue_redraw()
					get_tree().call_group("juice", "event", "crumble", global_position, 1.0)
			State.GONE:
				_timer -= delta
				if _timer <= 0.0:
					_state = State.SOLID
					_col.set_deferred("disabled", false)
					queue_redraw()

	func _draw() -> void:
		var half := TILE_SIZE * 0.5
		if _state == State.GONE:
			draw_rect(Rect2(-half + 2, -half + 2, TILE_SIZE - 4, TILE_SIZE - 4), Color(1.0, 0.8, 0.67, 0.28), false, 1.5)
			return
		var jitter := Vector2.ZERO
		if _state == State.SHAKING:
			jitter = Vector2(randf_range(-2.5, 2.5), randf_range(-1.5, 1.5))
		var ox := -half + jitter.x
		var oy := -half + jitter.y
		draw_rect(Rect2(ox, oy, TILE_SIZE, TILE_SIZE), COL_CRUMBLE)
		draw_rect(Rect2(ox, oy, TILE_SIZE, TILE_SIZE * 0.20), COL_CRUMBLE_TOP)
		var pts := PackedVector2Array([
			Vector2(ox + TILE_SIZE * 0.25, oy + TILE_SIZE * 0.25),
			Vector2(ox + TILE_SIZE * 0.52, oy + TILE_SIZE * 0.52),
			Vector2(ox + TILE_SIZE * 0.38, oy + TILE_SIZE * 0.72),
			Vector2(ox + TILE_SIZE * 0.70, oy + TILE_SIZE * 0.92),
		])
		draw_polyline(pts, COL_DIRT, 2.0)


class MovingPlatform extends AnimatableBody2D:
	const RANGE_PX := 96.0 # 3 tiles
	const WIDTH := TILE_SIZE * 3.0 # 3 tiles wide (was 1, narrower than the player)
	const SPEED := 2.2

	var move_dir := 1.0
	var _start_pos := Vector2.ZERO
	var _time := 0.0

	func _ready() -> void:
		sync_to_physics = true
		_start_pos = position
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(WIDTH, 18.0)
		col.shape = shape
		add_child(col)

	func _physics_process(delta: float) -> void:
		_time += delta
		var t := 0.5 - 0.5 * cos(_time * SPEED)
		position.x = _start_pos.x + move_dir * RANGE_PX * t

	func _draw() -> void:
		var half_w := WIDTH * 0.5
		var half_h := 9.0
		draw_rect(Rect2(-half_w, -half_h, WIDTH, 18.0), COL_MOVER_BODY)
		draw_rect(Rect2(-half_w, -half_h, WIDTH, 6.0), COL_MOVER_TOP)
		for bx in [-TILE_SIZE, 0.0, TILE_SIZE]:
			draw_circle(Vector2(bx, 2.0), 2.0, COL_MOVER_TOP)


class SwitchTile extends Area2D:
	var _pressed := false

	func _ready() -> void:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(TILE_SIZE - 6.0, 14.0)
		col.shape = shape
		col.position = Vector2(0.0, TILE_SIZE * 0.5 - 7.0)
		add_child(col)
		body_entered.connect(_on_body_entered)

	func _on_body_entered(body: Node) -> void:
		if not _pressed and body.is_in_group("player"):
			_pressed = true
			queue_redraw()
			get_tree().call_group("gates", "unlock")
			get_tree().call_group("juice", "event", "switch", global_position, 1.0)
			for g in get_tree().get_nodes_in_group("gates"):
				get_tree().call_group("juice", "event", "gate", g.global_position, 1.0)

	func _draw() -> void:
		var half := TILE_SIZE * 0.5
		draw_rect(Rect2(-half + 4.0, half - 7.0, TILE_SIZE - 8.0, 7.0), COL_MOVER_BODY)
		if _pressed:
			draw_rect(Rect2(-half + 6.0, half - 11.0, TILE_SIZE - 12.0, 4.0), COL_SWITCH_ON)
		else:
			draw_rect(Rect2(-half + 6.0, half - 15.0, TILE_SIZE - 12.0, 8.0), COL_SWITCH_OFF)


class GateTile extends StaticBody2D:
	var _is_open := false
	var _col: CollisionShape2D

	func _ready() -> void:
		add_to_group("gates")
		_col = CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(TILE_SIZE, TILE_SIZE)
		_col.shape = shape
		add_child(_col)

	func unlock() -> void:
		if _is_open:
			return
		_is_open = true
		_col.set_deferred("disabled", true)
		queue_redraw()

	func _draw() -> void:
		var half := TILE_SIZE * 0.5
		if _is_open:
			draw_rect(Rect2(-half + 2, -half + 2, TILE_SIZE - 4, TILE_SIZE - 4), Color(0.0, 0.894, 0.212, 0.25), false, 1.5)
			return
		draw_rect(Rect2(-half + TILE_SIZE * 0.12, -half, TILE_SIZE * 0.18, TILE_SIZE), COL_MOVER_BODY)
		draw_rect(Rect2(-half + TILE_SIZE * 0.41, -half, TILE_SIZE * 0.18, TILE_SIZE), COL_MOVER_BODY)
		draw_rect(Rect2(-half + TILE_SIZE * 0.70, -half, TILE_SIZE * 0.18, TILE_SIZE), COL_MOVER_BODY)
		draw_rect(Rect2(-half + TILE_SIZE * 0.06, -half + TILE_SIZE * 0.36, TILE_SIZE * 0.88, TILE_SIZE * 0.28), COL_GATE_LOCKED)


class CoinTile extends Area2D:
	signal collected

	var _collected := false
	var _time := 0.0

	func _ready() -> void:
		var col := CollisionShape2D.new()
		var shape := CircleShape2D.new()
		shape.radius = 11.0
		col.shape = shape
		add_child(col)
		body_entered.connect(_on_body_entered)

	func _process(delta: float) -> void:
		if not _collected:
			_time += delta
			queue_redraw()

	func _on_body_entered(body: Node) -> void:
		if not _collected and body.is_in_group("player"):
			_collected = true
			visible = false
			set_deferred("monitoring", false)
			collected.emit()
			get_tree().call_group("juice", "event", "coin", global_position, 1.0)

	func _draw() -> void:
		if _collected:
			return
		var bob := sin(_time * 4.5) * 2.5
		var pulse := 0.5 + 0.5 * sin(_time * 3.0)
		var fx: bool = Engine.get_meta("lr_fx", true)
		if fx:
			draw_circle(Vector2(0.0, bob), 17.0 + pulse * 3.0, Color(COL_COIN, 0.10 + pulse * 0.08))
			draw_circle(Vector2(0.0, bob), 13.5, Color(COL_COIN, 0.22))
		draw_circle(Vector2(0.0, bob), 11.0, COL_COIN)
		# glint
		var gx := fmod(_time * 0.8, 1.6) * 20.0 - 10.0
		if fx and absf(gx) < 8.0:
			draw_line(Vector2(gx - 2.0, bob + 6.0), Vector2(gx + 2.0, bob - 6.0), Color(1, 1, 1, 0.7), 2.0)
		draw_arc(Vector2(0.0, bob), 7.0, 0.0, TAU, 16, COL_COIN_RIM, 2.0)


class WalkerEnemy extends CharacterBody2D:
	const GRAVITY := 1200.0
	const WALK_SPEED := 90.0
	const ICE_SPEED := 175.0

	var _dir := 1.0
	var _on_ice := false
	var _ledge_ray: RayCast2D

	func _ready() -> void:
		collision_layer = 2
		collision_mask = 1

		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(24.0, 24.0)
		col.shape = shape
		col.position = Vector2(0.0, 4.0)
		add_child(col)

		_ledge_ray = RayCast2D.new()
		_ledge_ray.position = Vector2(13.0, 4.0)
		_ledge_ray.target_position = Vector2(0.0, 20.0)
		_ledge_ray.collision_mask = 1
		add_child(_ledge_ray)

		var hitbox := Area2D.new()
		hitbox.collision_layer = 0
		hitbox.collision_mask = 1
		var h_col := CollisionShape2D.new()
		var h_shape := RectangleShape2D.new()
		h_shape.size = Vector2(26.0, 24.0)
		h_col.shape = h_shape
		h_col.position = Vector2(0.0, 3.0)
		hitbox.add_child(h_col)
		hitbox.body_entered.connect(_on_body_entered)
		add_child(hitbox)

	func _physics_process(delta: float) -> void:
		if not is_on_floor():
			velocity.y += GRAVITY * delta
		elif not _ledge_ray.is_colliding():
			_flip()

		if is_on_wall() or position.x <= 16.0 or position.x >= COLS * TILE_SIZE - 16.0:
			_flip()

		var spd := ICE_SPEED if (is_on_floor() and _on_ice) else WALK_SPEED
		velocity.x = _dir * spd
		move_and_slide()

		_on_ice = false
		if is_on_floor():
			for i in range(get_slide_collision_count()):
				var c := get_slide_collision(i)
				var collider := c.get_collider()
				if c.get_normal().y < -0.7 and collider is Node and collider.is_in_group("ice"):
					_on_ice = true
					break

		if position.y > ROWS * TILE_SIZE + 40.0:
			queue_free()

	func _flip() -> void:
		_dir = -_dir
		_ledge_ray.position.x = 13.0 * _dir
		queue_redraw()

	func _on_body_entered(body: Node) -> void:
		if not body.is_in_group("player"):
			return
		var p := body as Player
		if p == null or p.is_dead or p.has_won:
			return
		if p.velocity.y > 0.0 and p.position.y < position.y - 4.0:
			p.bounce_stomp()
			get_tree().call_group("juice", "event", "stomp", global_position, 1.0)
			queue_free()
		else:
			p.die()

	func _draw() -> void:
		draw_rect(Rect2(-12.0, -8.0, 24.0, 24.0), COL_WALKER)
		var eye_offset := 3.0 * _dir
		draw_rect(Rect2(-7.0 + eye_offset, -4.0, 4.0, 5.0), Color.WHITE)
		draw_rect(Rect2(3.0 + eye_offset, -4.0, 4.0, 5.0), Color.WHITE)


# Pulsing halo and rising sparkles around the goal flag (play mode only).
class FlagGlow extends Node2D:
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(_t * 3.0)
		draw_circle(Vector2(0, -4), 26.0 + pulse * 6.0, Color(0.0, 0.9, 0.2, 0.07 + pulse * 0.05))
		draw_circle(Vector2(0, -4), 18.0, Color(0.0, 0.9, 0.2, 0.08))
		for i in 5:
			var ph := fmod(_t * 0.6 + float(i) * 0.2, 1.0)
			var x := sin(float(i) * 2.1 + _t) * 14.0
			var y := 14.0 - ph * 54.0
			draw_circle(Vector2(x, y), 2.0, Color(0.7, 1.0, 0.7, 0.8 * (1.0 - ph)))


class FlyerEnemy extends Area2D:
	const RANGE_Y := 48.0
	const SPEED := 2.6

	var _start_y := 0.0
	var _time := 0.0

	func _ready() -> void:
		add_to_group("hazard")
		_start_y = position.y
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(24.0, 16.0)
		col.shape = shape
		add_child(col)

	func _physics_process(delta: float) -> void:
		_time += delta
		position.y = _start_y + sin(_time * SPEED) * RANGE_Y
		queue_redraw()

	func _draw() -> void:
		draw_flyer(self, Vector2.ZERO, 1.0, _time, 1.0)

	# Winged one-eyed bat: flapping wings, angry red eye, fangs, spiky belly.
	static func draw_flyer(ci: CanvasItem, c: Vector2, k: float, t: float, a: float) -> void:
		var flap := sin(t * 14.0) * 6.0
		var wing := Color(0.27, 0.05, 0.22, a)
		var wing_edge := Color(0.55, 0.12, 0.40, a)
		for side in [-1.0, 1.0]:
			var pts := PackedVector2Array([
				c + Vector2(side * 6.0, -3.0) * k,
				c + Vector2(side * 21.0, -9.0 + flap) * k,
				c + Vector2(side * 24.0, -1.0 + flap * 0.6) * k,
				c + Vector2(side * 17.0, 1.0 + flap * 0.3) * k,
				c + Vector2(side * 13.0, 5.0) * k,
				c + Vector2(side * 6.0, 3.0) * k,
			])
			ci.draw_colored_polygon(pts, wing)
			ci.draw_polyline(pts, wing_edge, 1.5 * k)
		# spiky belly
		for sx in [-5.0, 0.0, 5.0]:
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(sx - 2.5, 6.0) * k,
				c + Vector2(sx + 2.5, 6.0) * k,
				c + Vector2(sx, 12.0) * k,
			]), Color(0.85, 0.85, 0.9, a))
		# body
		ci.draw_circle(c, 9.5 * k, Color(0.12, 0.02, 0.10, a))
		ci.draw_circle(c, 8.5 * k, Color(COL_FLYER.lightened(0.15), a))
		# eye
		ci.draw_circle(c + Vector2(0.0, -1.0) * k, 4.8 * k, Color(1, 1, 1, a))
		ci.draw_circle(c + Vector2(0.0, -0.5) * k, 2.4 * k, Color(1.0, 0.0, 0.3, a))
		# angry brow
		ci.draw_line(c + Vector2(-6.5, -7.5) * k, c + Vector2(0.0, -4.5) * k, Color(0.1, 0.0, 0.05, a), 2.2 * k)
		ci.draw_line(c + Vector2(6.5, -7.5) * k, c + Vector2(0.0, -4.5) * k, Color(0.1, 0.0, 0.05, a), 2.2 * k)
		# fangs
		for fx in [-2.5, 2.5]:
			ci.draw_colored_polygon(PackedVector2Array([
				c + Vector2(fx - 1.5, 4.0) * k,
				c + Vector2(fx + 1.5, 4.0) * k,
				c + Vector2(fx, 7.5) * k,
			]), Color(1, 1, 1, a))
