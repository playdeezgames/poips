// Browser layer: wireframe 3D drawing (Pair the Tiles' renderer and look), sounds, saving and input
// routing. Rules and state live in package game.
#+build js
package main

import "base:runtime"
import "core:fmt"
import "core:math"
import "poips:game"

foreign import canvas "canvas"
@(default_calling_convention = "contextless")
foreign canvas {
	// rgb is 0xRRGGBB; coordinates are logical pixels, y down.
	clear_screen :: proc(rgb: u32) ---
	// A filled polygon of n points (x, y pairs), outlined. fill_alpha 0 leaves it hollow.
	poly :: proc(pts: [^]f32, n: i32, fill: u32, fill_alpha: f32, line: u32, dashed: bool) ---
	line :: proc(x1, y1, x2, y2: f32, rgb: u32) ---
	play_sound :: proc(sound: i32) ---
	// Bitmap text (m5x7). y is the baseline; x is the centre when centered.
	draw_text :: proc(x, y: f32, text: string, rgb: u32, scale: i32, centered: bool) ---
	// Kept between visits in localStorage: 0..2 boards cleared at each size, 3..5 the best times in
	// tenths of a second, 6 the last size picked.
	load_count :: proc(which: i32) -> i32 ---
	save_count :: proc(which, value: i32) ---
	random_seed :: proc() -> f64 ---
}

W :: 320
H :: 200
HORIZON :: 100
FOV_DEG :: 70
PITCH_DEG :: 74 // nearly top-down, as Pair the Tiles (the user's camera there, December 11, 2026)
NEAR :: 0.05

BG :: 0x050a07
FLOOR_LINE :: 0x1c4a2e
FURNITURE :: 0x3fa866
TILE_LINE :: 0x4f7a5a
TILE_FILL :: 0x0b1a11
LOCK_FILL :: 0x2a2410
LOCK_LINE :: 0xb08a3a
HILITE :: 0xffffff
TEXT :: 0xd8f5dc
DIM :: 0x6f9a7a
AMBER :: 0xf2c14e
LIT :: 0x5ac8fa // the copier's cyan
UNLIT :: 0xe86fd0 // the tapes' magenta
SOURCE :: 0xff8a5c // the cardboard amber

// A tile, in cells (a cell is 1 by 1).
TILE_W :: 0.9
TILE_H :: 0.3
LOCK_SINK :: 0.12 // a locked tile sits lower
PIPE_W :: 0.13 // half the pipe's width
PIPE_H :: 0.12

V3 :: [3]f32

Cam :: struct {
	pos:  V3,
	f, r: V3,
}

ctx: runtime.Context
state: game.Game
cam: Cam
focal: f32
pitch_cos, pitch_sin: f32
anim: f32
saved_cleared: [len(game.SIZES)]int
saved_best: [len(game.SIZES)]f32
saved_size: int

main :: proc() {
	ctx = context
	seed := u64(random_seed())
	size := int(load_count(6))
	state = game.new_game(seed, size)
	for s in 0 ..< len(game.SIZES) {
		state.cleared[s] = int(load_count(i32(s)))
		state.best[s] = f32(load_count(i32(3 + s))) / 10
	}
	saved_cleared, saved_best, saved_size = state.cleared, state.best, state.size
	focal = (W / 2) / math.tan(f32(FOV_DEG) * math.PI / 360)
	pitch_cos, pitch_sin = math.cos(f32(PITCH_DEG) * math.PI / 180), math.sin(f32(PITCH_DEG) * math.PI / 180)
}

@(export)
press :: proc "c" (cmd: i32) {
	context = ctx
	if cmd < 0 || cmd > i32(max(game.Command)) {return}
	game.press(&state, game.Command(cmd))
}

