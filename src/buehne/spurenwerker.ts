/* Rechnet das Netz der Draußen-Fahrten neben der Oberfläche, damit beim Öffnen der Karte nichts ruckelt. Hinein gehen die
   Wege als Polylines, heraus kommen je Stufe die Linien in vier Feinheiten, fertig zum Zeichnen in src/buehne/karte.ts. */
import { aufKarte, ausPolyline, spurnetz } from '../kern/spuren';

/* Linien einer Stufe in einer Feinheit: alle Punkte hintereinander, `ab` sagt, wo jede Linie beginnt, `um` ihr Rechteck */
export interface Zug { xy: Float64Array; ab: Uint32Array; um: Float64Array }
export interface Netzbild { stufen: Zug[][]; meist: number; rahmen: [number, number, number, number] }   // rahmen: Gegend (links, oben, rechts, unten)
/* So weit darf eine Linie von der echten abweichen, in Anteilen der Welt (4e-8 sind in Deutschland gut ein Meter) */
export const FEIN = [4e-8, 5e-7, 4e-6, 3e-5];

/* Punkte weglassen, die man nicht sieht (Douglas und Peucker, ohne Rekursion) */
function ausgeduennt(p: [number, number][], e: number): [number, number][] {
  const bleibt = new Uint8Array(p.length), stapel = [[0, p.length - 1]]; bleibt[0] = bleibt[p.length - 1] = 1;
  while (stapel.length) {
    const [a, b] = stapel.pop()!, dx = p[b][0] - p[a][0], dy = p[b][1] - p[a][1], l = Math.hypot(dx, dy); let weit = e, wo = -1;
    for (let i = a + 1; i < b; i++) {
      const u = p[i][0] - p[a][0], v = p[i][1] - p[a][1], t = l ? (u * dx + v * dy) / l / l : 0, d = t <= 0 ? Math.hypot(u, v) : t >= 1 ? Math.hypot(u - dx, v - dy) : Math.abs(u * dy - v * dx) / l;
      if (d > weit) { weit = d; wo = i; }
    }
    if (wo >= 0) { bleibt[wo] = 1; stapel.push([a, wo], [wo, b]); }
  }
  return p.filter((_, i) => bleibt[i]);
}
function zug(linien: [number, number][][], e: number): Zug {
  const L = linien.map(l => ausgeduennt(l, e)), xy = new Float64Array(2 * L.reduce((n, l) => n + l.length, 0)), ab = new Uint32Array(L.length + 1), um = new Float64Array(4 * L.length);
  let k = 0;
  L.forEach((l, i) => {
    ab[i] = k; um.set([Infinity, Infinity, -Infinity, -Infinity], 4 * i);
    for (const [x, y] of l) { xy[2 * k] = x; xy[2 * k + 1] = y; k++; um[4 * i] = Math.min(um[4 * i], x); um[4 * i + 1] = Math.min(um[4 * i + 1], y); um[4 * i + 2] = Math.max(um[4 * i + 2], x); um[4 * i + 3] = Math.max(um[4 * i + 3], y); }
  });
  ab[L.length] = k; return { xy, ab, um };
}
export function netzbild(wege: string[]): Netzbild {
  const n = spurnetz(wege.map(ausPolyline)), stufen = n.stufen.map(s => { const l = s.map(x => x.map(([b, l]) => aufKarte(b, l))); return FEIN.map(e => zug(l, e)); });
  const a = aufKarte(n.bis[0], n.von[1]), b = aufKarte(n.von[0], n.bis[1]); return { stufen, meist: n.meist, rahmen: [a[0], a[1], b[0], b[1]] };
}
if (typeof document === 'undefined') addEventListener('message', (e: MessageEvent<{ n: number; wege: string[] }>) => {
  const bild = netzbild(e.data.wege); (postMessage as (x: unknown, t: Transferable[]) => void)({ n: e.data.n, bild }, bild.stufen.flat().flatMap(z => [z.xy.buffer, z.ab.buffer, z.um.buffer]));
});
