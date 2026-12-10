extends CharacterBody2D
class_name Player

signal died(death_pos: Vector2)
signal won

const GRAVITY := 1800.0
const RUN_SPEED := 260.0
const ACCEL := 2600.0
const FRICTION := 2800.0
const ICE_ACCEL := 450.0
const ICE_FRICTION := 180.0
const COYOTE_TIME := 0.08
const JUMP_BUFFER_TIME := 0.10
const SPRING_TILES := 7.0
const FALL_DEATH_Y := 676.0 # Below 640px play area

const COL_BODY := Color("#ff77a8")
const COL_EYE := Color("#ffffff")

var jump_tiles := 3.0
var is_dead := false
var has_won := false

var _coyote_timer := 0.0
var _jump_buffer_timer := 0.0
var _facing := 1.0
var _on_ice := false
var _hurtbox: Area2D
var touch_left := false
var touch_right := false
var touch_jump := false

# Juice: squash & stretch and speed trail
var _sx := 1.0
var _sy := 1.0
var _trail: Array = [] # recent global positions while moving fast
var _was_on_floor := true


func _juice(name: String, pos: Vector2, strength: float = 1.0) -> void:
	get_tree().call_group("juice", "event", name, pos, strength)


func _feet() -> Vector2:
	return global_position + Vector2(0.0, 14.0)


func _ready() -> void:
	add_to_group("player")
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(24.0, 28.0)
	col.shape = shape
	add_child(col)

	_hurtbox = Area2D.new()
	_hurtbox.name = "Hurtbox"
	var h_col := CollisionShape2D.new()
	var h_shape := RectangleShape2D.new()
	h_shape.size = Vector2(22.0, 26.0)
	h_col.shape = h_shape
	_hurtbox.add_child(h_col)
	_hurtbox.area_entered.connect(_on_hurtbox_area_entered)
	add_child(_hurtbox)


func reset_at(pos: Vector2) -> void:
	position = pos
	velocity = Vector2.ZERO
	is_dead = false
	has_won = false
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_on_ice = false
	_sx = 1.0
	_sy = 1.0
	_trail.clear()
	_was_on_floor = true
	visible = true
	set_physics_process(true)
	_hurtbox.set_deferred("monitoring", true)


func set_jump_tiles(tiles: float) -> void:
	jump_tiles = tiles


func _compute_jump_velocity(tiles: float) -> float:
	return -sqrt(2.0 * GRAVITY * tiles * 32.0)


func _physics_process(delta: float) -> void:
	if is_dead or has_won:
		return

	# Gravity
	if not is_on_floor():
		velocity.y += GRAVITY * delta
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
	else:
		_coyote_timer = COYOTE_TIME

	# Jump buffer
	if _just_pressed_jump():
		_jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		velocity.y = _compute_jump_velocity(jump_tiles)
		_coyote_timer = 0.0
		_jump_buffer_timer = 0.0
		_sx = 0.78
		_sy = 1.26
		_juice("jump", _feet())

	# Horizontal movement
	var dir := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or touch_left:
		dir -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or touch_right:
		dir += 1.0

	var accel := ICE_ACCEL if (is_on_floor() and _on_ice) else ACCEL
	var fric := ICE_FRICTION if (is_on_floor() and _on_ice) else FRICTION

	if dir != 0.0:
		_facing = dir
		velocity.x = move_toward(velocity.x, dir * RUN_SPEED, accel * delta)
		queue_redraw()
	else:
		velocity.x = move_toward(velocity.x, 0.0, fric * delta)

	var fall_speed := velocity.y
	move_and_slide()

	_on_ice = false
	if is_on_floor():
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var collider := col.get_collider()
			if col.get_normal().y < -0.7 and collider is Node and collider.is_in_group("ice"):
				_on_ice = true
				break

	# Landing: squash + dust, harder landings squash more
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor and fall_speed > 120.0:
		var k := clampf((fall_speed - 120.0) / 900.0, 0.0, 1.0)
		_sx = lerpf(1.12, 1.38, k)
		_sy = lerpf(0.88, 0.66, k)
		_juice("land_ice" if _on_ice else "land", _feet(), k)
	_was_on_floor = on_floor

	# Ease squash/stretch back to normal
	_sx = lerpf(_sx, 1.0, minf(1.0, delta * 12.0))
	_sy = lerpf(_sy, 1.0, minf(1.0, delta * 12.0))

	# Speed trail when running at full speed or launched by a spring
	if absf(velocity.x) > RUN_SPEED * 0.9 or velocity.y < -700.0:
		_trail.push_front(global_position)
	elif not _trail.is_empty():
		_trail.pop_back()
	if _trail.size() > 6:
		_trail.resize(6)
	queue_redraw()

	# Keep within horizontal screen bounds
	position.x = clampf(position.x, 12.0, Level.WORLD_WIDTH - 12.0)

	# Fall out of bounds
	if position.y > FALL_DEATH_Y:
		_trigger_death()


var _prev_jump_down := false


func _just_pressed_jump() -> bool:
	var down := Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or touch_jump
	var just := down and not _prev_jump_down
	_prev_jump_down = down
	return just


func _on_hurtbox_area_entered(area: Area2D) -> void:
	if is_dead or has_won:
		return
	if area.is_in_group("hazard"):
		_trigger_death()
	elif area.is_in_group("spring"):
		if velocity.y >= -60.0:
			velocity.y = _compute_jump_velocity(SPRING_TILES)
			_coyote_timer = 0.0
			_sx = 0.65
			_sy = 1.45
			_juice("spring", _feet())
			if area.has_meta("cell"):
				var level_node := get_parent()
				if level_node and level_node.has_method("trigger_spring_squash"):
					level_node.trigger_spring_squash(area.get_meta("cell"))
	elif area.is_in_group("goal"):
		has_won = true
		velocity = Vector2.ZERO
		set_physics_process(false)
		won.emit()


func die() -> void:
	_trigger_death()


func bounce_stomp() -> void:
	velocity.y = -360.0
	_coyote_timer = 0.0
	_sx = 1.3
	_sy = 0.75


func _trigger_death() -> void:
	if is_dead or has_won:
		return
	is_dead = true
	visible = false
	set_physics_process(false)
	_hurtbox.set_deferred("monitoring", false)
	died.emit(position)


func _draw() -> void:
	var fx: bool = Engine.get_meta("lr_fx", true)
	if not fx:
		_sx = 1.0
		_sy = 1.0
		_trail.clear()
	# Speed trail: fading ghosts at recent positions
	for i in range(_trail.size() - 1, 0, -1):
		var gp: Vector2 = _trail[i]
		var lp := gp - global_position
		var a := 0.32 * (1.0 - float(i) / 7.0)
		draw_rect(Rect2(lp.x - 11.0, lp.y - 13.0, 22.0, 26.0), Color(COL_BODY, a))
	# Squash & stretch, anchored at the feet
	draw_set_transform(Vector2(0.0, 14.0 * (1.0 - _sy)), 0.0, Vector2(_sx, _sy))
	# 24 x 28 px pink square with two white eye dots
	draw_rect(Rect2(-12.0, -14.0, 24.0, 28.0), COL_BODY)
	var eye_offset_x := 3.0 * _facing
	draw_circle(Vector2(-3.0 + eye_offset_x, -4.0), 2.6, COL_EYE)
	draw_circle(Vector2(5.0 + eye_offset_x, -4.0), 2.6, COL_EYE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