// A click or tap at logical pixel (x, y). As the original: the left button (or a tap) turns the tile
// left (anticlockwise), the right button turns it right, the middle (or shift with the left) locks.
@(export)
click :: proc "c" (x, y: f32, button: i32) {
	context = ctx
	switch state.phase {
	case .Title:
		if y >= SIZE_Y - 10 && y <= SIZE_Y + 4 {
			for s in 0 ..< len(game.SIZES) {
				if abs(x - size_x(s)) < 26 {
					if s == state.size {game.press(&state, .Turn)} else {game.choose_size(&state, s)}
					return
				}
			}
		}
		game.press(&state, .New if y >= ABOUT_Y && y < TITLE_BOTTOM else .Turn)
		return
	case .About, .Won:
		game.press(&state, .Turn)
		return
	case .Play:
	}
	if y >= STRIP_Y {
		b := int(x / (W / f32(len(BUTTONS))))
		if b >= 0 && b < len(BUTTONS) {game.press(&state, BUTTONS[b].cmd)}
		return
	}
	if i := cell_at(x, y); i >= 0 {game.click(&state, i, button == 2, button == 1)}
}

// The pointer moving over a tile puts the cursor on it.
@(export)
hover :: proc "c" (x, y: f32) {
	context = ctx
	if state.phase != .Play || y >= STRIP_Y {return}
	if i := cell_at(x, y); i >= 0 {state.cursor = i}
}

// QA: advance the game by secs in 60 Hz frames and draw, for a browser that is not running frames.
@(export)
qa_advance :: proc "c" (secs: f32) {
	context = ctx
	for t: f32 = 0; t < secs; t += 1.0 / 60 {tick(1.0 / 60)}
	draw()
	free_all(context.temp_allocator)
}

// QA: sets every tile right but one, which is left a quarter turn back with the cursor on it.
@(export)
qa_nearly_solve :: proc "c" () -> i32 {
	context = ctx
	g := &state
	if g.phase != .Play {return -1}
	last := -1
	for i in 0 ..< game.cell_count(g) {
		c := &g.cells[i]
		c.mask = c.sol
		if !c.locked && game.arms(c.mask) == 1 {last = i}
	}
	if last >= 0 {
		g.cells[last].mask = game.rotate_ccw(g.cells[last].sol)
		g.cursor = last
	}
	game.relight(g)
	return i32(last)
}

tick :: proc(dt: f32) {
	anim += dt
	game.update(&state, dt)
	for s in game.take_sounds(&state) {play_sound(i32(s))}
	for s in 0 ..< len(game.SIZES) {
		if state.cleared[s] != saved_cleared[s] {
			saved_cleared[s] = state.cleared[s]
			save_count(i32(s), i32(state.cleared[s]))
		}
		if state.best[s] != saved_best[s] {
			saved_best[s] = state.best[s]
			save_count(i32(3 + s), i32(math.round(state.best[s] * 10)))
		}
	}
	if state.size != saved_size {
		saved_size = state.size
		save_count(6, i32(state.size))
	}
}

@(export)
step :: proc(dt: f64, c: runtime.Context) -> bool {
	context = ctx
	tick(f32(min(dt, 0.1)))
	draw()
	free_all(context.temp_allocator)
	return true
}

// --- Camera and projection -------------------------------------------------------------------

// A fixed camera south of the board, looking north and steeply down at its middle. It stands back far
// enough for the board size to fit between the HUD strips.
make_cam :: proc() -> Cam {
	f := V3{0, 0, -1}
	r := V3{1, 0, 0}
	bw, bh := f32(state.w), f32(state.h)
	dist := max(bw * focal / 290, bh * pitch_sin * focal / 150) + 1.2
	target := V3{bw / 2, 0, bh / 2 + 0.25}
	pos := target - f * (dist * pitch_cos) + V3{0, dist * pitch_sin, 0}
	return {pos, f, r}
}

to_cam :: proc(p: V3) -> V3 {
	d := p - cam.pos
	y, z := d.y, d.x * cam.f.x + d.z * cam.f.z
	return {d.x * cam.r.x + d.z * cam.r.z, y * pitch_cos + z * pitch_sin, z * pitch_cos - y * pitch_sin}
}

