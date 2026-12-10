extends RefCounted
# Example levels for teaching Mario's 4-step level design (Kishotenketsu):
#   1 INTRODUCE  show the new idea where it is safe to try
#   2 DEVELOP    use it again with more challenge
#   3 TWIST      change it: use it in a surprising way
#   4 CONCLUDE   a final test, then the Flag
# The level is 120 tiles wide, so each step gets a 30-tile zone.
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
const COLS := 120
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
	# 1 INTRODUCE: flat, no pits. A wall too tall to jump, a spring in front.
	_ground(g, 0, 29)
	g[FLOOR - 1][11] = SPRING
	_block(g, 15, 16, FLOOR - 5, FLOOR - 1) # 5 tiles tall
	g[FLOOR - 8][15] = COIN # floats over the wall, on the spring's arc

	# 2 DEVELOP: the spring now carries you over danger.
	_ground(g, 30, 36)
	g[FLOOR - 1][35] = SPRING
	# pit x37-40, then a higher ledge
	_ground(g, 41, 59, FLOOR - 2)
	for x in range(48, 53):
		g[FLOOR - 3][x] = SPIKES # spike bed on the ledge
	g[FLOOR - 3][46] = SPRING

	# 3 TWIST: the spring becomes an elevator. The low road is a spiky dead
	# end; the only way on is UP, spring by spring, to a high walkway.
	_ground(g, 60, 89)
	g[FLOOR - 1][64] = SPRING
	_block(g, 68, 73, FLOOR - 6, FLOOR - 6) # ledge 1 (6 up)
	g[FLOOR - 7][71] = SPRING
	_block(g, 75, 88, FLOOR - 12, FLOOR - 12) # high walkway (12 up)
	_block(g, 82, 83, FLOOR - 11, FLOOR - 1) # wall under the walkway: low road ends
	for x in range(76, 82):
		g[FLOOR - 1][x] = SPIKES
	g[FLOOR - 14][80] = COIN # reward up on the walkway

	# 4 CONCLUDE: everything together, then the Flag.
	_ground(g, 90, 95)
	g[FLOOR - 1][94] = SPRING
	# pit x96-99
	_ground(g, 100, 119, FLOOR - 3)
	g[FLOOR - 4][105] = SPIKES
	g[FLOOR - 4][106] = SPIKES
	g[FLOOR - 7][98] = COIN # over the pit, on the spring's arc
	g[FLOOR - 4][114] = FLAG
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
	# Walkers turn around at walls and edges, so 1-tile bumps keep each one
	# in its own zone (players hop over them easily).
	# 1 INTRODUCE: one slow Walker on flat, safe ground.
	_ground(g, 0, 29)
	g[FLOOR - 1][13] = GROUND
	g[FLOOR - 1][27] = GROUND
	g[FLOOR - 1][20] = WALKER
	g[FLOOR - 4][20] = COIN # jump over the Walker to grab it

	# 2 DEVELOP: Walkers next to gaps and on steps.
	_ground(g, 30, 37)
	g[FLOOR - 1][31] = GROUND
	g[FLOOR - 1][35] = WALKER
	# gap 38-39
	_ground(g, 40, 46, FLOOR - 1)
	g[FLOOR - 2][44] = WALKER
	g[FLOOR - 5][43] = COIN
	_ground(g, 47, 59)
	g[FLOOR - 1][49] = GROUND
	g[FLOOR - 1][53] = WALKER
	g[FLOOR - 1][56] = WALKER
	g[FLOOR - 1][58] = GROUND

	# 3 TWIST: an enemy that FLIES. You can't stomp it: time your jump.
	_ground(g, 60, 71)
	# gap 72-74 with a Flyer bobbing over it
	g[FLOOR - 4][73] = FLYER
	_ground(g, 75, 89)
	g[FLOOR - 4][83] = FLYER
	g[FLOOR - 4][87] = COIN

	# 4 CONCLUDE: Walker + Flyer together, then the Flag.
	_ground(g, 90, 99)
	g[FLOOR - 1][90] = GROUND
	g[FLOOR - 1][93] = WALKER
	g[FLOOR - 1][95] = GROUND # Walker patrols 91-94; 4 tiles of run-up to the gap
	# gap 100-102 guarded by a Flyer
	g[FLOOR - 4][101] = FLYER
	_ground(g, 103, 119)
	g[FLOOR - 1][109] = WALKER
	g[FLOOR - 1][112] = GROUND
	g[FLOOR - 1][115] = FLAG
	var caps := [
		{"title": "1  INTRODUCE", "text": "One slow Walker on safe ground. Jump on its head, or jump over it."},
		{"title": "2  DEVELOP", "text": "More Walkers, now next to gaps and on steps."},
		{"title": "3  TWIST", "text": "This enemy FLIES and can't be stomped. Watch it, then time your jump."},
		{"title": "4  CONCLUDE", "text": "Walkers and Flyers together. Put it all together and reach the Flag!"},
	]
	return _finish(g, 2, caps, Vector2i(3, FLOOR - 1))


