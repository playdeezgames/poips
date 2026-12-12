// Rules and state for Poips!: turn the pipe tiles until every tile connects to the source. No JS here;
// the browser layer in src/web draws it in wireframe 3D (Pair the Tiles' look) and routes input.
package game

// Board sizes offered on the title (columns by rows). The original was 16 by 16.
SIZES := [3][2]int{{8, 6}, {12, 9}, {16, 12}}
MAX_W :: 16
MAX_H :: 12
MAX_CELLS :: MAX_W * MAX_H

// Pipe directions as bits. North is up the screen (the camera looks north).
N :: u8(1)
E :: u8(2)
S :: u8(4)
W :: u8(8)
DX := [4]int{0, 1, 0, -1}
DZ := [4]int{-1, 0, 1, 0}

Cell :: struct {
	mask:   u8, // the pipe arms it has now
	sol:    u8, // the arms in the generated maze (one solution)
	locked: bool,
	lit:    bool,
	spin:   f32, // degrees still to turn in the picture (the turn animates; the mask already changed)
}

Phase :: enum u8 {
	Title,
	Play,
	Won,
}

// Order matches the page's command constants (web/index.html).
Command :: enum u8 {
	Up,
	Down,
	Left,
	Right,
	Turn, // clockwise
	Back, // anticlockwise
	Lock,
	Hint,
	Undo,
	New,
}

// Order matches SOUNDS in web/index.html.
Sound :: enum u8 {
	Step,
	Bump,
	Turn,
	Lock,
	Unlock,
	Undo,
	Won,
	Hint,
	Deal,
	Connect,
}

NOTE_SECS :: 3.0
HINT_SECS :: 1.5
SPIN_SPEED :: 900 // degrees a second
MAX_HISTORY :: 2048

Move :: struct {
	cell:   int,
	mask:   u8, // before the move
	locked: bool,
}

Game :: struct {
	phase:     Phase,
	size:      int, // index into SIZES
	w, h:      int,
	cells:     [MAX_CELLS]Cell,
	source:    int,
	cursor:    int,
	moves:     int,
	time:      f32,
	hints:     int,
	undos:     int,
	history:   [MAX_HISTORY]Move,
	undo_n:    int,
	hint_cell: int,
	hint_t:    f32,
	new_armed: bool,
	cleared:   [len(SIZES)]int, // boards cleared at each size, ever (kept by the page)
	best:      [len(SIZES)]f32, // fastest clear in seconds at each size, 0 none (kept by the page)
	new_best:  bool,
	note:      string,
	note_t:    f32,
	rng:       u64,
	sounds:    [16]Sound,
	n_sounds:  int,
}

new_game :: proc(seed: u64, size := 1) -> Game {
	g: Game
	g.rng = seed ~ 0x9e3779b97f4a7c15
	g.size = clamp(size, 0, len(SIZES) - 1)
	new_deal(&g)
	g.phase = .Title
	return g
}

// --- Random numbers (splitmix64; no core:math/rand, see the vault's Gotchas on wasm RNG) ---------

next :: proc(g: ^Game) -> u64 {
	g.rng += 0x9e3779b97f4a7c15
	z := g.rng
	z = (z ~ (z >> 30)) * 0xbf58476d1ce4e5b9
	z = (z ~ (z >> 27)) * 0x94d049bb133111eb
	return z ~ (z >> 31)
}

below :: proc(g: ^Game, n: int) -> int {
	if n <= 1 {return 0}
	return int(next(g) % u64(n)) // modulo in u64: int is 32 bits on wasm
}

// --- Pipes -----------------------------------------------------------------------------------

rotate_cw :: proc(m: u8) -> u8 {return ((m << 1) | (m >> 3)) & 0xf}
rotate_ccw :: proc(m: u8) -> u8 {return ((m >> 1) | (m << 3)) & 0xf}

arms :: proc(m: u8) -> int {return int(m & 1) + int((m >> 1) & 1) + int((m >> 2) & 1) + int((m >> 3) & 1)}