project :: proc(c: V3) -> (x, y: f32) {
	return W / 2 + c.x / c.z * focal, HORIZON - c.y / c.z * focal
}

// Clips a camera-space polygon to the near plane and draws it.
draw_cam_poly :: proc(pts: []V3, fill: u32, fill_alpha: f32, line_rgb: u32, dashed := false) {
	clipped: [24]V3
	n := 0
	for i in 0 ..< len(pts) {
		a := pts[i]
		b := pts[(i + 1) % len(pts)]
		a_in, b_in := a.z >= NEAR, b.z >= NEAR
		if a_in {
			clipped[n] = a
			n += 1
		}
		if a_in != b_in {
			t := (NEAR - a.z) / (b.z - a.z)
			clipped[n] = a + (b - a) * t
			n += 1
		}
	}
	if n < 3 {return}
	flat: [48]f32
	for i in 0 ..< n {
		flat[i * 2], flat[i * 2 + 1] = project(clipped[i])
	}
	poly(&flat[0], i32(n), fill, fill_alpha, line_rgb, dashed)
}

fill_world_poly :: proc(pts: []V3, fill: u32, fill_alpha: f32, line_rgb: u32, dashed := false) {
	c: [16]V3
	for p, i in pts {c[i] = to_cam(p)}
	draw_cam_poly(c[:len(pts)], fill, fill_alpha, line_rgb, dashed)
}

draw_world_line :: proc(a, b: V3, rgb: u32) {
	ca, cb := to_cam(a), to_cam(b)
	if ca.z < NEAR && cb.z < NEAR {return}
	if ca.z < NEAR {ca = ca + (cb - ca) * ((NEAR - ca.z) / (cb.z - ca.z))}
	if cb.z < NEAR {cb = cb + (ca - cb) * ((NEAR - cb.z) / (ca.z - cb.z))}
	x1, y1 := project(ca)
	x2, y2 := project(cb)
	line(x1, y1, x2, y2, rgb)
}

BOX_FACES := [6][4]int{{0, 2, 6, 4}, {1, 3, 7, 5}, {0, 1, 5, 4}, {2, 3, 7, 6}, {0, 1, 3, 2}, {4, 5, 7, 6}}

// Draws the faces of a box (8 world corners) that face the camera, filled so it hides what is behind.
// Bit 0 of a corner's index is the high x, bit 1 the high y, bit 2 the high z (before any turning).
draw_box :: proc(world: [8]V3, fill: u32, fill_alpha: f32, line_rgb: u32) {
	corners: [8]V3
	centre: V3
	for p, i in world {
		corners[i] = to_cam(p)
		centre += corners[i]
	}
	centre /= 8
	for face in BOX_FACES {
		q := [4]V3{corners[face[0]], corners[face[1]], corners[face[2]], corners[face[3]]}
		fc := (q[0] + q[1] + q[2] + q[3]) / 4
		n := fc - centre
		if n.x * fc.x + n.y * fc.y + n.z * fc.z >= 0 {continue} // facing away
		draw_cam_poly(q[:], fill, fill_alpha, line_rgb)
	}
}

aabb :: proc(lo, hi: V3) -> (c: [8]V3) {
	for i in 0 ..< 8 {
		c[i] = {lo.x if i & 1 == 0 else hi.x, lo.y if i & 2 == 0 else hi.y, lo.z if i & 4 == 0 else hi.z}
	}
	return
}

draw_world_box :: proc(lo, hi: V3, fill: u32, fill_alpha: f32, line_rgb: u32) {
	draw_box(aabb(lo, hi), fill, fill_alpha, line_rgb)
}

// --- The board -------------------------------------------------------------------------------

cell_centre :: proc(i: int) -> V3 {
	return {f32(i % state.w) + 0.5, 0, f32(i / state.w) + 0.5}
}