# --------------------------------------------------------------- Final Test
# Springs + Walkers + Flyers combined. Players who learned each idea in the
# two example levels can read this level at a glance: that is the payoff of
# the 4-step method.
static func _final_test() -> Dictionary:
	var g := _blank()
	# 1 INTRODUCE (review): both ideas again, safe and separate.
	_ground(g, 0, 29)
	g[FLOOR - 1][6] = GROUND
	g[FLOOR - 1][12] = WALKER # patrols 7-17
	g[FLOOR - 1][18] = GROUND
	g[FLOOR - 4][12] = COIN
	g[FLOOR - 1][22] = SPRING
	_block(g, 25, 26, FLOOR - 5, FLOOR - 1) # wall: needs the spring

	# 2 DEVELOP: spring over a pit, landing on a Walker's ledge.
	_ground(g, 30, 35)
	g[FLOOR - 1][34] = SPRING
	# pit 36-39
	_ground(g, 40, 51, FLOOR - 2)
	g[FLOOR - 3][44] = GROUND # safe landing strip 40-43, then the Walker
	g[FLOOR - 3][47] = WALKER # patrols 45-49
	g[FLOOR - 3][50] = GROUND
	_ground(g, 52, 59)
	g[FLOOR - 1][57] = SPIKES # room to land after the ledge, then hop
	g[FLOOR - 1][58] = SPIKES

	# 3 TWIST: the ideas combine. The spring throws you over a wall and down
	# onto a Walker; then a Flyer guards a gap.
	_ground(g, 60, 78)
	g[FLOOR - 1][61] = SPRING
	_block(g, 64, 65, FLOOR - 6, FLOOR - 1) # too tall to jump
	g[FLOOR - 8][65] = COIN
	g[FLOOR - 1][70] = WALKER # patrols 66-75 behind the wall: stomp it as you land
	g[FLOOR - 1][76] = GROUND
	# 2 tiles of run-up, then gap 79-81 with a Flyer
	g[FLOOR - 4][80] = FLYER
	_ground(g, 82, 89)

	# 4 CONCLUDE: spring jump past a Flyer, one last Walker, the Flag.
	_ground(g, 90, 95)
	g[FLOOR - 1][93] = SPRING
	# pit 96-99, Flyer high over it
	g[FLOOR - 9][97] = FLYER
	g[FLOOR - 7][98] = COIN
	_ground(g, 100, 119, FLOOR - 3)
	g[FLOOR - 4][104] = GROUND
	g[FLOOR - 4][108] = WALKER
	g[FLOOR - 4][112] = GROUND
	g[FLOOR - 4][116] = FLAG
	var caps := [
		{"title": "1  INTRODUCE", "text": "You already know springs and Walkers. Here they are again, safe and one at a time."},
		{"title": "2  DEVELOP", "text": "Spring over a pit onto a ledge, then deal with the Walker there."},
		{"title": "3  TWIST", "text": "The ideas combine: the spring throws you over a wall and down onto a Walker. Then a Flyer guards a gap."},
		{"title": "4  CONCLUDE", "text": "The final exam: a spring jump under a Flyer, one last Walker, then the Flag!"},
	]
	return _finish(g, 1, caps, Vector2i(3, FLOOR - 1))
