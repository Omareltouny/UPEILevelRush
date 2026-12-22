extends Node2D

const RESPAWN_DELAY := 0.4
const SHAKE_DURATION := 0.15
const SHAKE_STRENGTH := 10.0
const COIN_TIME_BONUS := 3.0
const PLAY_ZOOM := Vector2(1.35, 1.35)
const WIN_ZOOM := Vector2(1.55, 1.55)
const CINEMA_HOLD := 0.50
const CINEMA_PAN := 1.40
const EDIT_PAN_SPEED := 560.0
const EDIT_ZOOM_MIN := 0.6
const EDIT_ZOOM_MAX := 2.5

var level: Level
var ui: GameUI
var camera: Camera2D
var player: Player
var online: OnlineClient

var is_edit_mode := true
var is_running_timer := false
var elapsed_time := 0.0
var jump_tiles := 3.0
var coins_collected := 0
var total_coins := 0
var run_deaths := 0
var current_level_name := "New Level"
var is_verified_clear := false
var current_online_level_id := -1
var _last_player_name := ""
# Workshop identity (saved on the device)
var team_name := ""
var session_code := ""
var _session_joined := false
var _after_join: Callable
var _guide_zone := -1
var _budget_warned := false
var current_online_level_author := ""
var _live_ping_timer := 0.0 # one warning per drag, not one per tile
var _pending_score_data: Dictionary = {}
var _unlocked_achievements: Dictionary = {}
var _saved_own_draft: Dictionary = {}
var _saved_own_name := "New Level"
var _saved_own_verified := false
var _saved_own_jump := 3.0

var _shake_timer := 0.0
var _respawn_timer := 0.0
var _pending_respawn := false
var _cinema_timer := 0.0
var _cinema_active := false
var _cinema_from := Vector2(640, 360)

var _left_dragging := false
var _right_dragging := false
var _mid_dragging := false
var _pan_dragging := false
var _pan_or_tap := false
var _empty_press_pos := Vector2.ZERO
var _dragging_tile: int = -1
var _drag_source_cell := Vector2i(-1, -1)
var _drag_moved := false
var _palette_dragging := false
var _palette_drag_tile: int = -1
var _published_count := 0
var _my_published_level_id := -1
var _my_published_level_title := ""
var _rondo_queue: Array = []
var _rondo_index := -1
var _rondo_active := false
var _fetching_for_board := false
var _suppress_next_board_popup := false
var _edit_cam_pos := Vector2(640.0, 360.0)
var _edit_zoom := 1.0
# Two-finger pan / pinch zoom in the editor (works with any tool selected).
var _touch_points: Dictionary = {}
var _multi_touch := false
var _pinch_last_dist := 0.0
var _pinch_last_mid := Vector2.ZERO
var _pinch_enabled := false
var juice: Node
var _shake_strength := SHAKE_STRENGTH
var _shake_total := SHAKE_DURATION
var _death_particles: CPUParticles2D
var _confetti_particles: CPUParticles2D


func _ready() -> void:
	level = $Level
	ui = $UI
	camera = $Camera2D
	online = OnlineClient.new()
	add_child(online)

	juice = preload("res://scripts/juice.gd").new()
	juice.name = "Juice"
	juice.game = self
	add_child(juice)
	juice.attach_flash(ui)
	juice.set_theme_music(level.current_theme)
	ui.set_sound_muted(juice.muted)
	ui.sound_toggle_requested.connect(func():
		juice.set_muted(not juice.muted)
		ui.set_sound_muted(juice.muted)
	)
	ui.connect_click_sounds(func(): juice.event("click"))

	_setup_particles()

	ui.piece_selected.connect(_on_piece_selected)
	ui.mode_toggle_requested.connect(toggle_mode)
	ui.tutorial_requested.connect(func():
		# The tour explains the editor, so make sure we're in it.
		if not is_edit_mode:
			toggle_mode()
		ui.start_tutorial()
	)
	ui.jump_height_changed.connect(_on_jump_height_changed)
	ui.clear_dots_requested.connect(_on_clear_dots)
	ui.save_level_requested.connect(_on_save_level)
	ui.load_menu_requested.connect(_on_load_menu)
	ui.load_level_requested.connect(_on_load_level)
	ui.theme_cycle_requested.connect(_on_theme_cycle)
	ui.touch_input_changed.connect(_on_touch_input_changed)
	ui.restart_requested.connect(_restart_run)
	ui.publish_menu_requested.connect(_on_publish_menu)
	ui.publish_confirmed.connect(_on_publish_confirmed)
	ui.browse_requested.connect(_on_browse_requested)
	ui.online_level_requested.connect(_on_online_level_requested)
	ui.leaderboard_requested.connect(_on_leaderboard_requested)
	ui.score_name_submitted.connect(_on_score_name_submitted)
	ui.editor_scroll_requested.connect(_on_editor_scroll)
	ui.undo_requested.connect(_on_undo_requested)
	ui.editor_zoom_cycle_requested.connect(_on_editor_zoom_cycle)

	online.sessions_fetched.connect(func(sessions: Array):
		ui.set_available_sessions(sessions)
	)
	online.levels_fetched.connect(_on_levels_fetched_for_rondo_or_board)
	ui.join_requested.connect(func():
		online.fetch_sessions()
		ui.show_join_popup(team_name, session_code)
	)
	ui.join_submitted.connect(_on_join_submitted)
	ui.palette_drag_started.connect(_on_palette_drag_started)
	ui.palette_drag_moved.connect(_on_palette_drag_moved)
	ui.palette_drag_ended.connect(_on_palette_drag_ended)
	online.fetch_sessions()
	ui.guide_toggle_requested.connect(func():
		level.guide_on = not level.guide_on
		level.queue_redraw()
		ui.set_guide_state(level.guide_on)
		_guide_zone = -1
		ui.show_toast("4-Step Guide %s" % ("ON" if level.guide_on else "OFF"))
	)
	ui.lesson_requested.connect(_on_lesson_requested)
	ui.new_level_requested.connect(func():
		if not is_edit_mode:
			_enter_edit_mode()
		level.push_undo() # Undo brings the old level back
		level.load_empty_level()
		current_level_name = "New Level"
		current_online_level_id = -1
		is_verified_clear = false
		ui.set_coin_count(0, 0)
		_focus_edit_cam_on_start()
		ui.show_toast("New level: %d budget points to spend. (Undo brings the old one back)" % Level.BUDGET)
	)
	_load_team()
	online.level_loaded.connect(_on_online_level_loaded)
	online.level_published.connect(_on_online_level_published)
	online.scores_fetched.connect(func(_lid: int, scores: Array):
		var title := _my_published_level_title if not _my_published_level_title.is_empty() else current_level_name
		ui.show_leaderboard_popup(title, scores)
	)
	online.score_submitted.connect(func(_lid: int, scores: Array):
		if _suppress_next_board_popup:
			_suppress_next_board_popup = false
			return
		ui.show_leaderboard_popup(current_level_name, scores)
	)
	online.request_failed.connect(func(msg: String): ui.show_toast(msg))
	level.coin_collected.connect(_on_coin_collected)
	level.budget_changed.connect(func(used: int, budget: int): ui.set_budget(used, budget))
	level.budget_exceeded.connect(func(_t: int, cost: int, left: int):
		if not _budget_warned:
			_budget_warned = true
			ui.show_toast("Over budget: that costs %d, you have %d left. Erase something first!" % [cost, left])
			juice.event("deny")
	)
	level.emit_budget()
	level.max_coins_reached.connect(func():
		ui.show_toast("Max 3 coins per level!")
		juice.event("deny")
	)

	_pinch_enabled = ui.feature_on("pinch")
	_load_achievements()
	# Tell the page's load reporter how far we got (see export_presets head_include).
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.lrStage && window.lrStage('game started')", true)
		get_tree().create_timer(8.0, true, false, true).timeout.connect(func():
			JavaScriptBridge.eval("window.lrStage && window.lrStage('ok')", true)
		)
	_enter_edit_mode()
	_focus_edit_cam_on_start()
	ui.show_join_popup(team_name, session_code, "Join a session before building or playing.", true)


