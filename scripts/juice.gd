extends Node
# Level Rush "juice": procedural sound effects, per-theme chiptune music and
# visual feedback (particles, hit-stop, flash, shake). Everything is generated
# in code: no audio or image files.
#
# Anything in the game can trigger feedback with:
#     get_tree().call_group("juice", "event", "coin", global_position)
#
# Music is rendered a little at a time (a few ms per frame) so loading never
# freezes the page; it starts as soon as the current theme's track is ready.

const SFX_RATE := 22050
const MUSIC_RATE := 16000
const SETTINGS_PATH := "user://settings.json"
const MUSIC_DB := -19.0 # quieter: was -11
const FRAME_BUDGET_USEC := 4000

var game: Node = null # set by game.gd
var muted := false
# Parts that can be switched off (iPhone diagnosis, see GameUI.juice_on)
var en_music := true
var en_sfx := true
var en_fx := true

var _sfx: Dictionary = {}
var _sfx_queue: Array = []
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _music: AudioStreamPlayer
var _music_cache: Dictionary = {}
var _music_job: Dictionary = {}
var _want_theme := 0
var _duck_timer := 0.0
var _hitstop_until := 0
var _flash: ColorRect
var _flash_alpha := 0.0


func _ready() -> void:
	add_to_group("juice")
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_DB
	add_child(_music)
	_load_settings()
	if game != null and game.get("ui") != null:
		en_music = game.ui.juice_on("music")
		en_sfx = game.ui.juice_on("sfx")
		en_fx = game.ui.juice_on("fx")
	Engine.set_meta("lr_fx", en_fx)
	if en_sfx:
		_sfx_queue = _sfx_defs().keys()
	if en_music:
		_start_music_job(_want_theme)


func attach_flash(parent: Node) -> void:
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	parent.add_child(_flash)


func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.001)
	# Hit-stop ends on real time, not game time.
	if _hitstop_until > 0 and Time.get_ticks_msec() >= _hitstop_until:
		_hitstop_until = 0
		Engine.time_scale = 1.0
	if _flash != null and _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - real_dt * 3.2)
		_flash.color.a = _flash_alpha
	if _duck_timer > 0.0:
		_duck_timer -= real_dt
		_music.volume_db = lerpf(_music.volume_db, MUSIC_DB - 9.0, minf(1.0, real_dt * 10.0))
	else:
		_music.volume_db = lerpf(_music.volume_db, MUSIC_DB, minf(1.0, real_dt * 2.0))

	# Follow the level's theme, however it changed (button, loaded level...).
	if en_music and game != null and game.level != null and game.level.current_theme != _want_theme:
		set_theme_music(game.level.current_theme)

	var t0 := Time.get_ticks_usec()
	# Build one sound effect per frame (they are tiny), then work on music.
	if not _sfx_queue.is_empty():
		var key: String = _sfx_queue.pop_front()
		if not _sfx.has(key):
			_sfx[key] = _build_sfx(key)
	if not _music_job.is_empty():
		_step_music_job(t0)


# ---------------------------------------------------------------- settings
func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, muted)
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"muted": muted}))


func _load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				muted = bool(d.get("muted", false))
	AudioServer.set_bus_mute(0, muted)


