extends CanvasLayer
class_name GameUI

signal piece_selected(tile_type: int)
signal mode_toggle_requested
signal jump_height_changed(tiles: float)
signal clear_dots_requested
signal save_level_requested(team_name: String)
signal load_menu_requested
signal load_level_requested(file_name: String)
signal theme_cycle_requested
signal touch_input_changed(left: bool, right: bool, jump: bool)
signal restart_requested
signal publish_menu_requested
signal publish_confirmed(title: String, author: String)
signal browse_requested
signal online_level_requested(level_id: int)
signal leaderboard_requested(level_id: int)
signal score_name_submitted(player_name: String)
signal editor_scroll_requested(delta_x: float)
signal undo_requested
signal editor_zoom_cycle_requested
signal sound_toggle_requested
signal tutorial_requested
signal join_submitted(team: String, code: String)
signal join_requested
signal guide_toggle_requested
signal new_level_requested
signal lesson_requested(lesson_name: String)
signal palette_drag_started(tile_type: int, screen_pos: Vector2)
signal palette_drag_moved(screen_pos: Vector2)
signal palette_drag_ended(screen_pos: Vector2)

enum EditTool { DESIGN = 0, ERASE = 1 }

const BAR_HEIGHT := 92
const FONT_SIZE := 20

var _palette_buttons: Array[Button] = []
var _budget_label: Label
var _mode_button: Button
var _jump_slider: HSlider
var _jump_value_label: Label
var _coin_label: Label
var _timer_label: Label
var _clear_dots_button: Button
var _save_button: Button
var _load_button: Button
var _publish_button: Button
var _browse_button: Button
var _board_button: Button
var _theme_button: Button
var _tool_button: Button
var _undo_button: Button
var _zoom_button: Button
var _full_button: Button
var _menu_button: Button
var _touch_toggle_button: Button
var _top_bar: Panel
var _top_vbox: VBoxContainer
var _bottom_bar: Panel
var _pal_scroll: ScrollContainer
var _jump_lbl: Label
var _cleared_banner: Label
var _rotate_hint: Label
var _palette_container: HBoxContainer

var _menu_popup: PanelContainer
var _menu_title: Label
var _join_popup: PanelContainer
var _join_team_input: LineEdit
var _join_session_dropdown: OptionButton
var _available_sessions: Array = []
var _pending_session_code := ""
var _join_note: Label
var _team_button: Button
var _guide_menu_btn: Button
var _step_banner: PanelContainer
var _step_title: Label
var _step_text: Label
var _step_timer := 0.0
var _menu_theme_btn: Button
var _menu_zoom_btn: Button
var _menu_swap_touch_btn: Button
var _swap_touch_controls := false
var _mobile_design_btn: Button
var _mobile_play_btn: Button
var _mobile_erase_btn: Button
var _mobile_publish_btn: Button
var _mobile_browse_btn: Button
var _dragging_palette_tile: int = -1
var _dragging_palette_idx: int = -1
var _palette_drag_active := false
var _palette_press_pos := Vector2.ZERO
var _sound_button: Button
var _help_button: Button
var _tutorial: Control
var _click_cb: Callable
var _sound_icon: Control
var _menu_jump_lbl: Label
var _is_mobile_layout := false
var _mobile_bar_h := 56.0
# Diagnostic switches: on the web build each new change is OFF unless the URL
# has ?on=x,landscape,pinch . Desktop builds have everything on.
var _features: Dictionary = {}
var _features_read := false


func feature_on(f: String) -> bool:
	if not OS.has_feature("web"):
		return true
	if not _features_read:
		_features_read = true
		var q := str(JavaScriptBridge.eval("window.location.search", true))
		var i := q.find("on=")
		if i != -1:
			var rest := q.substr(i + 3)
			var amp := rest.find("&")
			if amp != -1:
				rest = rest.substr(0, amp)
			for part in rest.split(","):
				_features[part.strip_edges()] = true
	return _features.has(f)


var _is_ios_cached := -1


func is_ios_web() -> bool:
	if not OS.has_feature("web"):
		return false
	if _is_ios_cached == -1:
		var js := "(/iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)) ? 1 : 0"
		_is_ios_cached = 1 if OS.has_feature("web_ios") or int(JavaScriptBridge.eval(js, true)) == 1 else 0
	return _is_ios_cached == 1


# All juice is on by default everywhere. For troubleshooting a part can be
# switched off from the URL: ?off=music,sfx,fx,bar
func juice_on(f: String) -> bool:
	if not OS.has_feature("web"):
		return true
	var q := str(JavaScriptBridge.eval("window.location.search", true))
	var i := q.find("off=")
	if i == -1:
		return true
	var rest := q.substr(i + 4)
	var amp := rest.find("&")
	if amp != -1:
		rest = rest.substr(0, amp)
	return not (f in rest.split(","))
var _last_scale_factor := 1.0

var _save_popup: PanelContainer
var _team_input: LineEdit
var _load_popup: PanelContainer
var _load_list: VBoxContainer
var _publish_popup: PanelContainer
var _pub_title_input: LineEdit
var _pub_author_input: LineEdit
var _browse_popup: PanelContainer
var _browse_title: Label
var _browse_list: VBoxContainer
var _board_popup: PanelContainer
var _board_title_label: Label
var _board_list: VBoxContainer
var _score_popup: PanelContainer
var _score_summary_label: Label
var _score_name_input: LineEdit
var _toast_label: Label
var _toast_timer := 0.0
var _ach_panel: PanelContainer
var _ach_label: Label
var _ach_timer := 0.0
var _flag_indicator: FlagIndicator
var _touch_controls: Control
var _pad_left: PanelContainer
var _pad_right: PanelContainer
var _pad_jump: PanelContainer
var _pad_retry: PanelContainer
var _edit_tool: int = EditTool.DESIGN
var _show_touch_controls := false
var _touch_left := false
var _touch_right := false
var _touch_jump := false
var _active_touches: Dictionary = {}
var _mouse_pad_action := ""

var _selected_index := 0


func _ready() -> void:
	_build_ui()
	_build_popups()
	set_selected_piece(0)
	_apply_responsive_scale()
	get_viewport().size_changed.connect(_apply_responsive_scale)


func _process(delta: float) -> void:
	_poll_html_text_box()
	if _step_timer > 0.0:
		_step_timer -= delta
		if _step_banner != null:
			_step_banner.modulate.a = clampf(_step_timer / 0.6, 0.0, 1.0)
			if _step_timer <= 0.0:
				_step_banner.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false
	if _ach_timer > 0.0:
		_ach_timer -= delta
		if _ach_timer <= 0.0:
			_ach_panel.visible = false
	if _rotate_hint != null:
		var vp := get_viewport().get_visible_rect().size
		_rotate_hint.visible = vp.x < vp.y and not is_modal_open()


func _input(event: InputEvent) -> void:
	if _dragging_palette_tile != -1:
		if event is InputEventMouseMotion or event is InputEventScreenDrag:
			var pos: Vector2 = event.position
			if not _palette_drag_active and pos.distance_to(_palette_press_pos) > 8.0:
				_palette_drag_active = true
				set_selected_piece(_dragging_palette_idx)
				piece_selected.emit(_dragging_palette_tile)
				palette_drag_started.emit(_dragging_palette_tile, pos)
			if _palette_drag_active:
				palette_drag_moved.emit(pos)
		elif (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) or (event is InputEventScreenTouch and not event.pressed):
			var pos: Vector2 = event.position
			if _palette_drag_active:
				palette_drag_ended.emit(pos)
				get_viewport().set_input_as_handled()
			_dragging_palette_tile = -1
			_dragging_palette_idx = -1
			_palette_drag_active = false
			return

	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed and not _show_touch_controls:
			_show_touch_controls = true
			_touch_toggle_button.text = "Touch:ON"
			if _mode_button.text.begins_with("EDIT"):
				_touch_controls.visible = true
		if not _touch_controls.visible:
			return
		if te.pressed:
			if _pad_retry.get_global_rect().has_point(te.position):
				restart_requested.emit()
				get_viewport().set_input_as_handled()
				return
			var act := _hit_touch_pad(te.position)
			if not act.is_empty():
				_active_touches[te.index] = act
				_sync_touch_state()
				get_viewport().set_input_as_handled()
		else:
			if _active_touches.has(te.index):
				_active_touches.erase(te.index)
				_sync_touch_state()
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _touch_controls.visible:
		var de := event as InputEventScreenDrag
		if _active_touches.has(de.index):
			var act := _hit_touch_pad(de.position)
			if not act.is_empty():
				_active_touches[de.index] = act
			else:
				_active_touches.erase(de.index)
			_sync_touch_state()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and _touch_controls.visible and not OS.has_feature("mobile"):
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _pad_retry.get_global_rect().has_point(mb.position):
					restart_requested.emit()
					get_viewport().set_input_as_handled()
					return
				var act := _hit_touch_pad(mb.position)
				if not act.is_empty():
					_mouse_pad_action = act
					_sync_touch_state()
					get_viewport().set_input_as_handled()
			elif not _mouse_pad_action.is_empty():
				_mouse_pad_action = ""
				_sync_touch_state()
				get_viewport().set_input_as_handled()


func is_modal_open() -> bool:
	return (
		_save_popup.visible
		or _load_popup.visible
		or _publish_popup.visible
		or _browse_popup.visible
		or _board_popup.visible
		or _score_popup.visible
		or _menu_popup.visible
		or (_tutorial != null and _tutorial.visible)
		or (_join_popup != null and _join_popup.visible)
	)


func _build_sound_button(hbox: HBoxContainer) -> void:
	_sound_button = Button.new()
	_sound_button.custom_minimum_size = Vector2(44, 40)
	_sound_button.focus_mode = Control.FOCUS_NONE
	_sound_button.tooltip_text = "Sound on/off"
	_sound_button.pressed.connect(func(): sound_toggle_requested.emit())
	_sound_icon = SpeakerIcon.new()
	_sound_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sound_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sound_button.add_child(_sound_icon)
	hbox.add_child(_sound_button)


func set_sound_muted(m: bool) -> void:
	if _sound_icon != null:
		_sound_icon.set("muted", m)
		_sound_icon.queue_redraw()


# Every button built so far gets a click sound.
func connect_click_sounds(cb: Callable) -> void:
	_click_cb = cb
	if _tutorial != null:
		_tutorial.set("click_sound", cb)
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button:
			(n as Button).pressed.connect(cb)
		for c in n.get_children():
			stack.append(c)


func start_tutorial() -> void:
	close_all_popups()
	if _tutorial == null:
		_tutorial = preload("res://scripts/tutorial.gd").new()
		_tutorial.set("ui", self)
		if _click_cb.is_valid():
			_tutorial.set("click_sound", _click_cb)
		add_child(_tutorial)
	_tutorial.call("start")