func _setup_particles() -> void:
	_death_particles = CPUParticles2D.new()
	_death_particles.emitting = false
	_death_particles.one_shot = true
	_death_particles.explosiveness = 1.0
	_death_particles.amount = 22
	_death_particles.lifetime = 0.45
	_death_particles.spread = 180.0
	_death_particles.initial_velocity_min = 90.0
	_death_particles.initial_velocity_max = 260.0
	_death_particles.gravity = Vector2(0, 500)
	_death_particles.scale_amount_min = 4.0
	_death_particles.scale_amount_max = 8.0
	_death_particles.color = Color("#ff004d")
	level.add_child(_death_particles)

	_confetti_particles = CPUParticles2D.new()
	_confetti_particles.emitting = false
	_confetti_particles.one_shot = true
	_confetti_particles.explosiveness = 0.9
	_confetti_particles.amount = 70
	_confetti_particles.lifetime = 1.6
	_confetti_particles.spread = 180.0
	_confetti_particles.initial_velocity_min = 140.0
	_confetti_particles.initial_velocity_max = 420.0
	_confetti_particles.gravity = Vector2(0, 320)
	_confetti_particles.scale_amount_min = 5.0
	_confetti_particles.scale_amount_max = 10.0
	var grad := Gradient.new()
	grad.set_color(0, Color("#00e436"))
	grad.add_point(0.33, Color("#ffec27"))
	grad.add_point(0.66, Color("#29adff"))
	grad.set_color(1, Color("#ff77a8"))
	_confetti_particles.color_ramp = grad
	level.add_child(_confetti_particles)


func _process(delta: float) -> void:
	if not is_edit_mode and _cinema_active:
		if _any_play_input_pressed():
			_finish_cinema_intro()
		else:
			_cinema_timer += delta
			var total := CINEMA_HOLD + CINEMA_PAN
			var player_target := _clamp_cam_pos(level.to_global(level.get_start_world_pos()), PLAY_ZOOM)
			if _cinema_timer < CINEMA_HOLD:
				camera.position = _cinema_from
			elif _cinema_timer < total:
				var t := (_cinema_timer - CINEMA_HOLD) / CINEMA_PAN
				t = t * t * (3.0 - 2.0 * t)
				camera.position = _cinema_from.lerp(player_target, t)
			else:
				_finish_cinema_intro()
			camera.zoom = camera.zoom.lerp(PLAY_ZOOM, minf(1.0, delta * 8.0))

	if not is_edit_mode and is_running_timer:
		elapsed_time += delta
		ui.set_timer_seconds(elapsed_time)
	_update_guide_banner()
	# Keep this run on the projector's "Now playing" panel while alive.
	if not is_edit_mode and is_running_timer and _is_live_run():
		_live_ping_timer += delta
		if _live_ping_timer >= 8.0:
			_live("ping")

	if not is_edit_mode and not _cinema_active and is_instance_valid(player):
		var target_zoom := WIN_ZOOM if player.has_won else PLAY_ZOOM
		camera.zoom = camera.zoom.lerp(target_zoom, minf(1.0, delta * 4.5))
		var look_ahead := Vector2(player._facing * 28.0, -12.0)
		var desired := _clamp_cam_pos(player.global_position + look_ahead, camera.zoom)
		camera.position = camera.position.lerp(desired, minf(1.0, delta * 4.5))

	if not is_edit_mode:
		var flag_local := level.get_flag_world_pos()
		var flag_world := level.to_global(flag_local) if flag_local.x >= 0.0 else Vector2(-1.0, -1.0)
		ui.update_flag_indicator(true, flag_world, camera.position, camera.zoom)
	else:
		level.position.y = ui.get_top_bar_height()
		if not ui.is_modal_open():
			var pan := Vector2.ZERO
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
				pan.x -= 1.0
			if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				pan.x += 1.0
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
				pan.y -= 1.0
			if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
				pan.y += 1.0
			if pan != Vector2.ZERO:
				_edit_cam_pos = _clamp_cam_pos(_edit_cam_pos + pan * EDIT_PAN_SPEED * delta, Vector2(_edit_zoom, _edit_zoom))
		var target_z := Vector2(_edit_zoom, _edit_zoom)
		_edit_cam_pos = _clamp_cam_pos(_edit_cam_pos, target_z)
		camera.position = camera.position.lerp(_edit_cam_pos, minf(1.0, delta * 8.0))
		camera.zoom = camera.zoom.lerp(target_z, minf(1.0, delta * 8.0))
		ui.update_flag_indicator(false, Vector2(-1.0, -1.0), camera.position, camera.zoom)

	if _pending_respawn:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_pending_respawn = false
			if not is_edit_mode and is_instance_valid(player):
				coins_collected = 0
				ui.set_coin_count(0, total_coins)
				level.build_physics_bodies()
				player.reset_at(level.get_start_world_pos())

	if _shake_timer > 0.0:
		_shake_timer -= delta / maxf(Engine.time_scale, 0.001)
		var ratio := clampf(_shake_timer / _shake_total, 0.0, 1.0)
		camera.offset = Vector2(
			randf_range(-_shake_strength, _shake_strength) * ratio,
			randf_range(-_shake_strength, _shake_strength) * ratio
		)
		if _shake_timer <= 0.0:
			camera.offset = Vector2.ZERO