tile_top :: proc(i: int) -> f32 {
	return TILE_H - (LOCK_SINK if state.cells[i].locked else 0)
}

top_quad :: proc(i: int, inset: f32 = 0) -> [4]V3 {
	c := cell_centre(i)
	y := tile_top(i)
	hw := TILE_W / 2 - inset
	return {{c.x - hw, y, c.z - hw}, {c.x + hw, y, c.z - hw}, {c.x + hw, y, c.z + hw}, {c.x - hw, y, c.z + hw}}
}

// Far to near, so nearer tiles and pipes paint over farther ones.
draw_order :: proc() -> (order: [game.MAX_CELLS]int, n: int) {
	key: [game.MAX_CELLS]f32
	n = game.cell_count(&state)
	for i in 0 ..< n {
		c := cell_centre(i)
		dx, dz := c.x - cam.pos.x, c.z - cam.pos.z
		key[i] = -(dx * dx + dz * dz)
		order[i] = i
	}
	for i in 1 ..< n {
		k := order[i]
		j := i - 1
		for j >= 0 && key[order[j]] > key[k] {
			order[j + 1] = order[j]
			j -= 1
		}
		order[j + 1] = k
	}
	return
}

// A box on the tile's face from local (x0, z0) to (x1, z1), turned by deg clockwise (seen from above)
// about the tile's centre. Local -z is the tile's north.
turned_box :: proc(c: V3, y0, y1, x0, z0, x1, z1, deg: f32) -> (w: [8]V3) {
	a := deg * math.PI / 180
	ca, sa := math.cos(a), math.sin(a)
	for i in 0 ..< 8 {
		lx := x0 if i & 1 == 0 else x1
		lz := z0 if i & 4 == 0 else z1
		w[i] = {c.x + lx * ca - lz * sa, y0 if i & 2 == 0 else y1, c.z + lx * sa + lz * ca}
	}
	return
}

draw_cell :: proc(i: int) {
	g := &state
	cell := g.cells[i]
	c := cell_centre(i)
	top := tile_top(i)
	cursor := g.cursor == i && g.phase == .Play
	edge: u32 = LOCK_LINE if cell.locked else TILE_LINE
	if cursor {edge = HILITE}
	fill: u32 = LOCK_FILL if cell.locked else TILE_FILL
	draw_world_box({c.x - TILE_W / 2, 0, c.z - TILE_W / 2}, {c.x + TILE_W / 2, top, c.z + TILE_W / 2}, fill, 1, edge)
	if cursor {
		q := top_quad(i, 0.06)
		fill_world_poly(q[:], HILITE, 0, HILITE, true)
	}
	// The pipe: one arm per direction, turned by what is left of the turn's animation.
	rgb: u32 = LIT if cell.lit else UNLIT
	if g.phase == .Won {rgb = LIT if int(anim * 3) % 2 == 0 || i != g.source else AMBER}
	alpha: f32 = 0.85 if cell.lit else 0.45
	y0, y1 := top, top + PIPE_H
	for d in 0 ..< 4 {
		if cell.mask & (1 << u8(d)) == 0 {continue}
		deg := f32(d) * 90 + cell.spin
		draw_box(turned_box(c, y0, y1, -PIPE_W, -0.5, PIPE_W, -PIPE_W, deg), rgb, alpha, rgb)
	}
	hub: f32 = PIPE_W
	hub_h: f32 = PIPE_H
	hub_rgb := rgb
	if i == g.source {
		hub, hub_h, hub_rgb = 0.24, PIPE_H * 2.2, SOURCE
	} else if game.arms(cell.mask) == 1 {
		hub = 0.2 // an end: a little terminal block
	}
	draw_box(turned_box(c, y0, y0 + hub_h, -hub, -hub, hub, hub, cell.spin), hub_rgb, alpha if i != g.source else 0.9, hub_rgb)
}