func get_bottom_bar_height() -> float:
	return -_bottom_bar.offset_top if _bottom_bar.visible else 0.0


func get_top_bar_height() -> float:
	return _mobile_bar_h if _is_mobile_layout else float(BAR_HEIGHT)


func is_point_over_bars(pos: Vector2) -> bool:
	if _top_bar != null and _top_bar.visible and _top_bar.get_global_rect().has_point(pos):
		return true
	if _bottom_bar != null and _bottom_bar.visible and _bottom_bar.get_global_rect().has_point(pos):
		return true
	return false


func _apply_responsive_scale() -> void:
	var win := Vector2(DisplayServer.window_get_size())
	if win.x <= 0.0 or win.y <= 0.0:
		return
	var is_touch := _show_touch_controls or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	var target_factor := 1.0
	var mobile := false
	if win.y > win.x:
		target_factor = clampf(1280.0 / 480.0, 1.0, 2.7)
		mobile = true
	elif is_touch and win.x < 1100.0:
		target_factor = 1.65
		mobile = true

	if not is_equal_approx(_last_scale_factor, target_factor):
		_last_scale_factor = target_factor
		get_tree().root.content_scale_factor = target_factor

	_set_mobile_layout(true)


func _set_mobile_layout(mobile: bool) -> void:
	_is_mobile_layout = mobile
	_update_tool_text()
	if _sound_button != null:
		_sound_button.get_parent().add_theme_constant_override("separation", 4 if mobile else 6)
		_sound_button.custom_minimum_size = Vector2(40 if mobile else 44, 40)
	_layout_touch_pads()
	_layout_cleared_banner()
	var desktop_only := [
		_mode_button, _save_button, _load_button, _publish_button, _browse_button,
		_board_button, _theme_button, _tool_button, _undo_button, _zoom_button, _full_button,
		_touch_toggle_button, _jump_lbl, _jump_slider, _jump_value_label,
		_clear_dots_button, _help_button, _team_button,
	]
	for ctrl in desktop_only:
		if ctrl != null:
			ctrl.visible = not mobile
	var mobile_only := [
		_mobile_design_btn, _mobile_publish_btn, _mobile_play_btn,
		_mobile_erase_btn, _mobile_browse_btn,
	]
	for ctrl in mobile_only:
		if ctrl != null:
			ctrl.visible = mobile
	_menu_button.visible = true # desktop too: extra options live in the Menu

	if mobile:
		# Phone landscape (~844x390 CSS) is short on height: slim both bars.
		var vp := get_viewport().get_visible_rect().size
		var new_sizes := feature_on("landscape")
		var landscape := new_sizes and vp.x > vp.y
		_mobile_bar_h = 48.0 if landscape else 56.0
		var btn_h := 38.0 if landscape else 44.0
		var pal_h := 36.0 if landscape else 46.0
		_top_bar.offset_bottom = _mobile_bar_h
		if new_sizes:
			_bottom_bar.offset_top = -(pal_h + (12.0 if landscape else 28.0))
			_palette_container.custom_minimum_size = Vector2(0, pal_h)
			_pal_scroll.custom_minimum_size = Vector2(0, pal_h)
			for pc in _palette_container.get_children():
				var pcb := pc as Button
				if pcb == null:
					continue
				var w := 44.0 if pcb.text.length() == 1 else (76.0 if landscape else 84.0)
				pcb.custom_minimum_size = Vector2(w, pal_h)
		for mb in mobile_only:
			if mb != null:
				mb.custom_minimum_size = Vector2(58, btn_h)
		_menu_button.custom_minimum_size = Vector2(56, btn_h)
		_coin_label.custom_minimum_size = Vector2(36, 0)
		_timer_label.custom_minimum_size = Vector2(62, 0)
		_timer_label.add_theme_font_size_override("font_size", 14)
		_coin_label.add_theme_font_size_override("font_size", 13)
		if _pal_scroll.get_parent() != _bottom_bar:
			_pal_scroll.reparent(_bottom_bar)
			_pal_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
			_pal_scroll.offset_left = 8
			_pal_scroll.offset_right = -8
			_pal_scroll.offset_top = 8
			_pal_scroll.offset_bottom = -8
		if new_sizes:
			_pal_scroll.offset_top = 6 if landscape else 8
			_pal_scroll.offset_bottom = -6 if landscape else -8
		_bottom_bar.visible = _mode_button.text.begins_with("PLAY")
	else:
		_top_bar.offset_bottom = BAR_HEIGHT
		_mode_button.text = "PLAY [Tab]" if _mode_button.text.begins_with("PLAY") else "EDIT [Tab]"
		_mode_button.custom_minimum_size = Vector2(112, 34)
		_tool_button.custom_minimum_size = Vector2(88, 36)
		_undo_button.custom_minimum_size = Vector2(56, 36)
		_coin_label.custom_minimum_size = Vector2(88, 0)
		if feature_on("landscape"):
			_palette_container.custom_minimum_size = Vector2(0, 46)
			_pal_scroll.custom_minimum_size = Vector2(0, 48)
			for pc in _palette_container.get_children():
				var pcb := pc as Button
				if pcb != null:
					pcb.custom_minimum_size = Vector2(44.0 if pcb.text.length() == 1 else 84.0, 46.0 if pcb.text.length() > 1 else 42.0)
		_timer_label.custom_minimum_size = Vector2(94, 0)
		_timer_label.add_theme_font_size_override("font_size", 19)
		_coin_label.add_theme_font_size_override("font_size", 16)
		if _pal_scroll.get_parent() != _top_vbox:
			_pal_scroll.reparent(_top_vbox)
		_bottom_bar.visible = false