cell_count :: proc(g: ^Game) -> int {return g.w * g.h}

neighbour :: proc(g: ^Game, i, d: int) -> int {
	x, z := i % g.w + DX[d], i / g.w + DZ[d]
	if x < 0 || x >= g.w || z < 0 || z >= g.h {return -1}
	return z * g.w + x
}

// Lights every tile joined to the source by arms that meet; returns how many are lit.
relight :: proc(g: ^Game) -> int {
	n := cell_count(g)
	for i in 0 ..< n {g.cells[i].lit = false}
	stack: [MAX_CELLS]int
	stack[0] = g.source
	top := 1
	g.cells[g.source].lit = true
	lit := 1
	for top > 0 {
		top -= 1
		i := stack[top]
		for d in 0 ..< 4 {
			if g.cells[i].mask & (1 << u8(d)) == 0 {continue}
			j := neighbour(g, i, d)
			if j < 0 || g.cells[j].lit {continue}
			if g.cells[j].mask & (1 << u8((d + 2) % 4)) == 0 {continue}
			g.cells[j].lit = true
			lit += 1
			stack[top] = j
			top += 1
		}
	}
	return lit
}

lit_count :: proc(g: ^Game) -> int {
	n := 0
	for i in 0 ..< cell_count(g) {if g.cells[i].lit {n += 1}}
	return n
}

// --- Dealing ---------------------------------------------------------------------------------

// A random spanning tree over the grid (randomised Prim's, as the original's maze generator), so the
// unscrambled board lights every tile.
make_maze :: proc(g: ^Game) {
	n := cell_count(g)
	inside: [MAX_CELLS]bool
	queued: [MAX_CELLS]bool
	frontier: [MAX_CELLS]int
	nf := 0
	for i in 0 ..< n {g.cells[i] = {}}
	add :: proc(g: ^Game, i: int, inside, queued: ^[MAX_CELLS]bool, frontier: ^[MAX_CELLS]int, nf: ^int) {
		inside[i] = true
		for d in 0 ..< 4 {
			j := neighbour(g, i, d)
			if j >= 0 && !inside[j] && !queued[j] {
				queued[j] = true
				frontier[nf^] = j
				nf^ += 1
			}
		}
	}
	add(g, below(g, n), &inside, &queued, &frontier, &nf)
	for nf > 0 {
		k := below(g, nf)
		i := frontier[k]
		frontier[k] = frontier[nf - 1]
		nf -= 1
		dirs: [4]int
		nd := 0
		for d in 0 ..< 4 {
			j := neighbour(g, i, d)
			if j >= 0 && inside[j] {
				dirs[nd] = d
				nd += 1
			}
		}
		d := dirs[below(g, nd)]
		j := neighbour(g, i, d)
		g.cells[i].sol |= 1 << u8(d)
		g.cells[j].sol |= 1 << u8((d + 2) % 4)
		add(g, i, &inside, &queued, &frontier, &nf)
	}
}

new_deal :: proc(g: ^Game) {
	g.w, g.h = SIZES[g.size][0], SIZES[g.size][1]
	n := cell_count(g)
	make_maze(g)
	g.source = below(g, n)
	for {
		for i in 0 ..< n {
			c := &g.cells[i]
			c.mask = c.sol
			c.locked = arms(c.sol) == 4 // a cross looks the same every way, so it starts locked (as the original)
			if c.locked {continue}
			// Every other tile starts facing the wrong way (the user, December 12, 2026): one to three
			// quarter turns, and a straight turned half way round (which looks right) gets one more.
			for _ in 0 ..< 1 + below(g, 3) {c.mask = rotate_cw(c.mask)}
			if c.mask == c.sol {c.mask = rotate_cw(c.mask)}
		}
		if relight(g) < n {break}
	}
	g.phase = .Play
	g.cursor = g.source
	g.moves, g.time, g.hints, g.undos, g.undo_n = 0, 0, 0, 0, 0
	g.hint_t = 0
	g.new_armed = false
	g.new_best = false
	g.note, g.note_t = "", 0
}