draw_table :: proc() {
	bw, bh := f32(state.w), f32(state.h)
	// A floor grid far below, then the table top.
	for k in -24 ..= 40 {
		x := f32(k)
		draw_world_line({x, -2.5, -12}, {x, -2.5, 24}, FLOOR_LINE)
	}
	for k in -12 ..= 24 {
		z := f32(k)
		draw_world_line({-24, -2.5, z}, {40, -2.5, z}, FLOOR_LINE)
	}
	draw_world_box({-0.5, -0.25, -0.5}, {bw + 0.5, 0, bh + 0.5}, BG, 1, FURNITURE)
}

// The tile whose face is under (x, y); -1 for none.
cell_at :: proc(x, y: f32) -> int {
	cam = make_cam()
	order, n := draw_order()
	for k := n - 1; k >= 0; k -= 1 {
		i := order[k]
		q := top_quad(i, -0.05) // the gap between tiles counts as the nearer tile
		px: [4][2]f32
		ok := true
		for p, j in q {
			cp := to_cam(p)
			if cp.z < NEAR {ok = false}
			px[j][0], px[j][1] = project(cp)
		}
		if ok && inside(px, x, y) {return i}
	}
	return -1
}

inside :: proc(q: [4][2]f32, x, y: f32) -> bool {
	pos, neg := false, false
	for i in 0 ..< 4 {
		a, b := q[i], q[(i + 1) % 4]
		cr := (b[0] - a[0]) * (y - a[1]) - (b[1] - a[1]) * (x - a[0])
		if cr > 0 {pos = true}
		if cr < 0 {neg = true}
	}
	return !(pos && neg)
}

// --- Screen ----------------------------------------------------------------------------------

STRIP_Y :: 187
SIZE_Y :: 128
ABOUT_Y :: 160 // the title's "about" line: a click from here to the panel's foot opens it
TITLE_BOTTOM :: 172

Button :: struct {
	label: string,
	cmd:   game.Command,
}
BUTTONS := [4]Button{{"Q left", .Back}, {"E right", .Turn}, {"Space lock", .Lock}, {"N new", .New}}

clock :: proc(secs: f32) -> string {
	s := int(secs)
	return fmt.tprintf("%d:%02d", s / 60, s % 60)
}

size_x :: proc(s: int) -> f32 {return W / 2 + f32(s - 1) * 60}

draw :: proc() {
	clear_screen(BG)
	cam = make_cam()
	draw_table()
	order, n := draw_order()
	for k in 0 ..< n {draw_cell(order[k])}
	switch state.phase {
	case .Title:
		draw_title()
	case .About:
		draw_about()
	case .Play:
		draw_hud()
	case .Won:
		draw_hud()
		draw_won()
	}
}

panel :: proc(x0, y0, x1, y1: f32) {
	pts := [8]f32{x0, y0, x1, y0, x1, y1, x0, y1}
	poly(&pts[0], 4, BG, 0.88, FURNITURE, false)
}

band :: proc(y0, y1: f32) {
	// Wider than the screen: the OpenGame build's canvas fills the window (tools/opengame.sh).
	pts := [8]f32{-2 * W, y0, 3 * W, y0, 3 * W, y1, -2 * W, y1}
	poly(&pts[0], 4, BG, 1, BG, false)
}

draw_hud :: proc() {
	g := &state
	band(-H, 12)
	if g.phase == .Play {band(STRIP_Y - 12, 2 * H)}
	n := game.cell_count(g)
	draw_text(4, 9, fmt.tprintf("LIT %d/%d", game.lit_count(g), n), TEXT, 1, false)
	draw_text(W / 2, 9, fmt.tprintf("MOVES %d", g.moves), TEXT, 1, true)
	draw_text(W - 30, 9, clock(g.time), TEXT, 1, false)
	if g.phase != .Play {return}
	draw_text(W / 2, STRIP_Y - 4, game.status(g), DIM, 1, true)
	bw := f32(W) / f32(len(BUTTONS))
	for b, i in BUTTONS {
		x := bw * f32(i)
		pts := [8]f32{x + 2, STRIP_Y, x + bw - 2, STRIP_Y, x + bw - 2, H - 2, x + 2, H - 2}
		poly(&pts[0], 4, BG, 1, FLOOR_LINE, false)
		draw_text(x + bw / 2, H - 4, b.label, DIM, 1, true)
	}
}