func _build_ui() -> void:
	_top_bar = Panel.new()
	_top_bar.name = "TopBar"
	_top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bar.offset_bottom = BAR_HEIGHT
	_top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color(0.0, 0.0, 0.0, 0.82)
	_top_bar.add_theme_stylebox_override("panel", bar_style)
	add_child(_top_bar)

	_top_vbox = VBoxContainer.new()
	_top_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_top_vbox.offset_left = 8
	_top_vbox.offset_top = 4
	_top_vbox.offset_right = -8
	_top_vbox.offset_bottom = -4
	_top_vbox.add_theme_constant_override("separation", 4)
	_top_bar.add_child(_top_vbox)

	var top_scroll := ScrollContainer.new()
	top_scroll.custom_minimum_size = Vector2(0, 44)
	top_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_top_vbox.add_child(top_scroll)

	var hbox := HBoxContainer.new()
	hbox.custom_minimum_size = Vector2(0, 42)
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 6)
	top_scroll.add_child(hbox)

	_bottom_bar = Panel.new()
	_bottom_bar.name = "BottomPaletteBar"
	_bottom_bar.visible = false
	_bottom_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom_bar.offset_top = -74
	_bottom_bar.offset_bottom = 0
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bottom_bar.add_theme_stylebox_override("panel", bar_style)
	add_child(_bottom_bar)

	# Mode Toggle button
	_mode_button = Button.new()
	_mode_button.text = "PLAY [Tab]"
	_mode_button.custom_minimum_size = Vector2(112, 34)
	_mode_button.focus_mode = Control.FOCUS_NONE
	_mode_button.add_theme_font_size_override("font_size", 16)
	_mode_button.pressed.connect(func(): mode_toggle_requested.emit())
	hbox.add_child(_mode_button)

	# Mobile-only core buttons: Join, Publish, Play/Edit, Erase, Browse
	_mobile_design_btn = Button.new()
	_mobile_design_btn.text = "Join"
	_mobile_design_btn.visible = false
	_mobile_design_btn.focus_mode = Control.FOCUS_NONE
	_mobile_design_btn.add_theme_font_size_override("font_size", 14)
	_mobile_design_btn.pressed.connect(func(): join_requested.emit())
	hbox.add_child(_mobile_design_btn)

	_mobile_publish_btn = Button.new()
	_mobile_publish_btn.text = "Publish"
	_mobile_publish_btn.visible = false
	_mobile_publish_btn.focus_mode = Control.FOCUS_NONE
	_mobile_publish_btn.add_theme_font_size_override("font_size", 14)
	_mobile_publish_btn.pressed.connect(func(): publish_menu_requested.emit())
	hbox.add_child(_mobile_publish_btn)

	_mobile_play_btn = Button.new()
	_mobile_play_btn.text = "Play"
	_mobile_play_btn.visible = false
	_mobile_play_btn.focus_mode = Control.FOCUS_NONE
	_mobile_play_btn.add_theme_font_size_override("font_size", 14)
	_mobile_play_btn.pressed.connect(func(): mode_toggle_requested.emit())
	hbox.add_child(_mobile_play_btn)

	_mobile_erase_btn = Button.new()
	_mobile_erase_btn.text = "Erase"
	_mobile_erase_btn.visible = false
	_mobile_erase_btn.focus_mode = Control.FOCUS_NONE
	_mobile_erase_btn.add_theme_font_size_override("font_size", 14)
	_mobile_erase_btn.pressed.connect(func():
		if _mode_button.text.begins_with("EDIT"):
			mode_toggle_requested.emit()
		set_edit_tool(EditTool.DESIGN if _edit_tool == EditTool.ERASE else EditTool.ERASE)
	)
	hbox.add_child(_mobile_erase_btn)

	_mobile_browse_btn = Button.new()
	_mobile_browse_btn.text = "Browse"
	_mobile_browse_btn.visible = false
	_mobile_browse_btn.focus_mode = Control.FOCUS_NONE
	_mobile_browse_btn.add_theme_font_size_override("font_size", 14)
	_mobile_browse_btn.pressed.connect(func(): browse_requested.emit())
	hbox.add_child(_mobile_browse_btn)

	# Save & Load buttons
	_save_button = Button.new()
	_save_button.text = "Save"
	_save_button.custom_minimum_size = Vector2(56, 34)
	_save_button.focus_mode = Control.FOCUS_NONE
	_save_button.add_theme_font_size_override("font_size", 15)
	_save_button.pressed.connect(_open_save_popup)
	hbox.add_child(_save_button)

	_load_button = Button.new()
	_load_button.text = "Load"
	_load_button.custom_minimum_size = Vector2(56, 34)
	_load_button.focus_mode = Control.FOCUS_NONE
	_load_button.add_theme_font_size_override("font_size", 15)
	_load_button.pressed.connect(func(): load_menu_requested.emit())
	hbox.add_child(_load_button)

	_publish_button = Button.new()
	_publish_button.text = "Publish"
	_publish_button.custom_minimum_size = Vector2(70, 34)
	_publish_button.focus_mode = Control.FOCUS_NONE
	_publish_button.add_theme_font_size_override("font_size", 15)
	_publish_button.pressed.connect(func(): publish_menu_requested.emit())
	hbox.add_child(_publish_button)

	_browse_button = Button.new()
	_browse_button.text = "Browse"
	_browse_button.custom_minimum_size = Vector2(70, 34)
	_browse_button.focus_mode = Control.FOCUS_NONE
	_browse_button.add_theme_font_size_override("font_size", 15)
	_browse_button.pressed.connect(func(): browse_requested.emit())
	hbox.add_child(_browse_button)

	_board_button = Button.new()
	_board_button.text = "Board"
	_board_button.custom_minimum_size = Vector2(60, 34)
	_board_button.focus_mode = Control.FOCUS_NONE
	_board_button.add_theme_font_size_override("font_size", 15)
	_board_button.pressed.connect(func(): leaderboard_requested.emit(-1))
	hbox.add_child(_board_button)

	_theme_button = Button.new()
	_theme_button.text = "Theme: Meadow"
	_theme_button.custom_minimum_size = Vector2(122, 34)
	_theme_button.focus_mode = Control.FOCUS_NONE
	_theme_button.add_theme_font_size_override("font_size", 14)
	_theme_button.pressed.connect(func(): theme_cycle_requested.emit())
	hbox.add_child(_theme_button)

	_tool_button = Button.new()
	_tool_button.text = "Tool:Paint"
	_tool_button.custom_minimum_size = Vector2(88, 36)
	_tool_button.focus_mode = Control.FOCUS_NONE
	_tool_button.add_theme_font_size_override("font_size", 14)
	_tool_button.pressed.connect(_cycle_edit_tool)
	hbox.add_child(_tool_button)

	_undo_button = Button.new()
	_undo_button.text = "Undo"
	_undo_button.custom_minimum_size = Vector2(56, 36)
	_undo_button.focus_mode = Control.FOCUS_NONE
	_undo_button.add_theme_font_size_override("font_size", 14)
	_undo_button.pressed.connect(func(): undo_requested.emit())
	hbox.add_child(_undo_button)

	_zoom_button = Button.new()
	_zoom_button.text = "Zoom:1x"
	_zoom_button.custom_minimum_size = Vector2(72, 36)
	_zoom_button.focus_mode = Control.FOCUS_NONE
	_zoom_button.add_theme_font_size_override("font_size", 14)
	_zoom_button.pressed.connect(func(): editor_zoom_cycle_requested.emit())
	hbox.add_child(_zoom_button)

	_full_button = Button.new()
	_full_button.text = "Full"
	_full_button.custom_minimum_size = Vector2(48, 36)
	_full_button.focus_mode = Control.FOCUS_NONE
	_full_button.add_theme_font_size_override("font_size", 14)
	_full_button.pressed.connect(_on_fullscreen_pressed)
	hbox.add_child(_full_button)

	_touch_toggle_button = Button.new()
	_show_touch_controls = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	_touch_toggle_button.text = "Touch:ON" if _show_touch_controls else "Touch:OFF"
	_touch_toggle_button.custom_minimum_size = Vector2(84, 36)
	_touch_toggle_button.focus_mode = Control.FOCUS_NONE
	_touch_toggle_button.add_theme_font_size_override("font_size", 14)
	_touch_toggle_button.pressed.connect(_toggle_touch_controls)
	hbox.add_child(_touch_toggle_button)

	_menu_button = Button.new()
	_menu_button.text = "Menu"
	_menu_button.visible = false
	_menu_button.custom_minimum_size = Vector2(72, 44)
	_menu_button.focus_mode = Control.FOCUS_NONE
	_menu_button.add_theme_font_size_override("font_size", 16)
	_menu_button.pressed.connect(_open_mobile_menu)
	hbox.add_child(_menu_button)

	# Speaker / mute button (drawn icon, no font glyph needed)
	if juice_on("bar"):
		_build_sound_button(hbox)


	# Spacer
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	# Jump Height slider
	_jump_lbl = Label.new()
	_jump_lbl.text = "Jump:"
	_jump_lbl.add_theme_font_size_override("font_size", 15)
	_jump_lbl.add_theme_color_override("font_color", Color.WHITE)
	hbox.add_child(_jump_lbl)

	_jump_slider = HSlider.new()
	_jump_slider.min_value = 1.0
	_jump_slider.max_value = 8.0
	_jump_slider.step = 0.5
	_jump_slider.value = 3.0
	_jump_slider.custom_minimum_size = Vector2(82, 30)
	_jump_slider.focus_mode = Control.FOCUS_NONE
	_jump_slider.value_changed.connect(func(val: float):
		_update_jump_label(val)
		jump_height_changed.emit(val)
	)
	hbox.add_child(_jump_slider)

	_jump_value_label = Label.new()
	_jump_value_label.custom_minimum_size = Vector2(34, 0)
	_jump_value_label.add_theme_font_size_override("font_size", 15)
	_jump_value_label.add_theme_color_override("font_color", Color.WHITE)
	_update_jump_label(3.0)
	hbox.add_child(_jump_value_label)

	# Clear dots button
	_clear_dots_button = Button.new()
	_clear_dots_button.text = "Dots"
	_clear_dots_button.custom_minimum_size = Vector2(56, 34)
	_clear_dots_button.focus_mode = Control.FOCUS_NONE
	_clear_dots_button.add_theme_font_size_override("font_size", 15)
	_clear_dots_button.pressed.connect(func(): clear_dots_requested.emit())
	hbox.add_child(_clear_dots_button)

	_help_button = Button.new()
	_help_button.text = "Help"
	_help_button.custom_minimum_size = Vector2(56, 34)
	_help_button.focus_mode = Control.FOCUS_NONE
	_help_button.add_theme_font_size_override("font_size", 15)
	_help_button.pressed.connect(func(): tutorial_requested.emit())
	hbox.add_child(_help_button)
	hbox.move_child(_help_button, _mode_button.get_index() + 1)

	_team_button = Button.new()
	_team_button.text = "Team"
	_team_button.custom_minimum_size = Vector2(60, 34)
	_team_button.focus_mode = Control.FOCUS_NONE
	_team_button.add_theme_font_size_override("font_size", 15)
	_team_button.pressed.connect(func(): join_requested.emit())
	hbox.add_child(_team_button)
	hbox.move_child(_team_button, _help_button.get_index() + 1)

	# Coin counter label
	_coin_label = Label.new()
	_coin_label.text = "Coins: 0/3"
	_coin_label.custom_minimum_size = Vector2(88, 0)
	_coin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coin_label.add_theme_font_size_override("font_size", 16)
	_coin_label.add_theme_color_override("font_color", Color("#ffec27"))
	hbox.add_child(_coin_label)

	# Timer label
	_timer_label = Label.new()
	_timer_label.text = "00:00.00"
	_timer_label.custom_minimum_size = Vector2(94, 0)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.add_theme_font_size_override("font_size", 19)
	_timer_label.add_theme_color_override("font_color", Color.WHITE)
	hbox.add_child(_timer_label)

	# Palette buttons (row 2 on desktop, bottom bar on mobile)
	_pal_scroll = ScrollContainer.new()
	_pal_scroll.custom_minimum_size = Vector2(0, 48)
	_pal_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_pal_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_top_vbox.add_child(_pal_scroll)

	_palette_container = HBoxContainer.new()
	_palette_container.custom_minimum_size = Vector2(0, 46)
	_palette_container.add_theme_constant_override("separation", 6)
	_pal_scroll.add_child(_palette_container)

	# Budget counter at the start of the palette
	_budget_label = Label.new()
	_budget_label.custom_minimum_size = Vector2(78, 0)
	_budget_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_budget_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_budget_label.add_theme_font_size_override("font_size", 14)
	_budget_label.add_theme_color_override("font_color", Color("#ffec27"))
	_budget_label.text = "Budget\n%d" % Level.BUDGET
	_palette_container.add_child(_budget_label)

	var pieces := [
		["Ground", Level.Tile.GROUND, Color("#7e9c3a")],
		["Spikes", Level.Tile.SPIKES, Color("#c2c3c7")],
		["Spring", Level.Tile.SPRING, Color("#ffa300")],
		["Flag", Level.Tile.FLAG, Color("#00e436")],
		["Mover", Level.Tile.MOVER, Color("#29adff")],
		["Ice", Level.Tile.ICE, Color("#89d4f5")],
		["Switch", Level.Tile.SWITCH, Color("#ffec27")],
		["Gate", Level.Tile.GATE, Color("#ff004d")],
		["Coin", Level.Tile.COIN, Color("#ffec27")],
		["Walker", Level.Tile.WALKER, Color("#ff004d")],
		["Flyer", Level.Tile.FLYER, Color("#7e2553")],
	]

	for i in range(pieces.size()):
		var info: Array = pieces[i]
		var btn := Button.new()
		var cost := Level.cost_of(info[1])
		btn.text = info[0] if cost == 0 else "%s %d" % [info[0], cost]
		btn.set_meta("tile", info[1])
		btn.set_meta("cost", cost)
		btn.tooltip_text = "%s: costs %d of your %d budget points" % [info[0], cost, Level.BUDGET] if cost > 0 else "%s: free" % info[0]
		btn.custom_minimum_size = Vector2(84, 46)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.add_theme_font_size_override("font_size", 15)
		btn.set_meta("accent_color", info[2])
		var swatch := ColorRect.new()
		swatch.color = info[2]
		swatch.set_anchors_preset(Control.PRESET_TOP_WIDE)
		swatch.offset_left = 4
		swatch.offset_right = -4
		swatch.offset_top = 3
		swatch.offset_bottom = 8
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(swatch)
		var idx := i
		var tile_val: int = info[1]
		btn.pressed.connect(func():
			set_selected_piece(idx)
			piece_selected.emit(tile_val)
		)
		btn.gui_input.connect(func(ev: InputEvent):
			if btn.disabled:
				return
			if (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed):
				_dragging_palette_tile = tile_val
				_dragging_palette_idx = idx
				_palette_drag_active = false
				_palette_press_pos = btn.get_global_transform().origin + ev.position
		)
		_palette_container.add_child(btn)
		_palette_buttons.append(btn)

	var scroll_left := Button.new()
	scroll_left.text = "<"
	scroll_left.custom_minimum_size = Vector2(44, 42)
	scroll_left.focus_mode = Control.FOCUS_NONE
	scroll_left.add_theme_font_size_override("font_size", 18)
	scroll_left.pressed.connect(func(): editor_scroll_requested.emit(-480.0))
	_palette_container.add_child(scroll_left)

	var scroll_right := Button.new()
	scroll_right.text = ">"
	scroll_right.custom_minimum_size = Vector2(44, 42)
	scroll_right.focus_mode = Control.FOCUS_NONE
	scroll_right.add_theme_font_size_override("font_size", 18)
	scroll_right.pressed.connect(func(): editor_scroll_requested.emit(480.0))
	_palette_container.add_child(scroll_right)

	# Large centered CLEARED banner
	_cleared_banner = Label.new()
	_cleared_banner.visible = false
	_cleared_banner.set_anchors_preset(Control.PRESET_CENTER)
	_cleared_banner.offset_left = -520
	_cleared_banner.offset_right = 520
	_cleared_banner.offset_top = -90
	_cleared_banner.offset_bottom = 90
	_cleared_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cleared_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cleared_banner.add_theme_font_size_override("font_size", 52)
	_cleared_banner.add_theme_color_override("font_color", Color("#00e436"))
	_cleared_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_cleared_banner.add_theme_constant_override("outline_size", 10)
	add_child(_cleared_banner)

	# Portrait orientation hint
	_rotate_hint = Label.new()
	_rotate_hint.visible = false
	_rotate_hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_rotate_hint.offset_left = 12
	_rotate_hint.offset_right = -12
	_rotate_hint.offset_top = 60
	_rotate_hint.offset_bottom = 96
	_rotate_hint.text = "Turn phone sideways for best view"
	_rotate_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rotate_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rotate_hint.add_theme_font_size_override("font_size", 15)
	_rotate_hint.add_theme_color_override("font_color", Color("#ffec27"))
	_rotate_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_rotate_hint.add_theme_constant_override("outline_size", 5)
	add_child(_rotate_hint)

	# Toast message
	_toast_label = Label.new()
	_toast_label.visible = false
	_toast_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_label.offset_top = BAR_HEIGHT + 12
	_toast_label.offset_bottom = BAR_HEIGHT + 54
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 22)
	_toast_label.add_theme_color_override("font_color", Color("#ffec27"))
	_toast_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_toast_label.add_theme_constant_override("outline_size", 6)
	add_child(_toast_label)

	# Achievement popup banner
	_ach_panel = PanelContainer.new()
	_ach_panel.visible = false
	_ach_panel.position = Vector2(410, 628)
	_ach_panel.size = Vector2(460, 64)
	var ach_style := StyleBoxFlat.new()
	ach_style.bg_color = Color(0.08, 0.12, 0.22, 0.94)
	ach_style.border_width_left = 3
	ach_style.border_width_top = 3
	ach_style.border_width_right = 3
	ach_style.border_width_bottom = 3
	ach_style.border_color = Color("#ffec27")
	ach_style.corner_radius_top_left = 8
	ach_style.corner_radius_top_right = 8
	ach_style.corner_radius_bottom_left = 8
	ach_style.corner_radius_bottom_right = 8
	ach_style.content_margin_left = 14
	ach_style.content_margin_right = 14
	ach_style.content_margin_top = 8
	ach_style.content_margin_bottom = 8
	_ach_panel.add_theme_stylebox_override("panel", ach_style)
	add_child(_ach_panel)

	_ach_label = Label.new()
	_ach_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ach_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ach_label.add_theme_font_size_override("font_size", 18)
	_ach_label.add_theme_color_override("font_color", Color("#ffec27"))
	_ach_panel.add_child(_ach_label)

	# Off-screen Flag indicator
	_flag_indicator = FlagIndicator.new()
	_flag_indicator.visible = false
	add_child(_flag_indicator)

	# Mobile Touch Controls (Play mode)
	_build_touch_controls()


