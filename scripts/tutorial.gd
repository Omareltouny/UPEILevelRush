extends Control
# In-game guided tour. Dims the screen, cuts a highlighted window around the
# real button being explained, points an arrow at it and shows a card with
# Back / Next / X. Opened from the Help button (desktop) or
# Menu > How to Play (phones). Created by ui.gd; no class_name needed.

var ui: Node # the GameUI that owns this tour
var click_sound: Callable

var _steps: Array = []
var _i := 0
var _hole := Rect2()
var _has_hole := false
var _t := 0.0

var _card: PanelContainer
var _title: Label
var _counter: Label
var _body: Label
var _back: Button
var _next: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP # block the editor while touring
	visible = false
	_build_card()


func start() -> void:
	_steps = _make_steps()
	_i = 0
	visible = true
	_show_step()


func stop() -> void:
	visible = false


func _make_steps() -> Array:
	var phone: bool = ui._is_mobile_layout
	var paint_how := "Tap or drag on the level to paint." if phone else "Left-click to paint, right-click to erase, middle-drag or WASD to move the view, mouse wheel to scroll."
	var move_how := "Hold the  <  and  >  pads to run and tap JUMP." if phone else "Run with A / D or the arrow keys, jump with Space, W or Up."
	var where_menu := "Open Menu, then " if phone else "Press "
	return [
		{"title": "Welcome to Level Rush!",
		 "body": "Your team builds a level, proves it can be beaten, and publishes it. Then you race rival teams' levels for the fastest times.\n\nThis tour takes about a minute. Tap Next.",
		 "target": ""},
		{"title": "Join your team",
		 "body": where_menu.replace("then ", "then choose ") + ("Team & Session" if phone else "the Team button") + ". Type your team name and the session code shown on the big screen. Your levels and scores count for your team.",
		 "target": "team"},
		{"title": "Start fresh",
		 "body": "Open the Menu and choose New Empty Level for a blank canvas: just a floor, the Start and the Flag, with all 100 budget points to spend.",
		 "target": "menu"},
		{"title": "1. Pick a tile",
		 "body": "Choose what to build from this palette. " + ("Swipe it sideways to see every tile." if phone else "Number keys 1-0, Q and E pick tiles too.") + "\n\nEvery level has a 100-point budget. The number on a tile is its cost (Flyer 15, Walker 7, Spikes 2...). Ground is free. Spend wisely: that's game design!",
		 "target": "palette"},
		{"title": "2. Paint, erase, move around",
		 "body": "This button switches between Paint, Erase and Pan (drag to move the view). " + paint_how,
		 "target": "tool"},
		{"title": "3. Made a mistake?",
		 "body": "Undo takes back your last changes.",
		 "target": "undo"},
		{"title": "4. Your level",
		 "body": "The level is 3 screens wide. The pink block is the Start, and every level needs one green Flag as the goal. You can place up to 3 coins.",
		 "target": ""},
		{"title": "Tile guide (1 of 2)",
		 "body": "Ground: solid floor and walls.\nSpikes: touch them and you're out.\nSpring: launches you up high.\nFlag: the finish line.\nCrumble: breaks shortly after you stand on it, then comes back.\nMover: a platform that slides side to side; ride it.",
		 "target": "palette"},
		{"title": "Tile guide (2 of 2)",
		 "body": "Ice: slippery, hard to stop on.\nSwitch: step on it to open every Gate.\nGate: a wall until a Switch is pressed.\nCoin: grab it to improve your result (max 3).\nWalker: jump on its head to defeat it; touching its side is deadly.\nFlyer: the winged bat bobbing up and down. Avoid it!",
		 "target": "palette"},
		{"title": "Need ideas?",
		 "body": "Great levels follow 4 steps: Introduce an idea safely, Develop it, add a Twist, then Conclude. Turn on the 4-Step Guide in the Menu to see the zones, or open an Example Level to see it done. The Final Test mixes both examples.",
		 "target": "menu"},
		{"title": "5. Test it",
		 "body": "Press PLAY to try your level. " + move_how + " RETRY starts over.\n\nYou must reach the Flag once yourself before you can publish.",
		 "target": "mode"},
		{"title": "6. Time and coins",
		 "body": "Your run time and coins show here. Faster runs with more coins rank higher.",
		 "target": "timer"},
		{"title": "7. Publish",
		 "body": where_menu + "Publish. Give your level a title and your team name so rivals can find it.",
		 "target": "publish"},
		{"title": "8. Race the rivals",
		 "body": where_menu + "Browse to play other teams' levels. Every clear goes on that level's leaderboard.",
		 "target": "browse"},
		{"title": "9. Leaderboard",
		 "body": where_menu + "Leaderboard to see the top times. The big screen shows the live team scoreboard too.",
		 "target": "board"},
		{"title": "You're ready!",
		 "body": "Build, beat it, publish, then go take the top spot on rival levels.\n\nReplay this tour any time from " + ("Menu > How to Play." if phone else "the Help button."),
		 "target": "help"},
	]


