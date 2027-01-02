# Poips!: design record

## The user's decisions

- December 12, 2026: "i have a game called poips. i want to remake it in the style of 'pair the tiles'".
- December 12, 2026: board size is picked per deal on the title (8 by 6, 12 by 9, 16 by 12), not the
  original's fixed 16 by 16.
- December 12, 2026: the remake is a port in this repo (`playdeezgames/poips`); the Defold source leaves
  before any ship and stays in git history.
- December 12, 2026: "left click and right click seem to be reversed." Now as the original's bindings: left
  click (or a tap) turns a tile left (anticlockwise), right click turns it right, middle click locks.
- December 12, 2026: "each generated board should have any non-4 way tile scrambled so that it is facing
  the wrong way." Every tile but a cross starts turned away from the maze's way.
- December 12, 2026: "for keyboard, q and e should be the rotators, space the lock". Q turns left, E turns
  right, Space (also Enter, L, X) locks.
- December 12, 2026: "i dont think an undo or hint really helps here." Both are gone (keys, buttons, the
  win card's counts).
- December 12, 2026: "where is the button that specifies what the q does?" The strip is Q left, E right,
  Space lock, N new.
- December 12, 2026: "add this to the ship schedule. no music." Effect sounds only; the original's Komiku
  soundtrack is not carried over. The itch.io ship is booked for January 2, 2027 (Coxswain #70).

## From the original (2020, Defold)

- A random spanning-tree maze (randomised Prim's) over the grid; a random source tile; every tile turned a
  random number of quarter turns (the remake: always the wrong way, see above). Win when every tile is lit (joined to the source by arms that meet).
- Turn clockwise or back; lock a tile so it can't turn. Crosses start locked. Moves and time are counted.

## Provisional choices (the agent's, December 12, 2026; confirm with the user)

- Pair the Tiles' look: fixed camera from the south pitched 74 degrees, wireframe boxes on a table over a
  floor grid, dark green palette, m5x7 text, 320 by 200. Unlit pipes magenta, lit pipes cyan, the source
  an amber block. Locked tiles sit lower with an amber outline. Turns animate (a tenth of a second).
- The camera stands back per board size so the whole board fits between the HUD bands.
- N goes to the title to pick a size; mid-board N needs a second press.
- Controls: arrows or WASD move; keys and mouse as the user's decisions above. A tap turns left; the
  strip's buttons act on the cursor. Gamepad: A turn right, B turn left, X lock, Back or Start new.
- Boards cleared and the best time per size, and the last size, are kept in `localStorage`.
- The original's Karmatic Arcade font is not used (licence unchecked, see the vault's Backports note).
- January 2, 2027, for OpenGame: N on the title (or a click on its bottom line) opens an About screen with the credits
  and the AI statement; the title's last lines moved up a little. The floor grid reaches further, so wide windows show no edge.
