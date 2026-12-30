/* Was unterwegs passiert (Wunsch von Lukas, 23.12.2026, seit dem 30.12.2026 auch in der Mac-App): alle paar hundert Meter
   etwas anderes, fest je Strecke, damit man seine Runde wiedererkennt. Nur Bild: Tempo, Watt und Zeit rechnen nichts
   davon mit. Gleiche Rechnung wie apple/WattbuchKern/Sources/WattbuchKern/Szenen.swift. */
import type { Bahn } from './strecke';
import { anstiege, gradeAt } from './strecke';
import { stelle, type Kurve } from './kurve';

export type Szenenart = 'tunnel' | 'bruecke' | 'dorf' | 'viadukt' | 'windrad' | 'ballone' | 'heuballen' | 'stamm' | 'baustelle' | 'schafe' | 'publikum' | 'voegel';
export interface Szene { id: number; art: Szenenart; s: number; laenge: number; seite: number; saat: number }
export const ende = (e: Szene) => e.s + e.laenge, mitte = (e: Szene) => e.s + e.laenge / 2;

export function saatAus(t: string): number { let h = 2166136261; for (const b of new TextEncoder().encode(t)) h = Math.imul(h ^ b, 16777619) >>> 0; return h === 0 ? 1 : h; }
export class Zufall {
  private x: number;
  constructor(saat: number) { this.x = saat >>> 0 || 1; }
  rnd() { let x = this.x; x ^= x << 13; x ^= x >>> 17; x ^= x << 5; this.x = x >>> 0; return this.x / 4294967296; }
  r(a: number, b: number) { return a + (b - a) * this.rnd(); }
}

const GEWICHT: [Szenenart, number][] = [['tunnel', 1.5], ['bruecke', 1.5], ['dorf', 1.3], ['viadukt', 1.2], ['windrad', .9], ['ballone', .8], ['heuballen', 1.2], ['stamm', 1.3], ['baustelle', 1], ['schafe', 1.3], ['publikum', .6], ['voegel', 1]];

export function szenen(rt: Bahn, k: Kurve): Szene[] {
  if (k.len <= 700) return [];
  const z = new Zufall(saatAus(rt.id) + (rt.rev ? 77 : 0)), out: Szene[] = [], zuletzt: Szenenart[] = [];
  const punkte = (a: number, b: number): [number, number] => { const i = stelle(k, Math.max(0, a))[0]; return [i, Math.max(i, stelle(k, Math.min(k.len, b))[0])]; };
  const biegung = (a: number, b: number) => { const [i, j] = punkte(a, b); let m = 0; for (let q = i; q <= j; q++) m = Math.max(m, Math.abs(k.c[q])); return m; };
  const steil = (a: number, b: number) => { let m = 0; for (let s = a; s <= b; s += 25) m = Math.max(m, Math.abs(gradeAt(rt, s))); return m; };
  /* Kein anderes Stück der Straße in der Nähe (sonst steht der Berg des Tunnels auf der Rückfahrt) */
  const allein = (a: number, b: number, weit: number) => {
    const [r0, r1] = punkte(a, b), i = Math.floor((r0 + r1) / 2), x = k.x[i], y = k.z[i], w = weit + (b - a) / 2, rand = Math.floor(w * 1.7 / k.ds);
    for (let j = 0; j < k.n; j += 2) if ((j < r0 - rand || j > r1 + rand) && Math.hypot(k.x[j] - x, k.z[j] - y) < w) return false;
    return true;
  };
  /* Publikum steht oben an jedem Anstieg */
  const gipfel = anstiege(rt).map(g => [Math.max(60, g.top - 110), Math.min(k.len - 60, g.top + 10)]).filter(g => g[1] > g[0]);
  for (const g of gipfel) out.push({ id: 0, art: 'publikum', s: g[0], laenge: g[1] - g[0], seite: 1, saat: Math.floor(z.r(1, 4e9)) });
  const laenge = (a: Szenenart): number => {
    switch (a) {
      case 'tunnel': return Math.round(z.r(110, 210)); case 'bruecke': return 64; case 'dorf': return Math.round(z.r(120, 190)); case 'windrad': return 160; case 'ballone': return 220;
      case 'heuballen': return 20; case 'stamm': case 'baustelle': return 60; case 'publikum': return 90; default: return 30;
    }
  };
  const passt = (a: Szenenart, s: number, l: number) => {
    const e = s + l;
    if (e > k.len - 70 || gipfel.some(g => s < g[1] + 40 && e > g[0] - 40)) return false;
    switch (a) {
      case 'tunnel': return biegung(s - 20, e + 20) < 1 / 95 && allein(s, e, 75);
      case 'bruecke': return biegung(s - 40, e + 40) < 1 / 260 && steil(s, e) < 3 && allein(s, e, 130);
      case 'viadukt': return biegung(s - 20, e + 20) < 1 / 200 && allein(s, e, 190);
      case 'stamm': case 'baustelle': return biegung(s, e) < 1 / 90;
      case 'dorf': return steil(s, e) < 6 && allein(s, e, 60);
      default: return true;
    }
  };
  let s = z.r(110, 170);
  while (s < k.len - 120) {
    const g = gipfel.find(g => s < g[1] + 40 && s + 30 > g[0] - 40);
    if (g) { s = g[1] + z.r(60, 120); continue; }
    const frei = GEWICHT.filter(x => !zuletzt.includes(x[0])); let gesetzt = false;
    while (frei.length && !gesetzt) {
      let w = z.rnd() * frei.reduce((a, x) => a + x[1], 0), i = frei.findIndex(x => (w -= x[1]) <= 0); if (i < 0) i = frei.length - 1;
      const a = frei.splice(i, 1)[0][0], l = laenge(a);
      if (!passt(a, s, l)) continue;
      const seite = z.rnd() < .5 ? -1 : 1; out.push({ id: 0, art: a, s, laenge: l, seite, saat: Math.floor(z.r(1, 4e9)) });
      zuletzt.push(a); if (zuletzt.length > 4) zuletzt.shift();
      s += l + z.r(90, 210); gesetzt = true;
    }
    if (!gesetzt) s += 50;
  }
  out.sort((a, b) => a.s - b.s); out.forEach((e, i) => { e.id = i; });
  return out;
}

/* Hindernisse liegen halb auf der eigenen Spur, der Fahrer zieht rechtzeitig daran vorbei: Meter nach links. Hängt nur an
   der Stelle, nicht am Tempo. Gesprungen wird nicht (Wunsch von Lukas, 23.12.2026). */
export function ausweichen(e: Szene, s: number): number {
  if (e.art !== 'stamm' && e.art !== 'baustelle') return 0;
  const halb = e.art === 'stamm' ? 4 : 9, d = Math.abs(s - mitte(e)), t = Math.min(1, Math.max(0, (e.laenge / 2 - d) / (e.laenge / 2 - halb)));
  return 3.5 * t * t * (3 - 2 * t);
}