func _build_popups() -> void:
	var popup_style := StyleBoxFlat.new()
	popup_style.bg_color = Color(0.08, 0.10, 0.18, 0.96)
	popup_style.border_width_left = 3
	popup_style.border_width_top = 3
	popup_style.border_width_right = 3
	popup_style.border_width_bottom = 3
	popup_style.border_color = Color("#29adff")
	popup_style.corner_radius_top_left = 8
	popup_style.corner_radius_top_right = 8
	popup_style.corner_radius_bottom_left = 8
	popup_style.corner_radius_bottom_right = 8
	popup_style.content_margin_left = 20
	popup_style.content_margin_right = 20
	popup_style.content_margin_top = 18
	popup_style.content_margin_bottom = 18

	# Save Popup
	_save_popup = PanelContainer.new()
	_save_popup.visible = false
	_save_popup.set_anchors_preset(Control.PRESET_CENTER)
	_save_popup.offset_left = -205
	_save_popup.offset_right = 205
	_save_popup.offset_top = -95
	_save_popup.offset_bottom = 95
	_save_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_save_popup)

	var save_vbox := VBoxContainer.new()
	save_vbox.add_theme_constant_override("separation", 14)
	_save_popup.add_child(save_vbox)

	var save_title := Label.new()
	save_title.text = "Save Level for Competition"
	save_title.add_theme_font_size_override("font_size", 22)
	save_title.add_theme_color_override("font_color", Color.WHITE)
	save_vbox.add_child(save_title)

	_team_input = LineEdit.new()
	_team_input.placeholder_text = "Enter team name (e.g. TeamAlpha)"
	_team_input.add_theme_font_size_override("font_size", 22)
	_team_input.text_submitted.connect(func(txt: String):
		_confirm_save(txt)
	)
	save_vbox.add_child(_team_input)
	_hook_phone_text_input(_team_input, "Team name")

	var save_btns := HBoxContainer.new()
	save_btns.add_theme_constant_override("separation", 12)
	save_btns.alignment = BoxContainer.ALIGNMENT_END
	save_vbox.add_child(save_btns)

	var cancel_save := Button.new()
	cancel_save.text = "Cancel"
	cancel_save.add_theme_font_size_override("font_size", 20)
	cancel_save.pressed.connect(func(): _save_popup.visible = false)
	save_btns.add_child(cancel_save)

	var ok_save := Button.new()
	ok_save.text = "Save"
	ok_save.add_theme_font_size_override("font_size", 20)
	ok_save.pressed.connect(func(): _confirm_save(_team_input.text))
	save_btns.add_child(ok_save)

	# Load Popup
	_load_popup = PanelContainer.new()
	_load_popup.visible = false
	_load_popup.set_anchors_preset(Control.PRESET_CENTER)
	_load_popup.offset_left = -210
	_load_popup.offset_right = 210
	_load_popup.offset_top = -200
	_load_popup.offset_bottom = 200
	_load_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_load_popup)

	var load_vbox := VBoxContainer.new()
	load_vbox.add_theme_constant_override("separation", 12)
	_load_popup.add_child(load_vbox)

	var load_title := Label.new()
	load_title.text = "Load a Saved Level"
	load_title.add_theme_font_size_override("font_size", 22)
	load_title.add_theme_color_override("font_color", Color.WHITE)
	load_vbox.add_child(load_title)
	_add_close_header(load_vbox, load_title, _load_popup)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 260)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	load_vbox.add_child(scroll)

	_load_list = VBoxContainer.new()
	_load_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_load_list)
	_add_bottom_close(load_vbox, _load_popup)


	# Publish Popup
	_publish_popup = PanelContainer.new()
	_publish_popup.visible = false
	_publish_popup.set_anchors_preset(Control.PRESET_CENTER)
	_publish_popup.offset_left = -205
	_publish_popup.offset_right = 205
	_publish_popup.offset_top = -125
	_publish_popup.offset_bottom = 125
	_publish_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_publish_popup)

	var pub_vbox := VBoxContainer.new()
	pub_vbox.add_theme_constant_override("separation", 12)
	_publish_popup.add_child(pub_vbox)

	var pub_title := Label.new()
	pub_title.text = "Publish for all teams"
	pub_title.add_theme_font_size_override("font_size", 22)
	pub_title.add_theme_color_override("font_color", Color.WHITE)
	pub_vbox.add_child(pub_title)

	_pub_title_input = LineEdit.new()
	_pub_title_input.placeholder_text = "Level Title (e.g. Ice Gauntlet)"
	_pub_title_input.add_theme_font_size_override("font_size", 20)
	pub_vbox.add_child(_pub_title_input)
	_hook_phone_text_input(_pub_title_input, "Level title")

	_pub_author_input = LineEdit.new()
	_pub_author_input.placeholder_text = "Your Name / Team"
	_pub_author_input.add_theme_font_size_override("font_size", 20)
	pub_vbox.add_child(_pub_author_input)
	_hook_phone_text_input(_pub_author_input, "Your name / team")

	var pub_btns := HBoxContainer.new()
	pub_btns.add_theme_constant_override("separation", 12)
	pub_btns.alignment = BoxContainer.ALIGNMENT_END
	pub_vbox.add_child(pub_btns)

	var cancel_pub := Button.new()
	cancel_pub.text = "Cancel"
	cancel_pub.add_theme_font_size_override("font_size", 20)
	cancel_pub.pressed.connect(func(): _publish_popup.visible = false)
	pub_btns.add_child(cancel_pub)

	var ok_pub := Button.new()
	ok_pub.text = "Publish"
	ok_pub.add_theme_font_size_override("font_size", 20)
	ok_pub.pressed.connect(func():
		_publish_popup.visible = false
		publish_confirmed.emit(_pub_title_input.text, _pub_author_input.text)
	)
	pub_btns.add_child(ok_pub)

	# Community Browse Popup
	_browse_popup = PanelContainer.new()
	_browse_popup.visible = false
	_browse_popup.set_anchors_preset(Control.PRESET_CENTER)
	_browse_popup.offset_left = -220
	_browse_popup.offset_right = 220
	_browse_popup.offset_top = -220
	_browse_popup.offset_bottom = 220
	_browse_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_browse_popup)

	var br_vbox := VBoxContainer.new()
	br_vbox.add_theme_constant_override("separation", 12)
	_browse_popup.add_child(br_vbox)

	var br_title := Label.new()
	br_title.text = "Community Levels"
	br_title.add_theme_font_size_override("font_size", 22)
	br_title.add_theme_color_override("font_color", Color.WHITE)
	br_vbox.add_child(br_title)
	_browse_title = br_title
	_add_close_header(br_vbox, br_title, _browse_popup)

	var br_scroll := ScrollContainer.new()
	br_scroll.custom_minimum_size = Vector2(390, 300)
	br_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	br_vbox.add_child(br_scroll)

	_browse_list = VBoxContainer.new()
	_browse_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browse_list.add_theme_constant_override("separation", 8)
	br_scroll.add_child(_browse_list)
	_add_bottom_close(br_vbox, _browse_popup)


	# Leaderboard Popup
	_board_popup = PanelContainer.new()
	_board_popup.visible = false
	_board_popup.set_anchors_preset(Control.PRESET_CENTER)
	_board_popup.offset_left = -215
	_board_popup.offset_right = 215
	_board_popup.offset_top = -205
	_board_popup.offset_bottom = 205
	_board_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_board_popup)

	var bd_vbox := VBoxContainer.new()
	bd_vbox.add_theme_constant_override("separation", 10)
	_board_popup.add_child(bd_vbox)

	_board_title_label = Label.new()
	_board_title_label.text = "Leaderboard"
	_board_title_label.add_theme_font_size_override("font_size", 22)
	_board_title_label.add_theme_color_override("font_color", Color("#ffec27"))
	bd_vbox.add_child(_board_title_label)
	_add_close_header(bd_vbox, _board_title_label, _board_popup)

	var bd_scroll := ScrollContainer.new()
	bd_scroll.custom_minimum_size = Vector2(380, 280)
	bd_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	bd_vbox.add_child(bd_scroll)

	_board_list = VBoxContainer.new()
	_board_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_list.add_theme_constant_override("separation", 6)
	bd_scroll.add_child(_board_list)
	_add_bottom_close(bd_vbox, _board_popup)


	# Submit Score Name Popup
	_score_popup = PanelContainer.new()
	_score_popup.visible = false
	_score_popup.set_anchors_preset(Control.PRESET_CENTER)
	_score_popup.offset_left = -205
	_score_popup.offset_right = 205
	_score_popup.offset_top = -110
	_score_popup.offset_bottom = 110
	_score_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_score_popup)

	var sc_vbox := VBoxContainer.new()
	sc_vbox.add_theme_constant_override("separation", 12)
	_score_popup.add_child(sc_vbox)

	_score_summary_label = Label.new()
	_score_summary_label.text = "Submit Score to Leaderboard"
	_score_summary_label.add_theme_font_size_override("font_size", 20)
	_score_summary_label.add_theme_color_override("font_color", Color("#00e436"))
	sc_vbox.add_child(_score_summary_label)

	_score_name_input = LineEdit.new()
	_score_name_input.placeholder_text = "Enter your name"
	_score_name_input.add_theme_font_size_override("font_size", 20)
	_score_name_input.text_submitted.connect(func(txt: String):
		_score_popup.visible = false
		score_name_submitted.emit(txt)
	)
	sc_vbox.add_child(_score_name_input)
	_hook_phone_text_input(_score_name_input, "Your name")

	var sc_btns := HBoxContainer.new()
	sc_btns.add_theme_constant_override("separation", 12)
	sc_btns.alignment = BoxContainer.ALIGNMENT_END
	sc_vbox.add_child(sc_btns)

	var skip_sc := Button.new()
	skip_sc.text = "Skip"
	skip_sc.add_theme_font_size_override("font_size", 20)
	skip_sc.pressed.connect(func(): _score_popup.visible = false)
	sc_btns.add_child(skip_sc)

	var ok_sc := Button.new()
	ok_sc.text = "Submit"
	ok_sc.add_theme_font_size_override("font_size", 20)
	ok_sc.pressed.connect(func():
		_score_popup.visible = false
		score_name_submitted.emit(_score_name_input.text)
	)
	sc_btns.add_child(ok_sc)

	# Join the Workshop popup (team name + session code)
	_join_popup = PanelContainer.new()
	_join_popup.visible = false
	_join_popup.set_anchors_preset(Control.PRESET_CENTER)
	_join_popup.offset_left = -205
	_join_popup.offset_right = 205
	_join_popup.offset_top = -150
	_join_popup.offset_bottom = 150
	_join_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_join_popup)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 10)
	_join_popup.add_child(jv)
	var jt := Label.new()
	jt.text = "Join the Workshop"
	jt.add_theme_font_size_override("font_size", 22)
	jt.add_theme_color_override("font_color", Color("#ffec27"))
	jv.add_child(jt)
	_add_close_header(jv, jt, _join_popup)
	var jh := Label.new()
	jh.text = "Enter an appropriate team name and select your session."
	jh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	jh.custom_minimum_size = Vector2(360, 0)
	jh.add_theme_font_size_override("font_size", 15)
	jh.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	jv.add_child(jh)
	_join_team_input = LineEdit.new()
	_join_team_input.placeholder_text = "Team name (e.g. Red Rockets)"
	_join_team_input.max_length = 24
	_join_team_input.add_theme_font_size_override("font_size", 20)
	jv.add_child(_join_team_input)
	_hook_phone_text_input(_join_team_input, "Team name")
	_join_session_dropdown = OptionButton.new()
	_join_session_dropdown.custom_minimum_size = Vector2(0, 44)
	_join_session_dropdown.add_theme_font_size_override("font_size", 20)
	_join_session_dropdown.add_item("Loading sessions...")
	_join_session_dropdown.set_item_disabled(0, true)
	jv.add_child(_join_session_dropdown)
	_join_note = Label.new()
	_join_note.add_theme_font_size_override("font_size", 14)
	_join_note.add_theme_color_override("font_color", Color("#ff77a8"))
	jv.add_child(_join_note)
	var jb := HBoxContainer.new()
	jb.alignment = BoxContainer.ALIGNMENT_END
	jv.add_child(jb)
	var join_ok := Button.new()
	join_ok.text = "Join"
	join_ok.custom_minimum_size = Vector2(110, 44)
	join_ok.add_theme_font_size_override("font_size", 20)
	join_ok.pressed.connect(func():
		var team := _join_team_input.text.strip_edges()
		var code := ""
		if _join_session_dropdown.selected >= 0 and not _join_session_dropdown.is_item_disabled(_join_session_dropdown.selected):
			code = clean_session_code(_join_session_dropdown.get_item_text(_join_session_dropdown.selected))
		if team.is_empty() or code.is_empty():
			_join_note.text = "Please enter your team name and select a session."
			return
		if is_inappropriate_name(team):
			_join_note.text = "Please choose an appropriate team name."
			return
		_join_popup.visible = false
		join_submitted.emit(team, code)
	)
	jb.add_child(join_ok)

	# Mobile Menu Popup
	_menu_popup = PanelContainer.new()
	_menu_popup.visible = false
	_menu_popup.set_anchors_preset(Control.PRESET_CENTER)
	_menu_popup.offset_left = -195
	_menu_popup.offset_right = 195
	_menu_popup.offset_top = -220
	_menu_popup.offset_bottom = 220
	_menu_popup.add_theme_stylebox_override("panel", popup_style)
	add_child(_menu_popup)

	var menu_vbox := VBoxContainer.new()
	menu_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_vbox.add_theme_constant_override("separation", 8)
	_menu_popup.add_child(menu_vbox)

	var menu_hdr := HBoxContainer.new()
	menu_vbox.add_child(menu_hdr)
	var menu_title := Label.new()
	_menu_title = menu_title
	menu_title.text = "Workshop Menu"
	menu_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_title.add_theme_font_size_override("font_size", 20)
	menu_title.add_theme_color_override("font_color", Color("#ffec27"))
	menu_hdr.add_child(menu_title)
	var menu_x := Button.new()
	menu_x.text = "X"
	menu_x.custom_minimum_size = Vector2(44, 40)
	menu_x.add_theme_font_size_override("font_size", 18)
	menu_x.pressed.connect(func(): _menu_popup.visible = false)
	menu_hdr.add_child(menu_x)

	var menu_scroll := ScrollContainer.new()
	menu_scroll.custom_minimum_size = Vector2(350, 340)
	menu_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	menu_vbox.add_child(menu_scroll)

	var menu_list := VBoxContainer.new()
	menu_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_list.add_theme_constant_override("separation", 8)
	menu_scroll.add_child(menu_list)

	_add_menu_btn(menu_list, "How to Play", func(): _menu_popup.visible = false; tutorial_requested.emit())
	_add_menu_btn(menu_list, "Team & Session", func(): _menu_popup.visible = false; join_requested.emit())
	_add_menu_btn(menu_list, "New Empty Level", func(): _menu_popup.visible = false; new_level_requested.emit())
	_guide_menu_btn = _add_menu_btn(menu_list, "4-Step Guide: OFF", func(): _menu_popup.visible = false; guide_toggle_requested.emit())
	_add_menu_btn(menu_list, "Example Level: Springs", func(): _menu_popup.visible = false; lesson_requested.emit("Springs"))
	_add_menu_btn(menu_list, "Example Level: Enemies", func(): _menu_popup.visible = false; lesson_requested.emit("Enemies"))
	_add_menu_btn(menu_list, "Final Test (Springs + Enemies)", func(): _menu_popup.visible = false; lesson_requested.emit("Final Test"))
	_add_menu_btn(menu_list, "Browse Levels", func(): _menu_popup.visible = false; browse_requested.emit())
	_add_menu_btn(menu_list, "Publish (share with all teams)", func(): _menu_popup.visible = false; publish_menu_requested.emit())
	_add_menu_btn(menu_list, "Leaderboard", func(): _menu_popup.visible = false; leaderboard_requested.emit(-1))
	_add_menu_btn(menu_list, "Save Local", func(): _menu_popup.visible = false; _open_save_popup())
	_add_menu_btn(menu_list, "Load Local", func(): _menu_popup.visible = false; load_menu_requested.emit())
	_menu_theme_btn = _add_menu_btn(menu_list, "Theme: Meadow", func(): _menu_popup.visible = false; theme_cycle_requested.emit())
	_menu_zoom_btn = _add_menu_btn(menu_list, "Zoom: 1x", func(): _menu_popup.visible = false; editor_zoom_cycle_requested.emit())

	var jump_row := HBoxContainer.new()
	jump_row.add_theme_constant_override("separation", 8)
	menu_list.add_child(jump_row)
	var j_minus := Button.new()
	j_minus.text = "Jump -"
	j_minus.custom_minimum_size = Vector2(100, 42)
	j_minus.mouse_filter = Control.MOUSE_FILTER_PASS
	j_minus.add_theme_font_size_override("font_size", 18)
	j_minus.pressed.connect(func():
		var nv := clampf(_jump_slider.value - 0.5, 1.0, 8.0)
		_jump_slider.value = nv
	)
	jump_row.add_child(j_minus)
	_menu_jump_lbl = Label.new()
	_menu_jump_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_jump_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_jump_lbl.text = "Jump: 3t"
	_menu_jump_lbl.add_theme_font_size_override("font_size", 18)
	jump_row.add_child(_menu_jump_lbl)
	var j_plus := Button.new()
	j_plus.text = "Jump +"
	j_plus.custom_minimum_size = Vector2(100, 42)
	j_plus.mouse_filter = Control.MOUSE_FILTER_PASS
	j_plus.add_theme_font_size_override("font_size", 18)
	j_plus.pressed.connect(func():
		var nv := clampf(_jump_slider.value + 0.5, 1.0, 8.0)
		_jump_slider.value = nv
	)
	jump_row.add_child(j_plus)

	_add_menu_btn(menu_list, "Undo", func(): _menu_popup.visible = false; undo_requested.emit())
	_add_menu_btn(menu_list, "Clear Death Dots", func(): _menu_popup.visible = false; clear_dots_requested.emit())
	_menu_swap_touch_btn = _add_menu_btn(menu_list, "Accessibility: Arrows Left / Jump Right", func(): _toggle_swap_touch_controls())
	_add_menu_btn(menu_list, "Fullscreen", func(): _menu_popup.visible = false; _on_fullscreen_pressed())