# ---------------------------------------------------------------- events
func event(name: String, pos: Vector2 = Vector2.INF, strength: float = 1.0) -> void:
	match name:
		"jump":
			play("jump", randf_range(0.95, 1.05))
			_dust(pos, 6, 60.0)
		"land":
			play("land", randf_range(0.9, 1.1), lerpf(-10.0, 0.0, strength))
			_dust(pos, int(lerpf(4.0, 12.0, strength)), lerpf(50.0, 130.0, strength))
		"land_ice":
			play("land_ice", randf_range(0.95, 1.1), lerpf(-10.0, -2.0, strength))
			_burst(pos, 6, Color("#c9f1ff"), 80.0, 0.35, 3.0, Vector2(0, -60), 2.0)
		"spring":
			play("spring")
			_burst(pos, 14, Color("#ffa300"), 180.0, 0.45, 4.0, Vector2(0, 300), 3.0)
			shake(4.0, 0.12)
		"coin":
			play("coin")
			_burst(pos, 16, Color("#ffec27"), 160.0, 0.5, 4.0, Vector2(0, 120), 3.0)
			_burst(pos, 6, Color.WHITE, 90.0, 0.3, 3.0, Vector2.ZERO, 2.0)
		"switch":
			play("switch")
			_burst(pos, 10, Color("#00e436"), 120.0, 0.35, 3.0, Vector2(0, 200), 2.0)
			shake(3.0, 0.1)
		"gate":
			play("gate")
			_burst(pos, 14, Color("#ff004d"), 90.0, 0.5, 4.0, Vector2(0, 260), 3.0)
		"crack":
			play("crack", randf_range(0.9, 1.1))
		"crumble":
			play("crumble")
			_burst(pos, 12, Color("#ab5236"), 120.0, 0.6, 5.0, Vector2(0, 700), 3.0)
		"stomp":
			play("stomp")
			_burst(pos, 14, Color("#ff004d"), 200.0, 0.4, 4.0, Vector2(0, 500), 3.0)
			hitstop(0.05)
			flash(Color(1, 1, 1), 0.25)
			shake(6.0, 0.14)
		"death":
			play("death")
			hitstop(0.08)
			flash(Color(1.0, 0.0, 0.3), 0.35)
			shake(11.0, 0.22)
		"win":
			play("win")
			flash(Color(1, 1, 1), 0.4)
			shake(5.0, 0.15)
			_duck_timer = 2.2
		"place":
			play("place", 1.0 + strength * 0.04)
		"erase":
			play("erase")
		"undo":
			play("undo")
		"click":
			play("click", randf_range(0.97, 1.03), -4.0)
		"publish":
			play("publish")
			_duck_timer = 1.5
		"deny":
			play("deny")


func play(key: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if not en_sfx:
		return
	if not _sfx.has(key):
		_sfx[key] = _build_sfx(key)
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _sfx[key]
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()


func hitstop(sec: float) -> void:
	if not en_fx:
		return
	Engine.time_scale = 0.05
	_hitstop_until = maxi(_hitstop_until, Time.get_ticks_msec() + int(sec * 1000.0))


func flash(col: Color, alpha: float) -> void:
	if _flash == null or not en_fx:
		return
	_flash.color = Color(col, alpha)
	_flash_alpha = alpha


func shake(strength: float, duration: float) -> void:
	if not en_fx:
		return
	if game != null and game.has_method("add_shake"):
		game.add_shake(strength, duration)


# ---------------------------------------------------------------- particles
func _world_parent() -> Node2D:
	if game == null or game.get("level") == null:
		return null
	return game.level


func _burst(pos: Vector2, amount: int, col: Color, speed: float, life: float, size: float, grav: Vector2, size_min: float) -> void:
	var parent := _world_parent()
	if parent == null or pos == Vector2.INF or not en_fx:
		return
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(1, amount)
	p.lifetime = life
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = grav
	p.scale_amount_min = size_min
	p.scale_amount_max = size
	p.color = col
	var fade := Gradient.new()
	fade.set_color(0, col)
	fade.set_color(1, Color(col, 0.0))
	p.color_ramp = fade
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(life + 0.3, true, false, true).timeout.connect(p.queue_free)


func _dust(pos: Vector2, amount: int, speed: float) -> void:
	var parent := _world_parent()
	if parent == null or pos == Vector2.INF or not en_fx:
		return
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(1, amount)
	p.lifetime = 0.4
	p.direction = Vector2(0, -1)
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, 160)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	var fade := Gradient.new()
	fade.set_color(0, Color(0.95, 0.9, 0.8, 0.8))
	fade.set_color(1, Color(0.95, 0.9, 0.8, 0.0))
	p.color_ramp = fade
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(0.7, true, false, true).timeout.connect(p.queue_free)