// --- Commands --------------------------------------------------------------------------------

sound :: proc(g: ^Game, s: Sound) {
	if g.n_sounds < len(g.sounds) {
		g.sounds[g.n_sounds] = s
		g.n_sounds += 1
	}
}

take_sounds :: proc(g: ^Game) -> []Sound {
	n := g.n_sounds
	g.n_sounds = 0
	return g.sounds[:n]
}

say :: proc(g: ^Game, s: string) {
	g.note, g.note_t = s, NOTE_SECS
}

// Picks a board size on the title; a new size deals a fresh board behind the title.
choose_size :: proc(g: ^Game, want: int) {
	size := clamp(want, 0, len(SIZES) - 1)
	if size == g.size {return}
	g.size = size
	new_deal(g)
	g.phase = .Title
	sound(g, .Step)
}

press :: proc(g: ^Game, cmd: Command) {
	switch g.phase {
	case .Title:
		#partial switch cmd {
		case .Left, .Up:
			choose_size(g, g.size - 1)
		case .Right, .Down:
			choose_size(g, g.size + 1)
		case .Turn, .Back, .Lock:
			g.phase = .Play
			sound(g, .Deal)
		}
		return
	case .Won:
		#partial switch cmd {
		case .Turn, .Lock:
			new_deal(g)
			sound(g, .Deal)
		case .New, .Back:
			new_deal(g)
			g.phase = .Title
			sound(g, .Step)
		}
		return
	case .Play:
	}
	if cmd != .New {g.new_armed = false}
	switch cmd {
	case .Up:
		move_cursor(g, 0)
	case .Right:
		move_cursor(g, 1)
	case .Down:
		move_cursor(g, 2)
	case .Left:
		move_cursor(g, 3)
	case .Turn:
		turn(g, g.cursor, true)
	case .Back:
		turn(g, g.cursor, false)
	case .Lock:
		toggle_lock(g, g.cursor)
	case .Hint:
		hint(g)
	case .Undo:
		undo(g)
	case .New:
		if g.new_armed || g.moves == 0 {
			new_deal(g)
			g.phase = .Title
			sound(g, .Step)
		} else {
			g.new_armed = true
			sound(g, .Bump)
			say(g, "Press N again to give up this board.")
		}
	}
}

move_cursor :: proc(g: ^Game, d: int) {
	j := neighbour(g, g.cursor, d)
	if j < 0 {
		sound(g, .Bump)
		return
	}
	g.cursor = j
	sound(g, .Step)
}

record :: proc(g: ^Game, i: int) {
	if g.undo_n == MAX_HISTORY {
		copy(g.history[:], g.history[1:])
		g.undo_n -= 1
	}
	g.history[g.undo_n] = {i, g.cells[i].mask, g.cells[i].locked}
	g.undo_n += 1
}

turn :: proc(g: ^Game, i: int, clockwise: bool) {
	if i < 0 || i >= cell_count(g) {return}
	c := &g.cells[i]
	if c.locked {
		sound(g, .Bump)
		say(g, "Locked. Space unlocks it." if arms(c.mask) < 4 else "A cross turns to itself.")
		return
	}
	record(g, i)
	before := lit_count(g)
	if clockwise {
		c.mask = rotate_cw(c.mask)
		c.spin -= 90
	} else {
		c.mask = rotate_ccw(c.mask)
		c.spin += 90
	}
	g.moves += 1
	g.hint_t = 0
	after_moved(g, before)
}

// Lights up after a change; wins when every tile is lit.
after_moved :: proc(g: ^Game, before: int) {
	lit := relight(g)
	if lit == cell_count(g) {
		win(g)
		return
	}
	sound(g, .Connect if lit > before else .Turn)
}