func _is_web_touch() -> bool:
	return OS.has_feature("web") and (DisplayServer.is_touchscreen_available() or OS.has_feature("web_ios") or OS.has_feature("web_android"))


# On phones, tapping a text box opens the browser's own text prompt (which
# always brings up the phone keyboard) and copies the answer into the box.
func _hook_phone_text_input(le: LineEdit, question: String) -> void:
	le.gui_input.connect(func(ev: InputEvent):
		if not _is_web_touch() or not le.editable:
			return
		var mb := ev as InputEventMouseButton
		if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		le.accept_event()
		le.release_focus()
		_open_html_text_box(le, question)
	)


# A real web-page text box laid over the game. Tapping it opens the phone
# keyboard (the game canvas itself can't). Polled in _process for the answer.
const _ASK_JS := """
if (!window.lrAsk) {
  window.lrAsk = function (q, v) {
    var old = document.getElementById('lr-ask'); if (old) old.remove();
    window.lrAskState = 'open'; window.lrAskValue = '';
    var o = document.createElement('div'); o.id = 'lr-ask';
    o.style.cssText = 'position:fixed;left:0;top:0;right:0;bottom:0;z-index:99999;background:rgba(0,0,0,.6);display:flex;align-items:flex-start;justify-content:center;padding-top:12vh;font-family:sans-serif;touch-action:manipulation;';
    var b = document.createElement('div');
    b.style.cssText = 'background:#151a2e;border:3px solid #29adff;border-radius:12px;padding:18px;width:86vw;max-width:440px;box-sizing:border-box;color:#fff;';
    var l = document.createElement('div'); l.textContent = q;
    l.style.cssText = 'font-size:22px;margin-bottom:6px;color:#ffec27;';
    var h = document.createElement('div'); h.textContent = 'Tap the box below to type';
    h.style.cssText = 'font-size:14px;margin-bottom:10px;color:#aab;';
    var i = document.createElement('input'); i.type = 'text'; i.value = v || ''; i.maxLength = 40;
    i.setAttribute('autocomplete', 'off'); i.setAttribute('autocapitalize', 'words');
    i.style.cssText = 'width:100%;box-sizing:border-box;font-size:20px;padding:14px;border-radius:8px;border:2px solid #fff;background:#000;color:#fff;outline:none;';
    var row = document.createElement('div');
    row.style.cssText = 'display:flex;gap:12px;margin-top:16px;justify-content:flex-end;';
    function mk(t, bg) { var x = document.createElement('button'); x.textContent = t;
      x.style.cssText = 'font-size:20px;padding:12px 22px;border-radius:8px;border:0;color:#fff;background:' + bg + ';'; return x; }
    var c = mk('Cancel', '#444'), k = mk('OK', '#00a83a');
    function done(st) { window.lrAskValue = i.value; window.lrAskState = st; i.blur(); o.remove();
      var cv = document.querySelector('canvas'); if (cv) cv.focus(); }
    c.addEventListener('click', function () { done('cancel'); });
    k.addEventListener('click', function () { done('done'); });
    i.addEventListener('keydown', function (e) { e.stopPropagation(); if (e.key === 'Enter') done('done'); });
    i.addEventListener('keyup', function (e) { e.stopPropagation(); });
    row.appendChild(c); row.appendChild(k);
    b.appendChild(l); b.appendChild(h); b.appendChild(i); b.appendChild(row);
    o.appendChild(b); document.body.appendChild(o);
    setTimeout(function () { i.focus(); }, 60);
  };
}
"""