# ---------------------------------------------------------------- sound synth
# Each effect is a list of segments: [wave, f_start, f_end, seconds, volume].
# wave: "sq" (square), "sq12" (thin square), "tri", "noise".
func _sfx_defs() -> Dictionary:
	return {
		"jump": [["sq", 300.0, 640.0, 0.11, 0.32]],
		"land": [["noise", 900.0, 250.0, 0.07, 0.45]],
		"land_ice": [["tri", 1900.0, 1500.0, 0.05, 0.35], ["tri", 2500.0, 2300.0, 0.06, 0.25]],
		"spring": [["sq", 180.0, 480.0, 0.06, 0.3], ["tri", 480.0, 900.0, 0.16, 0.45]],
		"coin": [["sq12", 988.0, 988.0, 0.06, 0.3], ["sq12", 1319.0, 1319.0, 0.18, 0.3]],
		"switch": [["noise", 5000.0, 5000.0, 0.015, 0.4], ["sq", 440.0, 440.0, 0.05, 0.28], ["sq", 660.0, 660.0, 0.09, 0.28]],
		"gate": [["noise", 220.0, 70.0, 0.32, 0.45]],
		"crack": [["noise", 3500.0, 2500.0, 0.03, 0.35], ["noise", 2200.0, 1500.0, 0.035, 0.3]],
		"crumble": [["noise", 1400.0, 180.0, 0.28, 0.45]],
		"stomp": [["noise", 1800.0, 600.0, 0.03, 0.4], ["tri", 520.0, 140.0, 0.12, 0.55]],
		"death": [["noise", 1600.0, 400.0, 0.07, 0.5], ["sq", 560.0, 70.0, 0.34, 0.32]],
		"win": [["sq12", 523.0, 523.0, 0.09, 0.3], ["sq12", 659.0, 659.0, 0.09, 0.3], ["sq12", 784.0, 784.0, 0.09, 0.3], ["sq12", 1047.0, 1047.0, 0.09, 0.3], ["sq12", 784.0, 784.0, 0.07, 0.25], ["sq12", 1047.0, 1047.0, 0.45, 0.32]],
		"place": [["tri", 620.0, 900.0, 0.05, 0.45]],
		"erase": [["tri", 520.0, 240.0, 0.06, 0.4]],
		"undo": [["tri", 900.0, 380.0, 0.09, 0.35]],
		"click": [["sq12", 1250.0, 1250.0, 0.022, 0.18]],
		"publish": [["tri", 784.0, 784.0, 0.07, 0.4], ["tri", 988.0, 988.0, 0.07, 0.4], ["tri", 1175.0, 1175.0, 0.07, 0.4], ["tri", 1568.0, 1568.0, 0.3, 0.45]],
		"deny": [["sq", 220.0, 200.0, 0.08, 0.25], ["sq", 160.0, 150.0, 0.12, 0.25]],
	}


func _build_sfx(key: String) -> AudioStreamWAV:
	var segs: Array = _sfx_defs().get(key, [])
	var buf := PackedFloat32Array()
	for seg in segs:
		_render_segment(buf, SFX_RATE, seg[0], seg[1], seg[2], seg[3], seg[4], 0.004)
	return _to_wav(buf, SFX_RATE, false)


func _render_segment(buf: PackedFloat32Array, rate: int, wave: String, f0: float, f1: float, dur: float, vol: float, attack: float) -> void:
	var n := int(dur * rate)
	var start := buf.size()
	buf.resize(start + n)
	var phase := 0.0
	var noise_val := 0.0
	var noise_count := 0.0
	var duty := 0.125 if wave == "sq12" else 0.5
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(f0, f1, t)
		var env := minf(1.0, float(i) / (attack * rate + 1.0)) * (1.0 - t) * (1.0 - t * 0.3)
		var s := 0.0
		if wave == "noise":
			noise_count -= f / float(rate) * 2.0
			if noise_count <= 0.0:
				noise_count += 1.0
				noise_val = randf() * 2.0 - 1.0
			s = noise_val
		else:
			phase = fmod(phase + f / float(rate), 1.0)
			if wave == "tri":
				s = 4.0 * absf(phase - 0.5) - 1.0
			else:
				s = 1.0 if phase < duty else -1.0
		buf[start + i] = s * vol * env