func _input(event: InputEvent) -> void:
	if not _pinch_enabled:
		return
	if not is_edit_mode or ui.is_modal_open():
		if not _touch_points.is_empty():
			_touch_points.clear()
			_multi_touch = false
		return
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			var vp_h := get_viewport().get_visible_rect().size.y
			if te.position.y < ui.get_top_bar_height() or te.position.y > vp_h - ui.get_bottom_bar_height():
				return
			_touch_points[te.index] = te.position
			_pinch_last_dist = 0.0
			if _touch_points.size() >= 2 and not _multi_touch:
				_begin_multi_touch()
		elif _touch_points.has(te.index):
			_touch_points.erase(te.index)
			_pinch_last_dist = 0.0
			if _touch_points.is_empty():
				_multi_touch = false
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if not _touch_points.has(de.index):
			return
		_touch_points[de.index] = de.position
		if _multi_touch and _touch_points.size() >= 2:
			_update_multi_touch()
			get_viewport().set_input_as_handled()


func _begin_multi_touch() -> void:
	_multi_touch = true
	# Second finger landed: cancel the one-finger paint stroke that just started.
	if _left_dragging:
		_left_dragging = false
		level.undo()
	_pan_dragging = false
	_right_dragging = false


func _update_multi_touch() -> void:
	var keys := _touch_points.keys()
	var a: Vector2 = _touch_points[keys[0]]
	var b: Vector2 = _touch_points[keys[1]]
	var mid := (a + b) * 0.5
	var dist := a.distance_to(b)
	if _pinch_last_dist > 0.0:
		var vpc := get_viewport().get_visible_rect().size * 0.5
		# Pan with the midpoint of both fingers.
		_edit_cam_pos -= (mid - _pinch_last_mid) / _edit_zoom
		# Pinch zoom, keeping the point under the fingers fixed.
		if dist > 8.0:
			var new_zoom := clampf(_edit_zoom * dist / _pinch_last_dist, EDIT_ZOOM_MIN, EDIT_ZOOM_MAX)
			var world_focus := _edit_cam_pos + (mid - vpc) / _edit_zoom
			_edit_zoom = new_zoom
			_edit_cam_pos = world_focus - (mid - vpc) / _edit_zoom
		_edit_cam_pos = _clamp_cam_pos(_edit_cam_pos, Vector2(_edit_zoom, _edit_zoom))
		camera.zoom = Vector2(_edit_zoom, _edit_zoom)
		camera.position = _edit_cam_pos
		ui.set_editor_zoom_label(snappedf(_edit_zoom, 0.1))
	_pinch_last_mid = mid
	_pinch_last_dist = dist