func _target(key: String) -> Control:
	var pick := func(desktop: Control, phone: Control) -> Control:
		return desktop if desktop != null and desktop.is_visible_in_tree() else phone
	match key:
		"palette": return ui._pal_scroll
		"tool": return ui._tool_button
		"undo": return ui._undo_button
		"mode": return ui._mode_button
		"timer": return ui._timer_label
		"publish": return pick.call(ui._publish_button, ui._menu_button)
		"browse": return pick.call(ui._browse_button, ui._menu_button)
		"board": return pick.call(ui._board_button, ui._menu_button)
		"help": return pick.call(ui._help_button, ui._menu_button)
		"team": return pick.call(ui._team_button, ui._menu_button)
		"menu": return ui._menu_button
	return null


func _build_card() -> void:
	_card = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("#151a2e")
	st.border_color = Color("#ffec27")
	st.set_border_width_all(3)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(14)
	_card.add_theme_stylebox_override("panel", st)
	add_child(_card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_card.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", Color("#ffec27"))
	head.add_child(_title)
	var x := _button("X", 44)
	x.pressed.connect(stop)
	head.add_child(x)

	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_size_override("font_size", 16)
	_body.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(_body)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	_back = _button("Back", 80)
	_back.pressed.connect(func(): _go(-1))
	foot.add_child(_back)
	_counter = Label.new()
	_counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_font_size_override("font_size", 14)
	_counter.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	foot.add_child(_counter)
	_next = _button("Next", 96)
	_next.pressed.connect(func(): _go(1))
	foot.add_child(_next)


func _button(txt: String, w: float) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(w, 42)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(func():
		if click_sound.is_valid():
			click_sound.call()
	)
	return b


func _go(d: int) -> void:
	_i += d
	if _i >= _steps.size():
		stop()
		return
	_i = clampi(_i, 0, _steps.size() - 1)
	_show_step()


func _show_step() -> void:
	var s: Dictionary = _steps[_i]
	_title.text = s["title"]
	_body.text = s["body"]
	_counter.text = "%d / %d" % [_i + 1, _steps.size()]
	_back.disabled = _i == 0
	_next.text = "Done" if _i == _steps.size() - 1 else "Next"
	_layout()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_layout()
	queue_redraw()


func _layout() -> void:
	var vp := get_viewport_rect().size
	var w := minf(500.0, vp.x - 24.0)
	_title.custom_minimum_size.x = w - 28.0 - 54.0
	_body.custom_minimum_size.x = w - 28.0
	_card.custom_minimum_size = Vector2(w, 0)
	_card.size = Vector2(w, 0)
	_card.reset_size()
	var ch := _card.size.y

	var tgt: Control = _target(_steps[_i]["target"]) if not _steps.is_empty() else null
	_has_hole = tgt != null and tgt.is_visible_in_tree()
	var pos := Vector2((vp.x - w) * 0.5, (vp.y - ch) * 0.5)
	if _has_hole:
		_hole = tgt.get_global_rect().grow(6.0)
		pos.x = clampf(_hole.get_center().x - w * 0.5, 12.0, vp.x - w - 12.0)
		if _hole.get_center().y < vp.y * 0.5:
			pos.y = _hole.end.y + 26.0
		else:
			pos.y = _hole.position.y - ch - 26.0
		pos.y = clampf(pos.y, 8.0, vp.y - ch - 8.0)
	_card.position = pos


func _draw() -> void:
	var vp := get_viewport_rect().size
	var dim := Color(0, 0, 0, 0.62)
	if not _has_hole:
		draw_rect(Rect2(Vector2.ZERO, vp), dim)
		return
	var h := _hole
	# Dim everything except the highlighted window
	draw_rect(Rect2(0, 0, vp.x, h.position.y), dim)
	draw_rect(Rect2(0, h.end.y, vp.x, vp.y - h.end.y), dim)
	draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), dim)
	draw_rect(Rect2(h.end.x, h.position.y, vp.x - h.end.x, h.size.y), dim)
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	draw_rect(h, Color(1.0, 0.925, 0.153, 0.6 + 0.4 * pulse), false, 3.0)
	# Arrow from the card to the highlighted window
	var c := _card.get_rect()
	var below := c.position.y > h.get_center().y
	var tip_x := clampf(h.get_center().x, c.position.x + 20.0, c.end.x - 20.0)
	var bob := pulse * 5.0
	var tip: Vector2
	var dirv: float
	if below:
		tip = Vector2(tip_x, h.end.y + 4.0 + bob)
		dirv = 1.0
	else:
		tip = Vector2(tip_x, h.position.y - 4.0 - bob)
		dirv = -1.0
	draw_colored_polygon(PackedVector2Array([
		tip,
		tip + Vector2(-11.0, 16.0 * dirv),
		tip + Vector2(11.0, 16.0 * dirv),
	]), Color("#ffec27"))
