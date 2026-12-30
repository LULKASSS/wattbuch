/* Rauschen für die erzeugte Landschaft (fest je Stelle, kein Zufall zur Laufzeit) */
export const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
export const smooth = (a: number, b: number, x: number) => { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
export function rng(seed: number) { let s = seed >>> 0; return () => { s = (Math.imul(s, 1664525) + 1013904223) >>> 0; return s / 4294967296; }; }
export function hash(x: number, z: number) { const n = Math.sin(x * 127.1 + z * 311.7) * 43758.5453; return n - Math.floor(n); }
/* Beim Bau einer Kachel braucht das Rauschen dieselben Gitterpunkte hundertfach: einmal gerechnet, dann gemerkt. Die Werte sind genau dieselben. */
const PLATZ = 1 << 15, mx = new Float64Array(PLATZ).fill(NaN), mz = new Float64Array(PLATZ), mw = new Float64Array(PLATZ);
function punkt(x: number, z: number) {
  const i = (Math.imul(x, 73856093) ^ Math.imul(z, 19349663)) & PLATZ - 1; if (mx[i] === x && mz[i] === z) return mw[i];
  mx[i] = x; mz[i] = z; return mw[i] = hash(x, z);
}
export function wert(x: number, z: number) {
  const xi = Math.floor(x), zi = Math.floor(z), xf = x - xi, zf = z - zi, u = xf * xf * (3 - 2 * xf), v = zf * zf * (3 - 2 * zf);
  const a = punkt(xi, zi), b = punkt(xi + 1, zi), c = punkt(xi, zi + 1), d = punkt(xi + 1, zi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
export function fbm(x: number, z: number) { let f = 0, a = .5; for (let i = 0; i < 4; i++) { f += a * wert(x, z); a *= .5; x *= 2; z *= 2; } return f; }