func _to_wav(buf: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


# ---------------------------------------------------------------- music
# Three tunes in 8-bar loops, built from a chord progression and rhythm
# patterns. Lead pattern numbers pick chord tones (0 root, 1 third, 2 fifth,
# 3 octave, 4 octave third); -1 is a rest.
func _theme_song(theme: int) -> Dictionary:
	match theme:
		1: # Ice Cave: slow, sparkly, minor, echoing triangle lead
			return {
				"bpm": 96.0, "root": 57, "minor": true,
				"prog": [0, 5, 2, 6, 0, 5, 3, 4],
				"lead_wave": "tri", "lead_vol": 0.22, "lead_oct": 12, "echo": true,
				"lead_a": [0, -1, -1, 2, -1, -1, 4, -1, 3, -1, -1, 1, -1, -1, 2, -1],
				"lead_b": [3, -1, 2, -1, 1, -1, -1, -1, 2, -1, 4, -1, 3, -1, -1, -1],
				"bass": [0, -1, -1, -1, -1, -1, -1, -1, 0, -1, -1, -1, -1, -1, 12, -1],
				"bass_len": 6, "bass_vol": 0.3,
				"kick": [0], "snare": [], "hat": [4, 12], "hat_vol": 0.05,
			}
		2: # Factory: driving, mechanical, minor, thin square lead
			return {
				"bpm": 144.0, "root": 50, "minor": true,
				"prog": [0, 0, 5, 6, 0, 0, 3, 4],
				"lead_wave": "sq12", "lead_vol": 0.13, "lead_oct": 12, "echo": false,
				"lead_a": [0, 0, 2, 0, 3, 0, 2, 0, 0, 0, 4, 0, 3, 2, 1, -1],
				"lead_b": [3, -1, 3, 2, -1, 2, 1, -1, 0, 2, 3, 4, 3, -1, 2, -1],
				"bass": [0, -1, 0, -1, 0, -1, 0, 12, 0, -1, 0, -1, 0, -1, 12, 0],
				"bass_len": 1, "bass_vol": 0.32,
				"kick": [0, 4, 8, 12], "snare": [4, 12], "hat": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15], "hat_vol": 0.04,
			}
		_: # Meadow: bouncy, major, classic square lead
			return {
				"bpm": 132.0, "root": 60, "minor": false,
				"prog": [0, 4, 5, 3, 0, 4, 3, 4],
				"lead_wave": "sq", "lead_vol": 0.11, "lead_oct": 12, "echo": false,
				"lead_a": [0, -1, 2, -1, 1, -1, 2, 3, -1, 2, 1, -1, 0, -1, 1, -1],
				"lead_b": [3, -1, 4, 3, 2, -1, 1, -1, 2, -1, 3, -1, 2, 1, 0, -1],
				"bass": [0, -1, 12, -1, 0, -1, 12, -1, 0, -1, 12, -1, 0, -1, 12, -1],
				"bass_len": 1, "bass_vol": 0.3,
				"kick": [0, 8], "snare": [4, 12], "hat": [2, 6, 10, 14], "hat_vol": 0.06,
			}


func set_theme_music(theme: int) -> void:
	_want_theme = theme
	if not en_music:
		return
	if _music_cache.has(theme):
		_play_music(theme)
	else:
		_start_music_job(theme)


func _play_music(theme: int) -> void:
	if _music.stream == _music_cache[theme] and _music.playing:
		return
	_music.stream = _music_cache[theme]
	_music.play()


