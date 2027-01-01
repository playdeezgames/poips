# CLAUDE.md

## Project

**Poips!** is a pipe-turning puzzle: turn the tiles until every one lights up from the source. The
December 2026 Odin remake of the 2020 Defold game, in Pair the Tiles' wireframe 3D look. The Defold source
was removed January 1, 2027; git history keeps it (last in `14e5fe0`, for example
`git show 14e5fe0:Poips/Maze/Maze.lua`). Odin compiled to `js_wasm32`. `DESIGN.md` separates the user's decisions from
provisional choices; record any new rule there with the date.

## Layout

- `game/`: rules and state (maze, turning, locks, lighting, cursor, sounds). No JS.
  `game_test.odin` is `#+build !js`.
- `src/web/main.odin` (`#+build js`): the renderer (camera, near-plane clipping, back-face culling,
  painter's order far to near), picking tiles under the pointer, HUD and saving; imports `poips:game`
  through `-collection:poips=.`.
- `tools/make_shots.sh`: screenshots and cover from the real build (`tools/shot.html`). `tools/board.js` is a JS copy of
  the dealing in `game.odin`, used there and by the trailer (`videos-of-splorr/trailers/poips`): change both together.
- `web/index.html`: the canvas shim (`poly`, `line`, m5x7 text, Web Audio `SOUNDS` ordered like
  `game.Sound`), input mapped to `game.Command`, footer back links. `__BUILD__` is stamped by `tools/build.sh`.

## Build and run

```bash
tools/test.sh
tools/build.sh      # --size for shipping
python3 -m http.server -d build/web 8071
```

The browser pane throttles frames: `memory.exports.qa_advance(secs)` steps and draws, `press(cmd)` sends a
command, `qa_nearly_solve()` sets every tile right but one (cursor on it; E then wins).

## Rules (from the vault's `Home.md`, `/home/yermom/git/bok-of-splorr/splorr`)

- Never `git push` or ship unless the user says so ("push" is `git push`; "ship" is itch.io).
- GitHub Pages: live at https://playdeezgames.github.io/poips/, serving `master` `/docs` (since December 12,
  2026, the user's "Yes, set up Pages"). To update it, run `tools/pages.sh`, commit `docs/`, and push only
  when the user says push.
- itch.io: the 2020 page "Poips!" is live and has no butler channel (checked January 1, 2027), so the first ship
  makes `html`; the page's hand-uploaded 2020 files then come off. Ports drop the old downloads on ship day. One ship a day through Coxswain: booked for
  January 2, 2027 (#70). No music (the user's word): effect sounds only.
- Vault note: `Games/Poips.md`.