func _unhandled_input(event: InputEvent) -> void:
	if ui.is_modal_open():
		return

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB:
				toggle_mode()
				get_viewport().set_input_as_handled()
				return
			KEY_R:
				if not is_edit_mode:
					_restart_run()
					get_viewport().set_input_as_handled()
					return
			KEY_1:
				if is_edit_mode:
					_select_piece(0, Level.Tile.GROUND)
			KEY_2:
				if is_edit_mode:
					_select_piece(1, Level.Tile.SPIKES)
			KEY_3:
				if is_edit_mode:
					_select_piece(2, Level.Tile.SPRING)
			KEY_4:
				if is_edit_mode:
					_select_piece(3, Level.Tile.FLAG)
			KEY_6:
				if is_edit_mode:
					_select_piece(4, Level.Tile.MOVER)
			KEY_7:
				if is_edit_mode:
					_select_piece(5, Level.Tile.ICE)
			KEY_8:
				if is_edit_mode:
					_select_piece(6, Level.Tile.SWITCH)
			KEY_9:
				if is_edit_mode:
					_select_piece(7, Level.Tile.GATE)
			KEY_0:
				if is_edit_mode:
					_select_piece(8, Level.Tile.COIN)
			KEY_Q:
				if is_edit_mode:
					_select_piece(9, Level.Tile.WALKER)
			KEY_E:
				if is_edit_mode:
					_select_piece(10, Level.Tile.FLYER)

	if not is_edit_mode or not _session_joined:
		return

	# While two fingers are down, the emulated mouse from finger 1 must not paint.
	if _multi_touch and (event is InputEventMouseButton or event is InputEventMouseMotion):
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and ui.is_point_over_bars(mb.position):
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_budget_warned = false
				if ui.get_edit_tool() == GameUI.EditTool.ERASE:
					level.push_undo()
					_left_dragging = true
					_apply_edit_at_mouse(true)
				else:
					var cell := level.screen_to_cell(level.get_local_mouse_position())
					var existing: int = level.grid[cell.y][cell.x] if level.in_bounds(cell) else Level.Tile.EMPTY
					if existing != Level.Tile.EMPTY and existing != Level.Tile.START:
						# Pick up existing tile to drag & drop it elsewhere
						_dragging_tile = existing
						_drag_source_cell = cell
						_drag_moved = false
						_empty_press_pos = mb.position
						level.selected_tile = existing
					else:
						# Empty cell: drag (>6px) pans the view; tap/click (<6px) places selected tile
						_pan_or_tap = true
						_pan_dragging = false
						_empty_press_pos = mb.position
			else:
				if _dragging_tile != -1:
					if _drag_moved:
						var drop_cell := level.screen_to_cell(level.get_local_mouse_position())
						if level.in_bounds(drop_cell) and not ui.is_point_over_bars(mb.position):
							level.push_undo()
							level.erase_tile(_drag_source_cell)
							level.place_tile(drop_cell, _dragging_tile)
							juice.event("place", Vector2.INF, float(_dragging_tile))
							is_verified_clear = false
							current_online_level_id = -1
					_dragging_tile = -1
					_drag_source_cell = Vector2i(-1, -1)
					_drag_moved = false
				elif _pan_or_tap:
					if not _pan_dragging and not ui.is_point_over_bars(mb.position):
						level.push_undo()
						_apply_edit_at_mouse(false)
					_pan_or_tap = false
					_pan_dragging = false
				_left_dragging = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_right_dragging = mb.pressed
			if mb.pressed:
				level.push_undo()
				_apply_edit_at_mouse(true)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_mid_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_on_editor_scroll(-192.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_on_editor_scroll(192.0)
	elif event is InputEventMouseMotion:
		if _pan_or_tap and not _pan_dragging:
			if event.position.distance_to(_empty_press_pos) > 6.0:
				_pan_dragging = true
		if _dragging_tile != -1 and not _drag_moved:
			if event.position.distance_to(_empty_press_pos) > 6.0:
				_drag_moved = true
		if _mid_dragging or _pan_dragging:
			_edit_cam_pos = _clamp_cam_pos(_edit_cam_pos - event.relative / _edit_zoom, Vector2(_edit_zoom, _edit_zoom))
		var local_pos := level.get_local_mouse_position()
		level.set_hover_cell(level.screen_to_cell(local_pos))
		if _left_dragging:
			_apply_edit_at_mouse(ui.get_edit_tool() == GameUI.EditTool.ERASE)
		elif _right_dragging:
			_apply_edit_at_mouse(true)


func _on_palette_drag_started(tile_type: int, _screen_pos: Vector2) -> void:
	if not is_edit_mode or not _session_joined:
		return
	_palette_dragging = true
	_palette_drag_tile = tile_type
	level.selected_tile = tile_type
	ui.set_edit_tool(GameUI.EditTool.DESIGN)


func _on_palette_drag_moved(screen_pos: Vector2) -> void:
	if not _palette_dragging or not is_edit_mode:
		return
	if ui.is_point_over_bars(screen_pos):
		level.set_hover_cell(Vector2i(-1, -1))
		return
	var local_pos := level.get_local_mouse_position()
	level.set_hover_cell(level.screen_to_cell(local_pos))


func _on_palette_drag_ended(screen_pos: Vector2) -> void:
	if not _palette_dragging:
		return
	_palette_dragging = false
	if not is_edit_mode or ui.is_point_over_bars(screen_pos):
		level.set_hover_cell(Vector2i(-1, -1))
		return
	var cell := level.screen_to_cell(level.get_local_mouse_position())
	if level.in_bounds(cell):
		level.push_undo()
		level.selected_tile = _palette_drag_tile
		_budget_warned = false
		_apply_edit_at_mouse(false)


func add_shake(strength: float, duration: float) -> void:
	if _shake_timer > 0.0 and strength < _shake_strength * (_shake_timer / _shake_total):
		return
	_shake_strength = strength
	_shake_total = duration
	_shake_timer = duration


func _select_piece(index: int, tile_type: int) -> void:
	ui.set_selected_piece(index)
	level.selected_tile = tile_type


func _apply_edit_at_mouse(erase: bool) -> void:
	var local_pos := level.get_local_mouse_position()
	var cell := level.screen_to_cell(local_pos)
	if not level.in_bounds(cell):
		return
	var before: int = level.grid[cell.y][cell.x]
	if erase or ui.get_edit_tool() == GameUI.EditTool.ERASE:
		level.erase_tile(cell)
	else:
		level.place_tile(cell, level.selected_tile)
	var after: int = level.grid[cell.y][cell.x]
	if after != before:
		if after == Level.Tile.EMPTY:
			juice.event("erase")
		else:
			juice.event("place", Vector2.INF, float(after))
	is_verified_clear = false
	current_online_level_id = -1


func _is_playing_rival_level() -> bool:
	return current_online_level_id > 0 and not current_online_level_author.is_empty() \
		and current_online_level_author.strip_edges().to_lower() != team_name.strip_edges().to_lower()


func _save_own_draft() -> void:
	if current_online_level_id > 0:
		return
	_saved_own_draft = level.serialize_to_dict(jump_tiles)
	_saved_own_name = current_level_name
	_saved_own_verified = is_verified_clear
	_saved_own_jump = jump_tiles


func _restore_own_draft() -> void:
	_rondo_active = false
	current_online_level_id = -1
	current_online_level_author = ""
	if not _saved_own_draft.is_empty():
		jump_tiles = level.load_from_dict(_saved_own_draft)
		current_level_name = _saved_own_name
		is_verified_clear = _saved_own_verified
		ui.set_jump_slider_value(jump_tiles)
		ui.set_theme_name(Level.THEME_NAMES[level.current_theme])
		ui.set_coin_count(0, level.count_coins())
	else:
		level.load_empty_level()
		current_level_name = "New Level"
		is_verified_clear = false
		ui.set_coin_count(0, 0)


func toggle_mode() -> void:
	if not _session_joined:
		online.fetch_sessions()
		ui.show_join_popup(team_name, session_code, "Join a session before building or playing.", true)
		return
	if is_edit_mode:
		_enter_play_mode()
	elif _is_playing_rival_level():
		_restore_own_draft()
		_enter_edit_mode()
		_focus_edit_cam_on_start()
		ui.show_toast("Returned to your own level (rival levels cannot be edited)")
	else:
		_enter_edit_mode()


func _enter_edit_mode() -> void:
	if not is_edit_mode:
		_live("quit")
	is_edit_mode = true
	ui.hide_step_banner()
	is_running_timer = false
	_pending_respawn = false
	_cinema_active = false
	_left_dragging = false
	_right_dragging = false

	if is_instance_valid(player):
		player.queue_free()
		player = null

	level.set_edit_mode(true)
	ui.set_edit_mode(true)
	ui.hide_cleared()
	ui.set_coin_count(0, level.count_coins())


func _enter_play_mode() -> void:
	is_edit_mode = false
	_guide_zone = -1
	_left_dragging = false
	_right_dragging = false
	_pending_respawn = false

	level.set_edit_mode(false)
	ui.set_edit_mode(false)
	ui.hide_cleared()

	player = Player.new()
	player.name = "Player"
	player.set_jump_tiles(jump_tiles)
	player.died.connect(_on_player_died)
	player.won.connect(_on_player_won)
	level.add_child(player)
	player.reset_at(level.get_start_world_pos())

	elapsed_time = 0.0
	coins_collected = 0
	total_coins = level.count_coins()
	_live("start")
	run_deaths = 0
	ui.set_timer_seconds(0.0)
	ui.set_coin_count(0, total_coins)

	var flag_local := level.get_flag_world_pos()
	if flag_local.x >= 0.0:
		_cinema_active = true
		_cinema_timer = 0.0
		_cinema_from = _clamp_cam_pos(level.to_global(flag_local), PLAY_ZOOM)
		camera.position = _cinema_from
		camera.zoom = PLAY_ZOOM
		player.set_physics_process(false)
		is_running_timer = false
	else:
		_cinema_active = false
		camera.zoom = PLAY_ZOOM
		camera.position = _clamp_cam_pos(level.to_global(level.get_start_world_pos()), PLAY_ZOOM)
		is_running_timer = true


func _restart_run() -> void:
	_pending_respawn = false
	_cinema_active = false
	ui.hide_cleared()
	elapsed_time = 0.0
	coins_collected = 0
	total_coins = level.count_coins()
	run_deaths = 0
	ui.set_timer_seconds(0.0)
	ui.set_coin_count(0, total_coins)

	var flag_local := level.get_flag_world_pos()
	if flag_local.x >= 0.0:
		_cinema_active = true
		_cinema_timer = 0.0
		_cinema_from = _clamp_cam_pos(level.to_global(flag_local), PLAY_ZOOM)
		camera.position = _cinema_from
		camera.zoom = PLAY_ZOOM
		player.set_physics_process(false)
		is_running_timer = false
	else:
		_cinema_active = false
		camera.zoom = PLAY_ZOOM
		camera.position = _clamp_cam_pos(level.to_global(level.get_start_world_pos()), PLAY_ZOOM)
		is_running_timer = true
	if is_instance_valid(player):
		level.build_physics_bodies()
		player.reset_at(level.get_start_world_pos())


func _on_piece_selected(tile_type: int) -> void:
	level.selected_tile = tile_type


func _clamp_cam_pos(pos: Vector2, z: Vector2) -> Vector2:
	var vp_size := get_viewport().get_visible_rect().size
	var half_w := (vp_size.x * 0.5) / z.x
	var half_h := (vp_size.y * 0.5) / z.y
	var world_h := level.position.y + Level.WORLD_HEIGHT
	var cx := Level.WORLD_WIDTH * 0.5 if half_w * 2.0 >= Level.WORLD_WIDTH else clampf(pos.x, half_w, Level.WORLD_WIDTH - half_w)
	var cy := world_h * 0.5 if half_h * 2.0 >= world_h else clampf(pos.y, half_h, world_h - half_h)
	return Vector2(cx, cy)


func _on_editor_scroll(delta_x: float) -> void:
	if not is_edit_mode or not _session_joined:
		return
	_edit_cam_pos = _clamp_cam_pos(_edit_cam_pos + Vector2(delta_x, 0.0), Vector2(_edit_zoom, _edit_zoom))


func _focus_edit_cam_on_start() -> void:
	var start_global := level.to_global(level.get_start_world_pos())
	_edit_cam_pos = _clamp_cam_pos(start_global, Vector2(_edit_zoom, _edit_zoom))
	camera.position = _edit_cam_pos


func _on_undo_requested() -> void:
	if not is_edit_mode or not _session_joined:
		return
	if level.undo():
		juice.event("undo")
		is_verified_clear = false
		current_online_level_id = -1


func _on_editor_zoom_cycle() -> void:
	if not is_edit_mode:
		ui.show_toast("Zoom works while editing - tap EDIT first")
		return
	if is_equal_approx(_edit_zoom, 1.0):
		_edit_zoom = 1.5
	elif is_equal_approx(_edit_zoom, 1.5):
		_edit_zoom = 2.0
	else:
		_edit_zoom = 1.0
	ui.set_editor_zoom_label(_edit_zoom)
	ui.show_toast("Zoom: %sx" % str(_edit_zoom))
	_edit_cam_pos = _clamp_cam_pos(_edit_cam_pos, Vector2(_edit_zoom, _edit_zoom))


func _on_touch_input_changed(left: bool, right: bool, jump: bool) -> void:
	if is_instance_valid(player):
		player.touch_left = left
		player.touch_right = right
		player.touch_jump = jump


func _any_play_input_pressed() -> bool:
	var touch_any := is_instance_valid(player) and (player.touch_left or player.touch_right or player.touch_jump)
	return touch_any or (
		Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_D)
		or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT)
		or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_W)
		or Input.is_key_pressed(KEY_UP)
	)


