extends RefCounted
# Example levels for teaching Mario's 4-step level design (Kishotenketsu):
#   1 INTRODUCE  show the new idea where it is safe to try
#   2 DEVELOP    use it again with more challenge
#   3 TWIST      change it: use it in a surprising way
#   4 CONCLUDE   a final test, then the Flag
# The level is 80 tiles wide, so each step gets a 20-tile zone.
# Loaded through Level.load_from_dict(); no class_name needed.

const E := 0
const GROUND := 1
const SPIKES := 2
const SPRING := 3
const FLAG := 4
const START := 5
const COIN := 11
const WALKER := 12
const FLYER := 13

const ROWS := 20
const COLS := 80
const FLOOR := 17 # top row of normal ground

const GENERIC_CAPTIONS := [
	{"title": "1  INTRODUCE", "text": "Show one new idea where it's safe to try."},
	{"title": "2  DEVELOP", "text": "Use it again, with a bit more challenge."},
	{"title": "3  TWIST", "text": "Change it: use the idea in a surprising way."},
	{"title": "4  CONCLUDE", "text": "A final test of everything, then the Flag."},
]


static func names() -> Array:
	return ["Springs", "Enemies", "Final Test"]


static func build(name: String) -> Dictionary:
	match name:
		"Enemies":
			return _enemies()
		"Final Test":
			return _final_test()
	return _springs()


static func _blank() -> Array:
	var g: Array = []
	for y in ROWS:
		var row: Array = []
		row.resize(COLS)
		row.fill(E)
		g.append(row)
	return g


static func _ground(g: Array, x0: int, x1: int, top: int = FLOOR) -> void:
	for x in range(x0, x1 + 1):
		for y in range(top, ROWS):
			g[y][x] = GROUND


static func _block(g: Array, x0: int, x1: int, y0: int, y1: int) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			g[y][x] = GROUND


static func _finish(g: Array, theme: int, captions: Array, start: Vector2i) -> Dictionary:
	g[start.y][start.x] = START
	return {
		"version": 1,
		"theme": theme,
		"jump_tiles": 3.0,
		"start": [start.x, start.y],
		"grid": g,
		"captions": captions,
	}


# --------------------------------------------------------------- Springs
static func _springs() -> Dictionary:
	var g := _blank()
	# 1 INTRODUCE (0..19): flat, no pits. A wall too tall to jump, a spring in front.
	_ground(g, 0, 19)
	g[FLOOR - 1][9] = SPRING
	_block(g, 13, 14, FLOOR - 5, FLOOR - 1) # 5 tiles tall
	g[FLOOR - 8][13] = COIN

	# 2 DEVELOP (20..39): spring carries you over danger.
	_ground(g, 20, 24)
	g[FLOOR - 1][23] = SPRING
	# pit x25-27, then a higher ledge
	_ground(g, 28, 39, FLOOR - 2)
	for x in range(33, 36):
		g[FLOOR - 3][x] = SPIKES
	g[FLOOR - 3][31] = SPRING

	# 3 TWIST (40..59): spring becomes an elevator.
	_ground(g, 40, 59)
	g[FLOOR - 1][43] = SPRING
	_block(g, 46, 50, FLOOR - 6, FLOOR - 6)
	g[FLOOR - 7][48] = SPRING
	_block(g, 52, 59, FLOOR - 12, FLOOR - 12)
	_block(g, 56, 57, FLOOR - 11, FLOOR - 1)
	for x in range(52, 56):
		g[FLOOR - 1][x] = SPIKES
	g[FLOOR - 14][55] = COIN

	# 4 CONCLUDE (60..79): everything together, then the Flag.
	_ground(g, 60, 64)
	g[FLOOR - 1][63] = SPRING
	# pit x65-67
	_ground(g, 68, 79, FLOOR - 3)
	g[FLOOR - 4][72] = SPIKES
	g[FLOOR - 4][73] = SPIKES
	g[FLOOR - 7][66] = COIN
	g[FLOOR - 4][76] = FLAG
	var caps := [
		{"title": "1  INTRODUCE", "text": "A wall too tall to jump, and a spring. No pits, no danger: just try it."},
		{"title": "2  DEVELOP", "text": "Same spring, higher stakes: over a pit, then over spikes."},
		{"title": "3  TWIST", "text": "The low road is spikes. The spring is now an elevator: go UP."},
		{"title": "4  CONCLUDE", "text": "Use everything you learned. One last spring, then the Flag!"},
	]
	return _finish(g, 0, caps, Vector2i(3, FLOOR - 1))