var _ask_target: LineEdit = null


func _open_html_text_box(le: LineEdit, question: String) -> void:
	JavaScriptBridge.eval(_ASK_JS, true)
	JavaScriptBridge.eval("window.lrAsk(%s, %s)" % [JSON.stringify(question), JSON.stringify(le.text)], true)
	_ask_target = le


func _poll_html_text_box() -> void:
	if _ask_target == null:
		return
	var st := str(JavaScriptBridge.eval("window.lrAskState || ''", true))
	if st == "open":
		return
	if st == "done":
		_ask_target.text = str(JavaScriptBridge.eval("window.lrAskValue || ''", true)).strip_edges().left(40)
	_ask_target = null


func _focus_text_input(le: LineEdit) -> void:
	if not _is_web_touch():
		le.grab_focus()


func _add_bottom_close(vbox: VBoxContainer, popup: Control) -> void:
	# Original layout: a Close button under the list.
	if feature_on("x"):
		return
	var b := Button.new()
	b.text = "Close"
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(func(): popup.visible = false)
	vbox.add_child(b)


func _add_close_header(vbox: VBoxContainer, title: Label, popup: Control) -> void:
	# Wraps an already-added title label in a header row with a top-right X.
	if not feature_on("x"):
		return
	var hdr := HBoxContainer.new()
	var idx := title.get_index()
	vbox.remove_child(title)
	vbox.add_child(hdr)
	vbox.move_child(hdr, idx)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	hdr.add_child(title)
	var x_btn := Button.new()
	x_btn.text = "X"
	x_btn.custom_minimum_size = Vector2(44, 40)
	x_btn.focus_mode = Control.FOCUS_NONE
	x_btn.add_theme_font_size_override("font_size", 18)
	x_btn.pressed.connect(func(): popup.visible = false)
	hdr.add_child(x_btn)


func _add_menu_btn(parent: VBoxContainer, txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 44)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _open_mobile_menu() -> void:
	close_all_popups()
	_menu_popup.visible = true


func _open_save_popup() -> void:
	_load_popup.visible = false
	_save_popup.visible = true
	_team_input.text = ""
	_focus_text_input(_team_input)


func _confirm_save(team_name: String) -> void:
	_save_popup.visible = false
	save_level_requested.emit(team_name)


func show_load_popup(files: Array[String]) -> void:
	_save_popup.visible = false
	for child in _load_list.get_children():
		child.queue_free()

	var premade_btn := Button.new()
	premade_btn.text = "Pre-made Demo Level"
	premade_btn.custom_minimum_size = Vector2(0, 42)
	premade_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	premade_btn.add_theme_font_size_override("font_size", 20)
	premade_btn.pressed.connect(func():
		_load_popup.visible = false
		load_level_requested.emit("__PREMADE__")
	)
	_load_list.add_child(premade_btn)

	for fname in files:
		var btn := Button.new()
		btn.text = fname.get_basename()
		btn.custom_minimum_size = Vector2(0, 42)
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.add_theme_font_size_override("font_size", 20)
		var file_key := fname
		btn.pressed.connect(func():
			_load_popup.visible = false
			load_level_requested.emit(file_key)
		)
		_load_list.add_child(btn)

	_load_popup.visible = true


func close_all_popups() -> void:
	if _join_popup != null:
		_join_popup.visible = false
	_save_popup.visible = false
	_load_popup.visible = false
	_publish_popup.visible = false
	_browse_popup.visible = false
	_board_popup.visible = false
	_score_popup.visible = false
	_menu_popup.visible = false


static func clean_session_code(raw: String) -> String:
	var out := ""
	for ch in raw.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out.left(16)


func set_available_sessions(sessions: Array) -> void:
	_available_sessions = sessions.duplicate()
	if _join_session_dropdown == null:
		return
	_join_session_dropdown.clear()
	var list: Array[String] = []
	for s in sessions:
		var c := clean_session_code(str(s))
		if not c.is_empty() and not list.has(c):
			list.append(c)
	if not _pending_session_code.is_empty() and not list.has(_pending_session_code):
		list.append(_pending_session_code)
	if list.is_empty():
		_join_session_dropdown.add_item("No active sessions (ask host to open /display)")
		_join_session_dropdown.set_item_disabled(0, true)
		return
	var sel := 0
	for i in range(list.size()):
		_join_session_dropdown.add_item(list[i])
		if list[i] == _pending_session_code:
			sel = i
	_join_session_dropdown.select(sel)


func show_join_popup(team: String, code: String, note: String = "", mandatory: bool = false) -> void:
	close_all_popups()
	_join_team_input.text = team
	_pending_session_code = clean_session_code(code)
	set_available_sessions(_available_sessions)
	_join_note.text = note
	var hdr := _join_popup.get_child(0).get_child(0)
	if hdr is HBoxContainer and hdr.get_child_count() > 1:
		var close_btn := hdr.get_child(hdr.get_child_count() - 1)
		if close_btn is Button:
			close_btn.visible = not mandatory
	_join_popup.visible = true


static func is_inappropriate_name(raw: String) -> bool:
	var s := raw.strip_edges()
	if s.is_empty():
		return true
	var ef := s.to_lower().replace("@", "a").replace("4", "a").replace("1", "i").replace("!", "i").replace("0", "o").replace("$", "s").replace("5", "s").replace("8", "b")
	var ef_clean := ""
	for ch in ef:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			ef_clean += ch
	var bad_ef := [
		"fuck", "fck", "fuk", "shit", "bitch", "btch", "asshole", "bastard",
		"dick", "cock", "pussy", "whore", "slut", "cunt", "nigger", "nigga",
		"faggot", "retard", "porn", "sex", "nazi", "hitler", "rape",
		"kosom", "kossom", "kosomak", "kosomk", "kossomak", "sharmoot", "sharmot",
		"shrmot", "shrmoot", "khawal", "5awal", "a7a", "a7eh", "metnak", "mtnak",
		"manyouk", "manyak", "manyaka", "zebb", "zebi", "zbi", "teez", "tiz",
		"3ars", "labwa", "wes5", "weskha", "ebnelkalb", "ibnelkalb",
		"ya5ty", "kalb", "7omar", "hmar", "kesem", "ksem", "zobr", "zobry",
		"nayek", "mnayek", "sharmouta", "gahba", "kahba", "qa7ba",
	]
	for w in bad_ef:
		if ef_clean.contains(w):
			return true
	var ar_clean := s.replace(" ", "").replace("أ", "ا").replace("إ", "ا").replace("آ", "ا").replace("ة", "ه").replace("ى", "ي")
	var bad_ar := [
		"كس", "كسم", "كسمك", "شرموط", "شرموطه", "خول", "متناك", "منيك",
		"منيوك", "زب", "زبي", "طيز", "عرص", "وسخ", "وسخه", "قحبه",
		"كلب", "حمار", "احا", "يلعن", "ابنالكلب", "نيك", "لبوه",
	]
	for w in bad_ar:
		if ar_clean.contains(w):
			return true
	return false