func _finish_cinema_intro() -> void:
	_cinema_active = false
	is_running_timer = true
	if is_instance_valid(player):
		player.set_physics_process(true)


func _on_jump_height_changed(tiles: float) -> void:
	jump_tiles = tiles
	is_verified_clear = false
	if is_instance_valid(player):
		player.set_jump_tiles(tiles)


func _on_clear_dots() -> void:
	level.clear_death_dots()


func _on_theme_cycle() -> void:
	# Theme is cosmetic, so it works in play mode too.
	level.set_theme(level.current_theme + 1)
	ui.set_theme_name(Level.THEME_NAMES[level.current_theme])
	juice.set_theme_music(level.current_theme)
	ui.show_toast("Theme: %s" % Level.THEME_NAMES[level.current_theme])
	if is_edit_mode:
		is_verified_clear = false
		current_online_level_id = -1


func _get_levels_dir() -> String:
	if OS.has_feature("web"):
		return "user://levels"
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://levels")
	return OS.get_executable_path().get_base_dir().path_join("levels")


func _on_save_level(team_name: String) -> void:
	var dir_path := _get_levels_dir()
	DirAccess.make_dir_recursive_absolute(dir_path)

	var clean := team_name.strip_edges()
	if clean.is_empty():
		clean = "TeamLevel"
	for ch in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		clean = clean.replace(ch, "_")

	var file_path := dir_path.path_join(clean + ".json")
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		ui.show_toast("Failed to save level!")
		return
	file.store_string(JSON.stringify(level.serialize_to_dict(jump_tiles), "\t"))
	file.close()
	current_level_name = clean
	ui.show_toast("Saved: %s.json" % clean)


