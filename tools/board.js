// A copy of game/game.odin's dealing, for the screenshots and the trailer (not shipped): from the same seed it
// deals the same boards, so a script knows which way every tile should face and can play the real game with
// real clicks. If the dealing in game.odin changes, change this too: a played board then no longer ends lit.
(() => {
const M = (1n << 64n) - 1n, DX = [0, 1, 0, -1], DZ = [-1, 0, 1, 0], SIZES = [[8, 6], [12, 9], [16, 12]];
const cw = (m) => ((m << 1) | (m >> 3)) & 15, arms = (m) => (m & 1) + ((m >> 1) & 1) + ((m >> 2) & 1) + (m >> 3);
class Board {
  constructor(seed, size = 0) { this.rng = BigInt(seed) ^ 0x9e3779b97f4a7c15n; this.deal(size); }
  below(n) {
    if (n <= 1) return 0;
    this.rng = (this.rng + 0x9e3779b97f4a7c15n) & M;
    let z = this.rng;
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & M;
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & M;
    return Number((z ^ (z >> 31n)) % BigInt(n));
  }
  near(i, d) { const x = i % this.w + DX[d], z = Math.floor(i / this.w) + DZ[d]; return x < 0 || x >= this.w || z < 0 || z >= this.h ? -1 : z * this.w + x; }
  deal(size) {
    this.size = size; [this.w, this.h] = SIZES[size];
    const n = this.n = this.w * this.h, inside = [], queued = [], front = [];
    this.sol = Array(n).fill(0); this.mask = Array(n).fill(0); this.locked = Array(n).fill(false);
    const add = (i) => { inside[i] = true; for (let d = 0; d < 4; d++) { const j = this.near(i, d); if (j >= 0 && !inside[j] && !queued[j]) { queued[j] = true; front.push(j); } } };
    add(this.below(n));
    while (front.length) {
      const k = this.below(front.length), i = front[k], last = front.pop();
      if (k < front.length) front[k] = last;
      const dirs = [0, 1, 2, 3].filter((d) => { const j = this.near(i, d); return j >= 0 && inside[j]; }), d = dirs[this.below(dirs.length)];
      this.sol[i] |= 1 << d; this.sol[this.near(i, d)] |= 1 << ((d + 2) % 4);
      add(i);
    }
    this.source = this.below(n);
    // Odin works out a range's end again on every pass, so below() is called each time round, as here.
    do for (let i = 0; i < n; i++) {
      let m = this.sol[i];
      if (!(this.locked[i] = arms(m) === 4)) { for (let t = 0; t < 1 + this.below(3); t++) m = cw(m); if (m === this.sol[i]) m = cw(m); }
      this.mask[i] = m;
    } while (this.lit().length === n);
  }
  lit() {
    const seen = new Set([this.source]);
    for (const i of seen) for (let d = 0; d < 4; d++) { const j = this.near(i, d); if (j >= 0 && this.mask[i] & (1 << d) && this.mask[j] & (1 << ((d + 2) % 4))) seen.add(j); }
    return [...seen];
  }
  // The tiles in the order the light reaches them, one branch at a time.
  order() {
    const out = [], seen = new Set(), go = (i) => { seen.add(i); out.push(i); for (let d = 0; d < 4; d++) if (this.sol[i] & (1 << d)) { const j = this.near(i, d); if (!seen.has(j)) go(j); } };
    go(this.source); return out;
  }
  // The clicks that put tile i right: [x, y, button] (0 turns left, 2 right), and turns it here too.
  fix(i) {
    let k = 0, m = this.mask[i];
    while (m !== this.sol[i]) { m = cw(m); k++; }
    this.mask[i] = m;
    return Array(k === 3 ? 1 : k).fill([...this.at(i), k === 3 ? 0 : 2]);
  }
  // Where tile i's face is on the 320 by 200 picture (make_cam and project in src/web/main.odin).
  at(i) {
    const rad = Math.PI / 180, focal = 160 / Math.tan(35 * rad), c = Math.cos(74 * rad), s = Math.sin(74 * rad);
    const dist = Math.max(this.w * focal / 290, this.h * s * focal / 150) + 1.2;
    const x = i % this.w + 0.5 - this.w / 2, y = 0.3 - dist * s, z = this.h / 2 + 0.25 + dist * c - (Math.floor(i / this.w) + 0.5);
    const far = z * c - y * s;
    return [160 + x / far * focal, 100 - (y * c + z * s) / far * focal];
  }
}
globalThis.Board = Board;
})();