draw_title :: proc() {
	g := &state
	panel(30, 30, W - 30, TITLE_BOTTOM)
	draw_text(W / 2, 56, "POIPS!", AMBER, 2, true)
	draw_text(W / 2, 74, "Turn the pipes until every tile", TEXT, 1, true)
	draw_text(W / 2, 84, "lights up from the source.", TEXT, 1, true)
	draw_text(W / 2, 98, "Left click or Q turns left  right click or E right", DIM, 1, true)
	draw_text(W / 2, 108, "Space locks a tile  N new board", DIM, 1, true)
	for s in 0 ..< len(game.SIZES) {
		sel := s == g.size
		x := size_x(s)
		pts := [8]f32{x - 24, SIZE_Y - 10, x + 24, SIZE_Y - 10, x + 24, SIZE_Y + 4, x - 24, SIZE_Y + 4}
		poly(&pts[0], 4, AMBER if sel else BG, 0.25 if sel else 1, AMBER if sel else FLOOR_LINE, false)
		draw_text(x, SIZE_Y, fmt.tprintf("%dx%d", game.SIZES[s][0], game.SIZES[s][1]), AMBER if sel else DIM, 1, true)
	}
	draw_text(W / 2, 143, "Left and Right pick a size", DIM, 1, true)
	draw_text(W / 2, 155, "Press Space or click to start", HILITE if int(anim * 2) % 2 == 0 else TEXT, 1, true)
	draw_text(W / 2, 168, "N, or click here: about", DIM, 1, true)
	if g.cleared[g.size] > 0 {
		draw_text(W / 2, 186, fmt.tprintf("Boards cleared %d   Best %s", g.cleared[g.size], clock(g.best[g.size])), DIM, 1, true)
	}
}

draw_about :: proc() {
	panel(30, 30, W - 30, TITLE_BOTTOM)
	draw_text(W / 2, 54, "ABOUT", AMBER, 2, true)
	draw_text(W / 2, 70, "Poips!, a SPLORR!! game by TheGrumpyGameDev:", TEXT, 1, true)
	draw_text(W / 2, 80, "a remake of the 2020 pipe puzzle.", TEXT, 1, true)
	draw_text(W / 2, 96, "Made with an AI agent, Claude Code. It wrote", TEXT, 1, true)
	draw_text(W / 2, 106, "the code, drew the pictures, made the sounds and", TEXT, 1, true)
	draw_text(W / 2, 116, "drafted the text, at the author's direction.", TEXT, 1, true)
	draw_text(W / 2, 132, "Font: m5x7 by Daniel Linssen (CC0).", DIM, 1, true)
	draw_text(W / 2, 142, "Built with Odin.", DIM, 1, true)
	draw_text(W / 2, 162, "Space or click: back", HILITE if int(anim * 2) % 2 == 0 else TEXT, 1, true)
}

draw_won :: proc() {
	g := &state
	panel(56, 52, W - 56, 140)
	draw_text(W / 2, 74, "ALL LIT!", AMBER, 2, true)
	draw_text(W / 2, 92, fmt.tprintf("Time %s%s   Moves %d", clock(g.time), "  (best!)" if g.new_best else "", g.moves), TEXT, 1, true)
	draw_text(W / 2, 104, fmt.tprintf("%dx%d cleared %d   Best %s", g.w, g.h, g.cleared[g.size], clock(g.best[g.size])), DIM, 1, true)
	draw_text(W / 2, 120, "Space or click: another board", HILITE if int(anim * 2) % 2 == 0 else TEXT, 1, true)
	draw_text(W / 2, 132, "N: pick a size", DIM, 1, true)
}