func _on_load_menu() -> void:
	var dir_path := _get_levels_dir()
	var files: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".json"):
				files.append(fname)
			fname = dir.get_next()
		dir.list_dir_end()
	files.sort()
	ui.show_load_popup(files)


func _on_load_level(file_name: String) -> void:
	if not is_edit_mode:
		_enter_edit_mode()

	if file_name == "__PREMADE__":
		level.load_premade_level()
		level.set_theme(Level.LevelTheme.MEADOW)
		ui.set_theme_name(Level.THEME_NAMES[level.current_theme])
		level.clear_death_dots()
		current_level_name = "Pre-made Demo"
		current_online_level_id = -1
		is_verified_clear = false
		jump_tiles = 3.0
		ui.set_jump_slider_value(jump_tiles)
		ui.set_coin_count(0, level.count_coins())
		_focus_edit_cam_on_start()
		ui.show_toast("Loaded: Pre-made Demo")
		return

	var file_path := _get_levels_dir().path_join(file_name)
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		ui.show_toast("Could not open %s" % file_name)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		jump_tiles = level.load_from_dict(parsed)
		ui.set_theme_name(Level.THEME_NAMES[level.current_theme])
		current_level_name = file_name.get_basename()
		current_online_level_id = -1
		is_verified_clear = false
		ui.set_jump_slider_value(jump_tiles)
		ui.set_coin_count(0, level.count_coins())
		_focus_edit_cam_on_start()
		ui.show_toast("Loaded: %s" % current_level_name)
	else:
		ui.show_toast("Invalid level file!")


func _on_coin_collected() -> void:
	coins_collected += 1
	ui.set_coin_count(coins_collected, total_coins)


func _on_player_died(death_pos: Vector2) -> void:
	run_deaths += 1
	_live("death")
	level.add_death_dot(death_pos)
	_death_particles.position = death_pos
	_death_particles.restart()
	_death_particles.emitting = true
	juice.event("death", level.to_global(death_pos))
	_respawn_timer = RESPAWN_DELAY
	_pending_respawn = true


func _on_player_won() -> void:
	is_running_timer = false
	_live("clear")
	is_verified_clear = true
	var net_time := maxf(0.0, elapsed_time - float(coins_collected) * COIN_TIME_BONUS)

	ui.show_cleared(elapsed_time, coins_collected, total_coins, net_time)
	juice.event("win", player.global_position if is_instance_valid(player) else Vector2.INF)
	_save_level_progress(net_time, coins_collected)

	_unlock_achievement("first_clear", "First Clear", "Reach the flag")
	if total_coins == Level.MAX_COINS and coins_collected >= Level.MAX_COINS:
		_unlock_achievement("coin_collector", "Coin Collector", "Grab all 3 coins in one run")
	if run_deaths == 0:
		_unlock_achievement("untouchable", "Untouchable", "Clear with 0 deaths")
	if net_time < 8.0:
		_unlock_achievement("speed_demon", "Speed Demon", "Net time under 8 seconds")

	if current_online_level_id > 0:
		_pending_score_data = {
			"raw": elapsed_time,
			"coins": coins_collected,
			"total": total_coins,
			"net": net_time,
		}
		if not team_name.is_empty():
			# Workshop: the run counts for the joined team automatically.
			if _rondo_active:
				_suppress_next_board_popup = true
			_on_score_name_submitted(team_name)
			ui.show_toast("Saved for %s: %s, %d/%d coins" % [team_name, GameUI.format_time(net_time), coins_collected, total_coins])
		else:
			ui.show_score_popup(
				"Net %s  |  %d/%d Coins" % [GameUI.format_time(net_time), coins_collected, total_coins],
				_last_player_name
			)

	if _rondo_active and current_online_level_id > 0:
		_rondo_index += 1
		if _rondo_index < _rondo_queue.size():
			var next_lv: Dictionary = _rondo_queue[_rondo_index]
			ui.show_toast("Next in Rondo (%d/%d): %s" % [_rondo_index + 1, _rondo_queue.size(), str(next_lv.get("title", "Level"))])
			get_tree().create_timer(1.6).timeout.connect(func():
				if _rondo_active and _rondo_index < _rondo_queue.size():
					online.fetch_level(int(next_lv.get("id", -1)))
			)
		else:
			_rondo_active = false
			ui.show_toast("Rondo complete! Press Browse to replay anytime until Reveal Winner (latest win counts).")
			get_tree().create_timer(1.6).timeout.connect(func():
				_on_leaderboard_requested(-1)
			)

	if is_instance_valid(player):
		_confetti_particles.position = player.position
	else:
		_confetti_particles.position = Vector2(640, 320)
	_confetti_particles.restart()
	_confetti_particles.emitting = true