func _start_music_job(theme: int) -> void:
	if _music_cache.has(theme):
		_play_music(theme)
		return
	if not _music_job.is_empty() and _music_job["theme"] == theme:
		return
	var song := _theme_song(theme)
	var step_sec: float = 60.0 / float(song["bpm"]) / 4.0
	var total := int(step_sec * 16.0 * 8.0 * MUSIC_RATE)
	var buf := PackedFloat32Array()
	buf.resize(total)
	# Turn the song into a flat list of notes, then render them a few per frame.
	var notes: Array = []
	var scale_major := [0, 2, 4, 5, 7, 9, 11]
	var scale_minor := [0, 2, 3, 5, 7, 8, 10]
	var sc: Array = scale_minor if song["minor"] else scale_major
	for bar in 8:
		var deg: int = song["prog"][bar]
		var chord := [
			sc[deg % 7] + 12 * (deg / 7),
			sc[(deg + 2) % 7] + 12 * ((deg + 2) / 7),
			sc[(deg + 4) % 7] + 12 * ((deg + 4) / 7),
		]
		var tones := [chord[0], chord[1], chord[2], chord[0] + 12, chord[1] + 12]
		var pat: Array = song["lead_a"] if bar % 4 < 2 else song["lead_b"]
		for step in 16:
			var at: float = float(bar * 16 + step) * step_sec
			var li: int = pat[step]
			if li >= 0:
				var midi: int = song["root"] + song["lead_oct"] + tones[li]
				notes.append([song["lead_wave"], midi, at, step_sec * 0.9, song["lead_vol"]])
				if song["echo"]:
					notes.append([song["lead_wave"], midi, at + step_sec * 3.0, step_sec * 0.9, song["lead_vol"] * 0.35])
			var bi: int = song["bass"][step]
			if bi >= 0:
				notes.append(["tri", song["root"] - 12 + chord[0] + bi, at, step_sec * song["bass_len"] * 0.95, song["bass_vol"]])
			if song["kick"].has(step):
				notes.append(["kick", 0, at, 0.12, 0.55])
			if song["snare"].has(step):
				notes.append(["snare", 0, at, 0.1, 0.22])
			if song["hat"].has(step):
				notes.append(["hat", 0, at, 0.03, song["hat_vol"]])
	_music_job = {"theme": theme, "buf": buf, "notes": notes, "i": 0}


func _step_music_job(t0: int) -> void:
	var job := _music_job
	var notes: Array = job["notes"]
	var buf: PackedFloat32Array = job["buf"]
	while job["i"] < notes.size():
		_render_note(buf, notes[job["i"]])
		job["i"] += 1
		if Time.get_ticks_usec() - t0 > FRAME_BUDGET_USEC:
			job["buf"] = buf
			return
	var theme: int = job["theme"]
	# Normalise so overlapping notes never clip.
	var peak := 0.0
	for v in buf:
		peak = maxf(peak, absf(v))
	if peak > 0.85:
		var g := 0.85 / peak
		for i in buf.size():
			buf[i] *= g
	_music_cache[theme] = _to_wav(buf, MUSIC_RATE, true)
	_music_job = {}
	if theme == _want_theme:
		_play_music(theme)
	else:
		_start_music_job(_want_theme)


func _render_note(buf: PackedFloat32Array, note: Array) -> void:
	var kind: String = note[0]
	var start := int(float(note[2]) * MUSIC_RATE)
	var n := int(float(note[3]) * MUSIC_RATE)
	var vol: float = note[4]
	var size := buf.size()
	if kind == "kick":
		var ph := 0.0
		for i in n:
			var idx := (start + i) % size
			var t := float(i) / float(n)
			ph += lerpf(150.0, 40.0, t) / MUSIC_RATE
			buf[idx] += sin(ph * TAU) * vol * (1.0 - t)
		return
	if kind == "snare" or kind == "hat":
		var hold := 1 if kind == "hat" else 2
		var v := 0.0
		for i in n:
			var idx := (start + i) % size
			if i % hold == 0:
				v = randf() * 2.0 - 1.0
			var t := float(i) / float(n)
			buf[idx] += v * vol * (1.0 - t) * (1.0 - t)
		return
	var freq := 440.0 * pow(2.0, (float(note[1]) - 69.0) / 12.0)
	var inc := freq / MUSIC_RATE
	var duty := 0.125 if kind == "sq12" else 0.5
	var phase := 0.0
	var rel := mini(n, int(0.02 * MUSIC_RATE))
	for i in n:
		var idx := (start + i) % size
		phase += inc
		if phase >= 1.0:
			phase -= 1.0
		var s: float
		if kind == "tri":
			s = 4.0 * absf(phase - 0.5) - 1.0
		else:
			s = 1.0 if phase < duty else -1.0
		var env := 1.0 - 0.35 * float(i) / float(n)
		if i < 40:
			env *= float(i) / 40.0
		if i > n - rel:
			env *= float(n - i) / float(rel)
		buf[idx] += s * vol * env