func set_guide_state(on: bool) -> void:
	if _guide_menu_btn != null:
		_guide_menu_btn.text = "4-Step Guide: %s" % ("ON" if on else "OFF")


# Big banner when the player enters a new step zone of a guided level.
func show_step_banner(title: String, text: String, col: Color) -> void:
	if _step_banner == null:
		_step_banner = PanelContainer.new()
		_step_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.06, 0.08, 0.16, 0.88)
		st.set_border_width_all(3)
		st.set_corner_radius_all(10)
		st.set_content_margin_all(12)
		_step_banner.add_theme_stylebox_override("panel", st)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_step_banner.add_child(v)
		_step_title = Label.new()
		_step_title.add_theme_font_size_override("font_size", 28)
		_step_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_step_title)
		_step_text = Label.new()
		_step_text.add_theme_font_size_override("font_size", 17)
		_step_text.add_theme_color_override("font_color", Color.WHITE)
		_step_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_step_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(_step_text)
		add_child(_step_banner)
	var vp := get_viewport().get_visible_rect().size
	var w := minf(560.0, vp.x - 24.0)
	_step_text.custom_minimum_size = Vector2(w - 24.0, 0)
	_step_title.text = title
	_step_title.add_theme_color_override("font_color", col)
	(_step_banner.get_theme_stylebox("panel") as StyleBoxFlat).border_color = col
	_step_text.text = text
	_step_banner.size = Vector2(w, 0)
	_step_banner.reset_size()
	_step_banner.position = Vector2((vp.x - w) * 0.5, get_top_bar_height() + 12.0)
	_step_banner.modulate.a = 1.0
	_step_banner.visible = true
	_step_timer = 4.0


func hide_step_banner() -> void:
	_step_timer = 0.0
	if _step_banner != null:
		_step_banner.visible = false


func set_team_session(team: String, code: String) -> void:
	if _menu_title != null:
		_menu_title.text = ("%s  ·  %s" % [team, code]) if not team.is_empty() else "Workshop Menu"
	if _team_button != null:
		_team_button.text = "Team"
		_team_button.tooltip_text = ("%s  ·  %s" % [team, code]) if not team.is_empty() else "Join a session"


func show_publish_popup(default_author: String, lock_author: bool = false) -> void:
	close_all_popups()
	_pub_title_input.text = ""
	_pub_author_input.text = default_author
	# In a workshop session the level is published under the joined team.
	_pub_author_input.editable = not lock_author
	_publish_popup.visible = true
	_focus_text_input(_pub_title_input)


func show_browse_popup(levels: Array, header: String = "", my_team: String = "") -> void:
	close_all_popups()
	if _browse_title != null:
		_browse_title.text = header if not header.is_empty() else "Community Levels"
	for child in _browse_list.get_children():
		child.queue_free()
	if levels.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No levels in this session yet. Be the first to Publish!"
		empty_lbl.add_theme_font_size_override("font_size", 18)
		empty_lbl.add_theme_color_override("font_color", Color.WHITE)
		_browse_list.add_child(empty_lbl)
	for lvl in levels:
		if not (lvl is Dictionary):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var best_str := "No runs yet"
		if lvl.get("best_net_time", null) != null:
			best_str = "Best %s (%s)" % [format_time(float(lvl["best_net_time"])), str(lvl.get("best_player", ""))]
		var lbl := Label.new()
		var author := str(lvl.get("author", "Anon"))
		var mine := not my_team.is_empty() and author.strip_edges().to_lower() == my_team.strip_edges().to_lower()
		lbl.text = "%s by %s%s\n%s" % [
			str(lvl.get("title", "Untitled")),
			author,
			"  (your team)" if mine else "",
			best_str,
		]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(200, 0)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Color("#ffec27") if mine else Color.WHITE)
		row.add_child(lbl)

		var lid := int(lvl.get("id", 0))
		var play_btn := Button.new()
		play_btn.text = "Play"
		play_btn.custom_minimum_size = Vector2(72, 34)
		play_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		play_btn.add_theme_font_size_override("font_size", 16)
		play_btn.pressed.connect(func():
			_browse_popup.visible = false
			online_level_requested.emit(lid)
		)
		row.add_child(play_btn)

		var bd_btn := Button.new()
		bd_btn.text = "Board"
		bd_btn.custom_minimum_size = Vector2(76, 34)
		bd_btn.mouse_filter = Control.MOUSE_FILTER_PASS
		bd_btn.add_theme_font_size_override("font_size", 16)
		bd_btn.pressed.connect(func():
			_browse_popup.visible = false
			leaderboard_requested.emit(lid)
		)
		row.add_child(bd_btn)
		_browse_list.add_child(row)
	_browse_popup.visible = true


func show_leaderboard_popup(title: String, scores: Array) -> void:
	close_all_popups()
	_board_title_label.text = "Leaderboard — %s" % title
	for child in _board_list.get_children():
		child.queue_free()
	if scores.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "No scores submitted yet."
		empty_lbl.add_theme_font_size_override("font_size", 18)
		empty_lbl.add_theme_color_override("font_color", Color.WHITE)
		_board_list.add_child(empty_lbl)
	for i in range(scores.size()):
		var s: Dictionary = scores[i]
		var lbl := Label.new()
		lbl.text = "#%d  %s   —   Net %s   (Time %s, %d/%d Coins)" % [
			i + 1,
			str(s.get("player", "Anon")),
			format_time(float(s.get("net_time", 0.0))),
			format_time(float(s.get("raw_time", 0.0))),
			int(s.get("coins", 0)),
			int(s.get("total_coins", 0)),
		]
		lbl.add_theme_font_size_override("font_size", 17)
		lbl.add_theme_color_override("font_color", Color("#ffec27") if i == 0 else Color.WHITE)
		_board_list.add_child(lbl)
	_board_popup.visible = true


func show_score_popup(summary: String, default_name: String) -> void:
	close_all_popups()
	_score_summary_label.text = summary
	_score_name_input.text = default_name
	_score_popup.visible = true
	_focus_text_input(_score_name_input)


func show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_timer = 2.0


func set_jump_slider_value(tiles: float) -> void:
	_jump_slider.set_value_no_signal(tiles)
	_update_jump_label(tiles)


func _update_jump_label(val: float) -> void:
	var txt := "%dt" % int(roundf(val)) if is_equal_approx(val, roundf(val)) else "%.1ft" % val
	_jump_value_label.text = txt
	if _menu_jump_lbl != null:
		_menu_jump_lbl.text = "Jump: %s" % txt


# Points left from the design budget; unaffordable tiles fade out.
func set_budget(used: int, budget: int) -> void:
	var left := budget - used
	if _budget_label != null:
		_budget_label.text = "Budget\n%d left" % left
		_budget_label.add_theme_color_override("font_color", Color("#ffec27") if left > 10 else Color("#ff004d"))
	for b in _palette_buttons:
		var c: int = b.get_meta("cost", 0)
		b.modulate.a = 0.38 if c > left else 1.0


func set_selected_piece(index: int) -> void:
	_selected_index = index
	for i in range(_palette_buttons.size()):
		var btn := _palette_buttons[i]
		var accent: Color = btn.get_meta("accent_color")
		var style := StyleBoxFlat.new()
		style.corner_radius_top_left = 4
		style.corner_radius_top_right = 4
		style.corner_radius_bottom_left = 4
		style.corner_radius_bottom_right = 4
		if i == index:
			style.bg_color = Color(accent.r * 0.45, accent.g * 0.45, accent.b * 0.45, 0.95)
			style.border_width_left = 3
			style.border_width_top = 3
			style.border_width_right = 3
			style.border_width_bottom = 3
			style.border_color = accent
		else:
			style.bg_color = Color(0.15, 0.15, 0.2, 0.85)
			style.border_width_left = 1
			style.border_width_top = 1
			style.border_width_right = 1
			style.border_width_bottom = 1
			style.border_color = Color(0.4, 0.4, 0.5, 0.6)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)


func set_edit_mode(is_edit: bool) -> void:
	if _is_mobile_layout:
		_mode_button.text = "PLAY" if is_edit else "EDIT"
	else:
		_mode_button.text = "PLAY [Tab]" if is_edit else "EDIT [Tab]"
	if _mobile_play_btn != null:
		_mobile_play_btn.text = "Play" if is_edit else "Edit"
	_theme_button.disabled = not is_edit
	_tool_button.disabled = not is_edit
	_undo_button.disabled = not is_edit
	_zoom_button.disabled = not is_edit
	_palette_container.modulate.a = 1.0 if is_edit else 0.4
	for btn in _palette_buttons:
		btn.disabled = not is_edit
	if _is_mobile_layout:
		_bottom_bar.visible = is_edit
	_touch_controls.visible = (not is_edit) and _show_touch_controls
	if is_edit:
		_active_touches.clear()
		_mouse_pad_action = ""
		_touch_left = false
		_touch_right = false
		_touch_jump = false
		touch_input_changed.emit(false, false, false)


func get_edit_tool() -> int:
	return _edit_tool


func set_editor_zoom_label(zoom_val: float) -> void:
	var txt := "Zoom:%dx" % int(roundf(zoom_val)) if is_equal_approx(zoom_val, roundf(zoom_val)) else "Zoom:%.1fx" % zoom_val
	_zoom_button.text = txt
	if _menu_zoom_btn != null:
		_menu_zoom_btn.text = txt


func set_edit_tool(tool_id: int) -> void:
	_edit_tool = clampi(tool_id, 0, 1)
	_update_tool_text()


func _cycle_edit_tool() -> void:
	_edit_tool = (_edit_tool + 1) % 2
	_update_tool_text()


func _update_tool_text() -> void:
	var names := ["Design", "Erase"]
	var n: String = names[_edit_tool]
	_tool_button.text = n if (_is_mobile_layout and _sound_button != null) else "Tool:" + n
	if _mobile_erase_btn != null:
		_mobile_erase_btn.text = "Erase*" if _edit_tool == EditTool.ERASE else "Erase"