func _load_achievements() -> void:
	var f := FileAccess.open("user://achievements.json", FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_unlocked_achievements = parsed


func _unlock_achievement(id: String, title: String, desc: String) -> void:
	if _unlocked_achievements.get(id, false):
		return
	_unlocked_achievements[id] = true
	var f := FileAccess.open("user://achievements.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_unlocked_achievements, "\t"))
		f.close()
	ui.show_achievement(title, desc)


func _save_level_progress(net_time: float, coins: int) -> void:
	var progress: Dictionary = {}
	var rf := FileAccess.open("user://progress.json", FileAccess.READ)
	if rf != null:
		var parsed: Variant = JSON.parse_string(rf.get_as_text())
		rf.close()
		if parsed is Dictionary:
			progress = parsed
	var entry: Dictionary = progress.get(current_level_name, {"best_net_time": -1.0, "best_coins": 0})
	entry["best_coins"] = maxi(int(entry.get("best_coins", 0)), coins)
	var prev_time := float(entry.get("best_net_time", -1.0))
	if prev_time < 0.0 or net_time < prev_time:
		entry["best_net_time"] = net_time
	progress[current_level_name] = entry
	var wf := FileAccess.open("user://progress.json", FileAccess.WRITE)
	if wf != null:
		wf.store_string(JSON.stringify(progress, "\t"))
		wf.close()


func _on_lesson_requested(lesson_name: String) -> void:
	var d: Dictionary = preload("res://scripts/lessons.gd").build(lesson_name)
	if not is_edit_mode:
		_enter_edit_mode()
	jump_tiles = level.load_from_dict(d)
	ui.set_jump_slider_value(jump_tiles)
	ui.set_theme_name(Level.THEME_NAMES[level.current_theme])
	ui.set_coin_count(0, level.count_coins())
	ui.set_guide_state(level.guide_on)
	current_level_name = "Example: %s" % lesson_name
	current_online_level_id = -1
	is_verified_clear = false
	_edit_zoom = 1.0
	ui.set_editor_zoom_label(_edit_zoom)
	_focus_edit_cam_on_start()
	ui.show_toast("Example: %s. Press PLAY to try it." % lesson_name)


func _update_guide_banner() -> void:
	if not level.guide_on or is_edit_mode or _cinema_active or not is_instance_valid(player) or player.is_dead:
		return
	var zone := clampi(int(player.position.x / float(Level.GUIDE_ZONE_TILES * Level.TILE_SIZE)), 0, 3)
	if zone != _guide_zone:
		_guide_zone = zone
		var caps: Array = level.get_guide_captions()
		ui.show_step_banner(str(caps[zone]["title"]), str(caps[zone]["text"]), Level.GUIDE_COLORS[zone])


# Only runs on a RIVAL level in the joined session show on the projector.
func _is_live_run() -> bool:
	return current_online_level_id > 0 and not session_code.is_empty() and not team_name.is_empty() \
		and current_online_level_author.strip_edges().to_lower() != team_name.strip_edges().to_lower()


func _live(event: String) -> void:
	if _is_live_run():
		online.send_activity(session_code, team_name, current_online_level_id, event)
		_live_ping_timer = 0.0


func _load_team() -> void:
	var f := FileAccess.open("user://team.json", FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			team_name = str(d.get("team", "")).strip_edges()
			session_code = GameUI.clean_session_code(str(d.get("session", "")))
	ui.set_team_session(team_name, session_code)


func _on_join_submitted(team: String, code: String) -> void:
	var clean_team := team.strip_edges().left(24)
	if GameUI.is_inappropriate_name(clean_team):
		ui.show_join_popup(clean_team, code, "Please choose an appropriate team name.")
		return
	team_name = clean_team
	session_code = GameUI.clean_session_code(code)
	_session_joined = true
	_last_player_name = team_name
	var f := FileAccess.open("user://team.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"team": team_name, "session": session_code}))
	ui.set_team_session(team_name, session_code)
	ui.show_toast("Joined %s as %s" % [session_code, team_name])
	if _after_join.is_valid():
		var cb := _after_join
		_after_join = Callable()
		cb.call()


# Publishing and browsing happen inside a workshop session; ask to join first.
func _require_team(then: Callable) -> bool:
	if _session_joined and not team_name.is_empty() and not session_code.is_empty():
		return true
	_after_join = then
	online.fetch_sessions()
	ui.show_join_popup(team_name, session_code, "Join a session first.", not _session_joined)
	return false


func _make_auto_level_name(team: String) -> String:
	var safe := ""
	for ch in team.strip_edges():
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_":
			safe += ch
		elif ch == " " or ch == "-":
			safe += "_"
	if safe.is_empty():
		safe = "team"
	_published_count += 1
	return "%s_level%03d" % [safe, _published_count]


func _on_publish_menu() -> void:
	if _is_playing_rival_level():
		ui.show_toast("You cannot publish a rival team's level!")
		return
	if not is_verified_clear:
		ui.show_toast("Defeat your own level first before publishing!")
		return
	if level.budget_used() > Level.BUDGET:
		ui.show_toast("This level is over the %d-point budget. Erase some tiles first." % Level.BUDGET)
		return
	_after_join = func():
		var auto_title := _make_auto_level_name(team_name)
		_on_publish_confirmed(auto_title, team_name)
	online.fetch_sessions()
	ui.show_join_popup(team_name, session_code, "Confirm your Team & Session to publish:")


func _on_publish_confirmed(title: String, author: String) -> void:
	var clean_title := title.strip_edges()
	var clean_author := author.strip_edges()
	if clean_title.is_empty():
		clean_title = "Untitled Rush"
	if not team_name.is_empty():
		clean_author = team_name
	if clean_author.is_empty():
		clean_author = "Anon"
	_last_player_name = clean_author
	ui.show_toast("Publishing...")
	online.publish_level(
		clean_title,
		clean_author,
		level.current_theme,
		level.count_coins(),
		level.serialize_to_dict(jump_tiles),
		session_code
	)


func _on_online_level_published(ok: bool, info: Dictionary) -> void:
	if not ok:
		var detail := str(info.get("detail", ""))
		if detail.is_empty():
			detail = "Publish failed: check your internet connection."
		ui.show_toast(detail)
		juice.event("deny")
		return
	current_online_level_id = int(info.get("id", -1))
	current_level_name = str(info.get("title", "Published Level"))
	_my_published_level_id = current_online_level_id
	_my_published_level_title = current_level_name
	_unlock_achievement("architect", "Architect", "Publish a level online")
	if bool(info.get("replaced", false)):
		ui.show_toast("Updated your team's level. Every team can play it now!")
	elif not session_code.is_empty():
		ui.show_toast("Published! Every team in %s can play it now." % session_code)
	else:
		ui.show_toast("Published! Level #%d" % current_online_level_id)
	juice.event("publish")


func _on_browse_requested() -> void:
	if not _require_team(_on_browse_requested):
		return
	_fetching_for_board = false
	ui.show_toast("Starting Rondo for session %s..." % session_code)
	online.fetch_levels(session_code)


func _on_levels_fetched_for_rondo_or_board(levels: Array) -> void:
	var my_key := team_name.strip_edges().to_lower()
	var rivals: Array = []
	for lv in levels:
		if not (lv is Dictionary):
			continue
		var author_key := str(lv.get("author", "")).strip_edges().to_lower()
		if author_key == my_key:
			_my_published_level_id = int(lv.get("id", -1))
			_my_published_level_title = str(lv.get("title", ""))
		else:
			rivals.append(lv)

	if _fetching_for_board:
		_fetching_for_board = false
		if _my_published_level_id <= 0:
			ui.show_toast("Publish your own level first to view its Leaderboard!")
			return
		online.fetch_scores(_my_published_level_id)
		return

	if online.last_session_revealed:
		_rondo_active = false
		ui.show_toast("Winner already revealed! Replays are now closed.")
		return

	if _my_published_level_id <= 0:
		_rondo_active = false
		ui.show_toast("Publish your own level first before browsing!")
		return

	if rivals.is_empty():
		_rondo_active = false
		ui.show_toast("No rival levels published yet in %s!" % session_code)
		return

	rivals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ba := int(a.get("budget", 0))
		var bb := int(b.get("budget", 0))
		if ba != bb:
			return ba < bb
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)
	_rondo_queue = rivals
	_rondo_index = 0
	_rondo_active = true
	var first_lv: Dictionary = _rondo_queue[0]
	ui.show_toast("Rondo 1/%d: %s — replay Browse anytime until Reveal Winner (latest win counts)" % [_rondo_queue.size(), str(first_lv.get("title", "Level"))])
	online.fetch_level(int(first_lv.get("id", -1)))


func _on_online_level_requested(level_id: int) -> void:
	online.fetch_level(level_id)


func _on_online_level_loaded(info: Dictionary) -> void:
	var data: Variant = info.get("data", {})
	if not (data is Dictionary):
		ui.show_toast("Invalid online level data!")
		return
	_save_own_draft()
	if not is_edit_mode:
		_enter_edit_mode()
	jump_tiles = level.load_from_dict(data)
	ui.set_theme_name(Level.THEME_NAMES[level.current_theme])
	current_online_level_id = int(info.get("id", -1))
	current_online_level_author = str(info.get("author", ""))
	current_level_name = str(info.get("title", "Online Level"))
	is_verified_clear = true
	ui.set_jump_slider_value(jump_tiles)
	ui.set_coin_count(0, level.count_coins())
	ui.show_toast("Loaded: %s by %s" % [current_level_name, str(info.get("author", "Anon"))])
	_enter_play_mode()


func _on_leaderboard_requested(_level_id: int) -> void:
	if not _require_team(func(): _on_leaderboard_requested(-1)):
		return
	if _my_published_level_id <= 0:
		_fetching_for_board = true
		online.fetch_levels(session_code)
		return
	online.fetch_scores(_my_published_level_id)


func _on_score_name_submitted(player_name: String) -> void:
	if current_online_level_id <= 0 or _pending_score_data.is_empty():
		return
	var clean := player_name.strip_edges()
	if clean.is_empty():
		clean = "Player"
	_last_player_name = clean
	online.submit_score(
		current_online_level_id,
		clean,
		float(_pending_score_data.get("raw", 0.0)),
		int(_pending_score_data.get("coins", 0)),
		int(_pending_score_data.get("total", 0)),
		float(_pending_score_data.get("net", 0.0))
	)
	_pending_score_data.clear()
