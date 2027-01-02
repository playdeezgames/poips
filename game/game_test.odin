#+build !js
package game

import "core:testing"

started :: proc(seed: u64, size := 1) -> Game {
	g := new_game(seed, size)
	press(&g, .Turn) // past the title
	return g
}

// The generated maze is a spanning tree: arms meet in pairs, cells - 1 links, and it lights every tile.
@(test)
maze_is_a_spanning_tree :: proc(t: ^testing.T) {
	for size in 0 ..< len(SIZES) {
		for seed in 1 ..= 20 {
			g := started(u64(seed), size)
			n := cell_count(&g)
			links := 0
			for i in 0 ..< n {
				c := g.cells[i]
				testing.expect(t, c.sol != 0, "no empty tile")
				for d in 0 ..< 4 {
					if c.sol & (1 << u8(d)) == 0 {continue}
					j := neighbour(&g, i, d)
					testing.expect(t, j >= 0, "no arm off the board")
					if j >= 0 {
						testing.expect(t, g.cells[j].sol & (1 << u8((d + 2) % 4)) != 0, "arms meet")
					}
					links += 1
				}
			}
			testing.expect_value(t, links / 2, n - 1)
			for i in 0 ..< n {g.cells[i].mask = g.cells[i].sol}
			testing.expect_value(t, relight(&g), n)
		}
	}
}

@(test)
deal_starts_unsolved_and_turned :: proc(t: ^testing.T) {
	for seed in 1 ..= 30 {
		g := started(u64(seed))
		n := cell_count(&g)
		testing.expect(t, lit_count(&g) < n)
		testing.expect(t, g.cells[g.source].lit)
		for i in 0 ..< n {
			c := g.cells[i]
			testing.expect_value(t, arms(c.mask), arms(c.sol))
			testing.expect_value(t, c.locked, arms(c.sol) == 4)
			if arms(c.sol) < 4 {testing.expect(t, c.mask != c.sol, "every tile but a cross starts wrong")}
		}
	}
}

@(test)
sizes :: proc(t: ^testing.T) {
	g := new_game(3, 0)
	testing.expect_value(t, g.w * g.h, 48)
	press(&g, .Right)
	press(&g, .Right)
	testing.expect_value(t, g.size, 2)
	testing.expect_value(t, g.w, 16)
	testing.expect_value(t, g.h, 12)
	testing.expect(t, g.phase == .Title)
	press(&g, .Right)
	testing.expect_value(t, g.size, 2)
	press(&g, .Turn)
	testing.expect(t, g.phase == .Play)
}

turnable :: proc(g: ^Game) -> int {
	for i in 0 ..< cell_count(g) {if !g.cells[i].locked && arms(g.cells[i].mask) == 1 {return i}}
	return -1
}

@(test)
turn_and_lock :: proc(t: ^testing.T) {
	g := started(5)
	i := turnable(&g)
	testing.expect(t, i >= 0)
	g.cursor = i
	m := g.cells[i].mask
	press(&g, .Turn)
	testing.expect_value(t, g.cells[i].mask, rotate_cw(m))
	press(&g, .Back)
	press(&g, .Back)
	testing.expect_value(t, g.cells[i].mask, rotate_ccw(m))
	testing.expect_value(t, g.moves, 3)
	press(&g, .Lock)
	testing.expect(t, g.cells[i].locked)
	press(&g, .Turn)
	testing.expect_value(t, g.cells[i].mask, rotate_ccw(m))
	testing.expect_value(t, g.moves, 3)
	press(&g, .Lock)
	testing.expect(t, !g.cells[i].locked)
	press(&g, .Turn)
	testing.expect_value(t, g.cells[i].mask, m)
}

@(test)
rotation :: proc(t: ^testing.T) {
	testing.expect_value(t, rotate_cw(N), E)
	testing.expect_value(t, rotate_cw(W), N)
	testing.expect_value(t, rotate_ccw(N), W)
	testing.expect_value(t, rotate_cw(N | E), E | S)
	for m in u8(0) ..< 16 {
		testing.expect_value(t, rotate_ccw(rotate_cw(m)), m)
		testing.expect_value(t, rotate_cw(rotate_cw(rotate_cw(rotate_cw(m)))), m)
	}
}

// Turning every tile to the maze's way clears any board, and a clear is counted with its time.
@(test)
turning_clears_the_board :: proc(t: ^testing.T) {
	for size in 0 ..< len(SIZES) {
		g := started(u64(40 + size), size)
		update(&g, 0.5)
		for i in 0 ..< cell_count(&g) {
			for k := 0; k < 4 && g.phase == .Play && g.cells[i].mask != g.cells[i].sol; k += 1 {
				g.cursor = i
				press(&g, .Turn)
			}
		}
		testing.expect(t, g.phase == .Won)
		testing.expect_value(t, g.cleared[size], 1)
		testing.expect(t, g.best[size] > 0)
	}
}

// Setting every tile right but one, then turning that one, wins.
@(test)
turning_the_last_tile_wins :: proc(t: ^testing.T) {
	g := started(9)
	i := turnable(&g)
	for k in 0 ..< cell_count(&g) {g.cells[k].mask = g.cells[k].sol}
	g.cells[i].mask = rotate_ccw(g.cells[i].sol)
	relight(&g)
	testing.expect(t, g.phase == .Play)
	g.cursor = i
	press(&g, .Turn)
	testing.expect(t, g.phase == .Won)
	press(&g, .Turn)
	testing.expect(t, g.phase == .Play)
	testing.expect_value(t, g.moves, 0)
}

@(test)
new_board_needs_two_presses :: proc(t: ^testing.T) {
	g := started(11)
	g.cursor = turnable(&g)
	press(&g, .Turn)
	press(&g, .New)
	testing.expect(t, g.phase == .Play && g.new_armed)
	press(&g, .New)
	testing.expect(t, g.phase == .Title)
}

@(test)
cursor_stays_on_board :: proc(t: ^testing.T) {
	g := started(2, 0)
	g.cursor = 0
	press(&g, .Up)
	press(&g, .Left)
	testing.expect_value(t, g.cursor, 0)
	press(&g, .Right)
	press(&g, .Down)
	testing.expect_value(t, g.cursor, g.w + 1)
}

@(test)
about_opens_from_the_title_and_goes_back :: proc(t: ^testing.T) {
	g := new_game(5)
	deal := g.cells
	press(&g, .New)
	testing.expect_value(t, g.phase, Phase.About)
	press(&g, .Right) // no size picking from here
	testing.expect_value(t, g.size, 1)
	testing.expect_value(t, g.phase, Phase.About)
	press(&g, .Lock)
	testing.expect_value(t, g.phase, Phase.Title)
	testing.expect(t, g.cells == deal, "the board behind the title is kept")
	press(&g, .Lock)
	testing.expect_value(t, g.phase, Phase.Play)
}