func _on_fullscreen_pressed() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""
			(function(){
				var el = document.documentElement;
				var rfs = el.requestFullscreen || el.webkitRequestFullscreen;
				if (rfs && !document.fullscreenElement) {
					Promise.resolve(rfs.call(el)).then(function(){
						if (screen.orientation && screen.orientation.lock) {
							screen.orientation.lock('landscape').catch(function(){});
						}
					}).catch(function(){});
				} else if (document.exitFullscreen && document.fullscreenElement) {
					document.exitFullscreen();
				}
			})();
		""", true)
	else:
		var m := DisplayServer.window_get_mode()
		if m == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _toggle_touch_controls() -> void:
	_show_touch_controls = not _show_touch_controls
	_touch_toggle_button.text = "Touch:ON" if _show_touch_controls else "Touch:OFF"
	if _mode_button.text.begins_with("EDIT"):
		_touch_controls.visible = _show_touch_controls


func _build_touch_controls() -> void:
	_touch_controls = Control.new()
	_touch_controls.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_controls.visible = false
	add_child(_touch_controls)

	_pad_left = _make_touch_pad(Control.PRESET_BOTTOM_LEFT, Vector2(28, -148), Vector2(114, 114), "<", Color(1, 1, 1, 0.22))
	_pad_right = _make_touch_pad(Control.PRESET_BOTTOM_LEFT, Vector2(158, -148), Vector2(114, 114), ">", Color(1, 1, 1, 0.22))
	_pad_jump = _make_touch_pad(Control.PRESET_BOTTOM_RIGHT, Vector2(-152, -152), Vector2(124, 118), "JUMP", Color(0.0, 0.894, 0.212, 0.30))
	_pad_retry = _make_touch_pad(Control.PRESET_BOTTOM_RIGHT, Vector2(-132, -230), Vector2(104, 62), "RETRY", Color(1.0, 0.64, 0.0, 0.30))


func _toggle_swap_touch_controls() -> void:
	_swap_touch_controls = not _swap_touch_controls
	if _menu_swap_touch_btn != null:
		_menu_swap_touch_btn.text = "Accessibility: Jump Left / Arrows Right" if _swap_touch_controls else "Accessibility: Arrows Left / Jump Right"
	_layout_touch_pads()
	show_toast("Controls swapped: %s" % ("Jump Left, Arrows Right" if _swap_touch_controls else "Arrows Left, Jump Right"))


# Pads were a fixed 114 units, which is huge on a phone. Size them from the
# visible screen instead (desktop keeps the original 114).
func _layout_touch_pads() -> void:
	if _pad_left == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var s := clampf(minf(vp.x * 0.17, vp.y * 0.26), 64.0, 114.0)
	var k := s / 114.0
	var m := 10.0 + 18.0 * k
	var gap := 10.0 + 16.0 * k
	var jw := s * 1.09
	var jh := s * 1.03
	var rw := s * 0.91
	var rh := s * 0.54
	if _swap_touch_controls:
		_pad_left.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_pad_right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_pad_jump.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_pad_retry.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_place_pad(_pad_left, Vector2(-(m + s * 2.0 + gap), -(m + s)), Vector2(s, s), k)
		_place_pad(_pad_right, Vector2(-(m + s), -(m + s)), Vector2(s, s), k)
		_place_pad(_pad_jump, Vector2(m, -(m + jh)), Vector2(jw, jh), k)
		_place_pad(_pad_retry, Vector2(m, -(m + jh + gap + rh)), Vector2(rw, rh), k)
	else:
		_pad_left.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_pad_right.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_pad_jump.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_pad_retry.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_place_pad(_pad_left, Vector2(m, -(m + s)), Vector2(s, s), k)
		_place_pad(_pad_right, Vector2(m + s + gap, -(m + s)), Vector2(s, s), k)
		_place_pad(_pad_jump, Vector2(-(m + jw), -(m + jh)), Vector2(jw, jh), k)
		_place_pad(_pad_retry, Vector2(-(m + rw), -(m + jh + gap + rh)), Vector2(rw, rh), k)


func _place_pad(p: PanelContainer, off: Vector2, sz: Vector2, k: float) -> void:
	p.offset_left = off.x
	p.offset_top = off.y
	p.offset_right = off.x + sz.x
	p.offset_bottom = off.y + sz.y
	var lbl := p.get_child(0) as Label
	if lbl != null:
		lbl.add_theme_font_size_override("font_size", int(maxf(16.0, 26.0 * k)))


func _make_touch_pad(preset: Control.LayoutPreset, offset: Vector2, sz: Vector2, label_text: String, col: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(preset)
	panel.offset_left = offset.x
	panel.offset_top = offset.y
	panel.offset_right = offset.x + sz.x
	panel.offset_bottom = offset.y + sz.y
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = col
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(1, 1, 1, 0.55)
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	panel.add_theme_stylebox_override("panel", style)
	_touch_controls.add_child(panel)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lbl)
	return panel


func _hit_touch_pad(pos: Vector2) -> String:
	if _pad_left.get_global_rect().grow(18.0).has_point(pos):
		return "left"
	if _pad_right.get_global_rect().grow(18.0).has_point(pos):
		return "right"
	if _pad_jump.get_global_rect().grow(18.0).has_point(pos):
		return "jump"
	return ""


func _sync_touch_state() -> void:
	var l := _mouse_pad_action == "left"
	var r := _mouse_pad_action == "right"
	var j := _mouse_pad_action == "jump"
	for act in _active_touches.values():
		if act == "left":
			l = true
		elif act == "right":
			r = true
		elif act == "jump":
			j = true
	if l != _touch_left or r != _touch_right or j != _touch_jump:
		_touch_left = l
		_touch_right = r
		_touch_jump = j
		touch_input_changed.emit(_touch_left, _touch_right, _touch_jump)


func set_theme_name(theme_name: String) -> void:
	var txt := "Theme: %s" % theme_name
	_theme_button.text = txt
	if _menu_theme_btn != null:
		_menu_theme_btn.text = txt


func set_coin_count(collected: int, total: int) -> void:
	_coin_label.text = "%d/%d" % [collected, total] if _is_mobile_layout else "Coins: %d/%d" % [collected, total]


func show_achievement(title: String, desc: String) -> void:
	_ach_label.text = "ACHIEVEMENT: %s — %s" % [title, desc]
	_ach_panel.visible = true
	_ach_timer = 3.2


func set_timer_seconds(sec: float) -> void:
	_timer_label.text = format_time(sec)


func show_cleared(raw_sec: float, coins: int, total_coins: int, net_sec: float) -> void:
	var narrow := get_viewport().get_visible_rect().size.x < 760.0
	var sep := "\n" if narrow else "  |  "
	_cleared_banner.text = "CLEARED!\nTime %s%sCoins %d/%d%sNet %s" % [
		format_time(raw_sec),
		sep,
		coins,
		total_coins,
		sep,
		format_time(net_sec),
	]
	_layout_cleared_banner()
	_cleared_banner.visible = true


func _layout_cleared_banner() -> void:
	if _cleared_banner == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var half_w := minf(520.0, vp.x * 0.5 - 8.0)
	var narrow := vp.x < 760.0
	_cleared_banner.offset_left = -half_w
	_cleared_banner.offset_right = half_w
	_cleared_banner.offset_top = -130.0 if narrow else -90.0
	_cleared_banner.offset_bottom = 130.0 if narrow else 90.0
	_cleared_banner.add_theme_font_size_override("font_size", 34 if narrow else 52)
	_cleared_banner.add_theme_constant_override("outline_size", 8 if narrow else 10)


func hide_cleared() -> void:
	_cleared_banner.visible = false


func update_flag_indicator(show_ind: bool, flag_world: Vector2, cam_pos: Vector2, cam_zoom: Vector2) -> void:
	if not show_ind or flag_world.x < 0.0:
		_flag_indicator.visible = false
		return
	var vp_size := get_viewport().get_visible_rect().size
	var screen_pos := (flag_world - cam_pos) * cam_zoom + vp_size * 0.5
	var bounds := Rect2(26.0, BAR_HEIGHT + 14.0, maxf(100.0, vp_size.x - 52.0), maxf(100.0, vp_size.y - BAR_HEIGHT - 40.0))
	if bounds.has_point(screen_pos):
		_flag_indicator.visible = false
		return
	var clamped := Vector2(
		clampf(screen_pos.x, bounds.position.x, bounds.end.x),
		clampf(screen_pos.y, bounds.position.y, bounds.end.y)
	)
	var dir := (screen_pos - clamped).normalized()
	_flag_indicator.visible = true
	_flag_indicator.set_indicator(clamped, dir)


static func format_time(sec: float) -> String:
	var total_cs := int(floorf(sec * 100.0))
	var mins := total_cs / 6000
	var secs := (total_cs / 100) % 60
	var cs := total_cs % 100
	return "%02d:%02d.%02d" % [mins, secs, cs]


class FlagIndicator extends Control:
	var _pos := Vector2.ZERO
	var _dir := Vector2.RIGHT

	func set_indicator(p: Vector2, d: Vector2) -> void:
		_pos = p
		_dir = d
		queue_redraw()

	func _draw() -> void:
		draw_circle(_pos, 15.0, Color(0.0, 0.0, 0.0, 0.72))
		draw_arc(_pos, 15.0, 0.0, TAU, 20, Color("#00e436"), 2.0)
		var tip := _pos + _dir * 10.0
		var perp := Vector2(-_dir.y, _dir.x)
		var pts := PackedVector2Array([
			tip,
			_pos - _dir * 6.0 + perp * 6.0,
			_pos - _dir * 6.0 - perp * 6.0,
		])
		draw_colored_polygon(pts, Color("#00e436"))


class SpeakerIcon extends Control:
	var muted := false

	func _draw() -> void:
		var c := size * 0.5
		var col := Color(1, 1, 1, 0.9)
		draw_rect(Rect2(c.x - 11.0, c.y - 4.0, 6.0, 8.0), col)
		draw_colored_polygon(PackedVector2Array([
			Vector2(c.x - 5.0, c.y - 4.0), Vector2(c.x + 2.0, c.y - 10.0),
			Vector2(c.x + 2.0, c.y + 10.0), Vector2(c.x - 5.0, c.y + 4.0),
		]), col)
		if muted:
			var red := Color("#ff004d")
			draw_line(Vector2(c.x + 5.0, c.y - 5.0), Vector2(c.x + 13.0, c.y + 5.0), red, 2.5)
			draw_line(Vector2(c.x + 13.0, c.y - 5.0), Vector2(c.x + 5.0, c.y + 5.0), red, 2.5)
		else:
			draw_arc(Vector2(c.x + 2.0, c.y), 6.0, -0.9, 0.9, 8, col, 2.0)
			draw_arc(Vector2(c.x + 2.0, c.y), 10.5, -0.9, 0.9, 10, col, 2.0)
