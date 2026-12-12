# Poips!: design record

## The user's decisions

- December 12, 2026: "i have a game called poips. i want to remake it in the style of 'pair the tiles'".
- December 12, 2026: board size is picked per deal on the title (8 by 6, 12 by 9, 16 by 12), not the
  original's fixed 16 by 16.
- December 12, 2026: the remake is a port in this repo (`playdeezgames/poips`); the Defold source leaves
  before any ship and stays in git history.

## From the original (2020, Defold)

- A random spanning-tree maze (randomised Prim's) over the grid; a random source tile; every tile turned a
  random number of quarter turns. Win when every tile is lit (joined to the source by arms that meet).
- Turn clockwise or back; lock a tile so it can't turn. Crosses start locked. Moves and time are counted.

## Provisional choices (the agent's, December 12, 2026; confirm with the user)

- Pair the Tiles' look: fixed camera from the south pitched 74 degrees, wireframe boxes on a table over a
  floor grid, dark green palette, m5x7 text, 320 by 200. Unlit pipes magenta, lit pipes cyan, the source
  an amber block. Locked tiles sit lower with an amber outline. Turns animate (a tenth of a second).
- The camera stands back per board size so the whole board fits between the HUD bands.
- H hint sets the wrong tile nearest the cursor the way the generated maze has it, and locks it (counted).
- U undoes turns, locks and hints. N on the title picks a size; mid-board N needs a second press.
- Controls: arrows or WASD move, Space/Enter/E turn, Q turns back, L or X locks. Mouse: left click turns,
  right click turns back, middle click or shift-click locks; a button strip (back, lock, hint, undo, new)
  for touch. Gamepad: A turn, B back, X lock, Y hint, LB undo, Back or Start new.
- Boards cleared and the best time per size, and the last size, are kept in `localStorage`.
- Effect sounds only. The original's Komiku soundtrack and Karmatic Arcade font are not used (licences
  unchecked, see the vault's Backports note).