# --------------------------------------------------------------- Enemies
static func _enemies() -> Dictionary:
	var g := _blank()
	# 1 INTRODUCE (0..19): one slow Walker on flat, safe ground.
	_ground(g, 0, 19)
	g[FLOOR - 1][9] = GROUND
	g[FLOOR - 1][18] = GROUND
	g[FLOOR - 1][13] = WALKER
	g[FLOOR - 4][13] = COIN

	# 2 DEVELOP (20..39): Walkers next to gaps and on steps.
	_ground(g, 20, 25)
	g[FLOOR - 1][21] = GROUND
	g[FLOOR - 1][23] = WALKER
	# gap 26-27
	_ground(g, 28, 33, FLOOR - 1)
	g[FLOOR - 2][31] = WALKER
	g[FLOOR - 5][30] = COIN
	_ground(g, 34, 39)
	g[FLOOR - 1][35] = GROUND
	g[FLOOR - 1][37] = WALKER
	g[FLOOR - 1][39] = GROUND

	# 3 TWIST (40..59): an enemy that FLIES.
	_ground(g, 40, 47)
	# gap 48-50 with a Flyer bobbing over it
	g[FLOOR - 4][49] = FLYER
	_ground(g, 51, 59)
	g[FLOOR - 4][55] = FLYER
	g[FLOOR - 4][58] = COIN

	# 4 CONCLUDE (60..79): Walker + Flyer together, then the Flag.
	_ground(g, 60, 66)
	g[FLOOR - 1][60] = GROUND
	g[FLOOR - 1][62] = WALKER
	g[FLOOR - 1][64] = GROUND
	# gap 67-69 guarded by a Flyer
	g[FLOOR - 4][68] = FLYER
	_ground(g, 70, 79)
	g[FLOOR - 1][73] = WALKER
	g[FLOOR - 1][75] = GROUND
	g[FLOOR - 1][77] = FLAG
	var caps := [
		{"title": "1  INTRODUCE", "text": "One slow Walker on safe ground. Jump on its head, or jump over it."},
		{"title": "2  DEVELOP", "text": "More Walkers, now next to gaps and on steps."},
		{"title": "3  TWIST", "text": "This enemy FLIES and can't be stomped. Watch it, then time your jump."},
		{"title": "4  CONCLUDE", "text": "Walkers and Flyers together. Put it all together and reach the Flag!"},
	]
	return _finish(g, 2, caps, Vector2i(3, FLOOR - 1))


# --------------------------------------------------------------- Final Test
static func _final_test() -> Dictionary:
	var g := _blank()
	# 1 INTRODUCE (0..19): both ideas again, safe and separate.
	_ground(g, 0, 19)
	g[FLOOR - 1][6] = GROUND
	g[FLOOR - 1][9] = WALKER
	g[FLOOR - 1][12] = GROUND
	g[FLOOR - 4][9] = COIN
	g[FLOOR - 1][14] = SPRING
	_block(g, 17, 18, FLOOR - 5, FLOOR - 1)

	# 2 DEVELOP (20..39): spring over a pit, landing on a Walker's ledge.
	_ground(g, 20, 23)
	g[FLOOR - 1][22] = SPRING
	# pit 24-26
	_ground(g, 27, 34, FLOOR - 2)
	g[FLOOR - 3][29] = GROUND
	g[FLOOR - 3][31] = WALKER
	g[FLOOR - 3][33] = GROUND
	_ground(g, 35, 39)
	g[FLOOR - 1][37] = SPIKES
	g[FLOOR - 1][38] = SPIKES

	# 3 TWIST (40..59): spring throws you over a wall and down onto a Walker; then a Flyer.
	_ground(g, 40, 51)
	g[FLOOR - 1][41] = SPRING
	_block(g, 44, 45, FLOOR - 6, FLOOR - 1)
	g[FLOOR - 8][44] = COIN
	g[FLOOR - 1][48] = WALKER
	g[FLOOR - 1][50] = GROUND
	# gap 52-54 with a Flyer
	g[FLOOR - 4][53] = FLYER
	_ground(g, 55, 59)

	# 4 CONCLUDE (60..79): spring jump past a Flyer, one last Walker, the Flag.
	_ground(g, 60, 64)
	g[FLOOR - 1][63] = SPRING
	# pit 65-67, Flyer high over it
	g[FLOOR - 9][66] = FLYER
	g[FLOOR - 7][66] = COIN
	_ground(g, 68, 79, FLOOR - 3)
	g[FLOOR - 4][70] = GROUND
	g[FLOOR - 4][73] = WALKER
	g[FLOOR - 4][75] = GROUND
	g[FLOOR - 4][77] = FLAG
	var caps := [
		{"title": "1  INTRODUCE", "text": "You already know springs and Walkers. Here they are again, safe and one at a time."},
		{"title": "2  DEVELOP", "text": "Spring over a pit onto a ledge, then deal with the Walker there."},
		{"title": "3  TWIST", "text": "The ideas combine: the spring throws you over a wall and down onto a Walker. Then a Flyer guards a gap."},
		{"title": "4  CONCLUDE", "text": "The final exam: a spring jump under a Flyer, one last Walker, then the Flag!"},
	]
	return _finish(g, 1, caps, Vector2i(3, FLOOR - 1))