toggle_lock :: proc(g: ^Game, i: int) {
	if i < 0 || i >= cell_count(g) {return}
	c := &g.cells[i]
	if arms(c.mask) == 4 {
		sound(g, .Bump)
		say(g, "A cross turns to itself; it stays locked.")
		return
	}
	record(g, i)
	c.locked = !c.locked
	sound(g, .Lock if c.locked else .Unlock)
}

// Points at a tile and turns it (a click); clockwise false turns it left, lock toggles its lock.
click :: proc(g: ^Game, i: int, clockwise: bool, lock: bool) {
	if g.phase != .Play {
		press(g, .Turn)
		return
	}
	if i < 0 || i >= cell_count(g) {return}
	g.new_armed = false
	g.cursor = i
	if lock {
		toggle_lock(g, i)
	} else {
		turn(g, i, clockwise)
	}
}

// Sets one tile the way the generated maze has it, and locks it. Prefers the tile nearest the cursor;
// a wrongly locked tile is fixed too.
hint :: proc(g: ^Game) {
	cx, cz := g.cursor % g.w, g.cursor / g.w
	best, best_d := -1, 1 << 30
	for i in 0 ..< cell_count(g) {
		c := g.cells[i]
		if c.mask == c.sol && c.locked {continue}
		if c.mask == c.sol && arms(c.mask) == 4 {continue}
		dx, dz := i % g.w - cx, i / g.w - cz
		d := dx * dx + dz * dz
		if c.mask == c.sol {d += 10000} // already right: only lock it once nothing is wrong
		if d < best_d {best, best_d = i, d}
	}
	if best < 0 {
		sound(g, .Bump)
		say(g, "Every tile is set and locked.")
		return
	}
	record(g, best)
	g.cells[best].mask = g.cells[best].sol
	g.cells[best].locked = true
	g.cursor = best
	g.hints += 1
	g.hint_cell, g.hint_t = best, HINT_SECS
	lit := relight(g)
	if lit == cell_count(g) {
		win(g)
		return
	}
	sound(g, .Hint)
}

undo :: proc(g: ^Game) {
	if g.undo_n == 0 {
		sound(g, .Bump)
		say(g, "Nothing to undo.")
		return
	}
	g.undo_n -= 1
	m := g.history[g.undo_n]
	c := &g.cells[m.cell]
	if c.mask == rotate_cw(m.mask) {c.spin += 90}
	if c.mask == rotate_ccw(m.mask) && c.mask != rotate_cw(m.mask) {c.spin -= 90}
	c.mask, c.locked = m.mask, m.locked
	g.cursor = m.cell
	g.undos += 1
	g.hint_t = 0
	relight(g)
	sound(g, .Undo)
}

win :: proc(g: ^Game) {
	g.phase = .Won
	g.cleared[g.size] += 1
	g.new_best = g.best[g.size] == 0 || g.time < g.best[g.size]
	if g.new_best {g.best[g.size] = g.time}
	sound(g, .Won)
}

update :: proc(g: ^Game, dt: f32) {
	if g.phase == .Play {g.time += dt}
	g.hint_t = max(0, g.hint_t - dt)
	g.note_t = max(0, g.note_t - dt)
	step := SPIN_SPEED * dt
	for i in 0 ..< cell_count(g) {
		c := &g.cells[i]
		if c.spin > 0 {c.spin = max(0, c.spin - step)}
		if c.spin < 0 {c.spin = min(0, c.spin + step)}
	}
}

// The bottom line: what pressing would do now.
status :: proc(g: ^Game) -> string {
	if g.note_t > 0 {return g.note}
	if g.new_armed {return "Press N again to give up this board."}
	if g.cursor < 0 {return ""}
	c := g.cells[g.cursor]
	if arms(c.mask) == 4 {return "A cross: it fits every way."}
	if c.locked {return "Locked. Space unlocks it."}
	if g.cursor == g.source {return "The source. Q turns it left, E right, Space locks."}
	return "Q turns it left, E turns it right, Space locks it."
}
