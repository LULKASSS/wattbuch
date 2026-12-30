/* Jede Strecke hat ihre eigene Landschaft (Wunsch von Lukas, 30.12.2026: „die Berge drum herum sehen immer gleich aus“):
   Form der Berge, wie hoch sie sind, in welcher Richtung sie stehen, der Ton der Wiesen und die Tageszeit der Vorschau.
   Fest je Strecke, damit man seine Runde wiedererkennt. Reine Rechnung, dieselbe wie in apple/WattbuchKern/Landschaft.swift. */
import { Zufall, saatAus } from '../../kern/szenen';
import { fbm, hash, smooth } from './rauschen';

export type Bergform = 'spitzen' | 'kuppen' | 'tafel' | 'karst' | 'vulkan';
export const FORMEN: Bergform[] = ['spitzen', 'kuppen', 'tafel', 'karst', 'vulkan'];
/* hoch = Höhe der Berge in m, ab…voll = Abstand zur Straße, in dem sie anwachsen, seite = Richtung, in der sie am höchsten
   stehen, ton = Farbe der Wiesen (0 frisch, 1 Spätsommer, 2 Alpen, 3 Lavendel), tag = Sekunde des Tages in der Vorschau */
export interface Landschaft { form: Bergform; hoch: number; ab: number; voll: number; seite: number; ton: number; tag: number; saat: number }

const HOCH: Record<Bergform, number> = { spitzen: 780, kuppen: 400, tafel: 470, karst: 430, vulkan: 860 };
const AB: Record<Bergform, [number, number]> = { spitzen: [450, 2700], kuppen: [300, 1700], tafel: [350, 1150], karst: [260, 850], vulkan: [420, 1500] };
/* Ähnliche Kennungen sollen nicht ähnlich würfeln */
const mische = (h: number) => { h = Math.imul(h ^ h >>> 16, 0x45D9F3B); h = Math.imul(h ^ h >>> 15, 0x2C1B3C6D); return (h ^ h >>> 16) >>> 0; };
/* hm je km entscheidet mit: Flache Runden bekommen keine Zacken, bergige keine sanften Kuppen */
export function landschaft(id: string, hmJeKm: number, relief: number): Landschaft {
  const z = new Zufall(mische(saatAus('land' + id))), wahl = hmJeKm < 6 ? FORMEN.filter(f => f !== 'spitzen') : hmJeKm > 16 ? FORMEN.filter(f => f !== 'kuppen') : FORMEN;
  const form = wahl[Math.min(wahl.length - 1, Math.floor(z.rnd() * wahl.length))], [ab, voll] = AB[form];
  return { form, hoch: HOCH[form] * z.r(.85, 1.2) + relief * .35, ab, voll, seite: z.r(0, 2 * Math.PI), ton: Math.min(3, Math.floor(z.rnd() * 4)), tag: [60, 420, 640][Math.min(2, Math.floor(z.rnd() * 3))], saat: Math.floor(z.r(0, 900)) };
}

/* Ein Gipfel je Feld des Rasters: Mitte, Radius und Höhe hängen nur am Feld, darum einmal gerechnet und gemerkt (null = keiner) */
interface Gipfel { x: number; z: number; r: number; w: number }
let gSaat = NaN, gMasche = NaN; const gMerk = new Map<number, Gipfel | null>();
function gipfelIn(a: number, b: number, saat: number, masche: number, r0: number, r1: number, dicht: number): Gipfel | null {
  if (saat !== gSaat || masche !== gMasche) { gMerk.clear(); gSaat = saat; gMasche = masche; }
  const q = (a + 32768) * 65536 + b + 32768; let g = gMerk.get(q); if (g !== undefined) return g;
  g = hash(a + saat, b * 1.7) > dicht ? null : { w: hash(a * 2.3, b + saat), r: r0 + (r1 - r0) * hash(a + 5.1, b + saat * 1.3), x: (a + .2 + .6 * hash(a + saat * .7, b + 9)) * masche, z: (b + .2 + .6 * hash(a + 3, b + saat * .9)) * masche };
  gMerk.set(q, g); return g;
}
/* Einzelne Gipfel auf einem Raster: der höchste an dieser Stelle; f = Höhe aus dem Abstand (0 Mitte … 1 Fuß) */
function gipfel(x: number, z: number, saat: number, masche: number, r0: number, r1: number, dicht: number, f: (u: number, w: number) => number) {
  const i = Math.floor(x / masche), j = Math.floor(z / masche); let h = 0;
  for (let a = i - 1; a <= i + 1; a++) for (let b = j - 1; b <= j + 1; b++) {
    const g = gipfelIn(a, b, saat, masche, r0, r1, dicht); if (!g) continue;
    const u = Math.hypot(x - g.x, z - g.z) / g.r; if (u < 1) h = Math.max(h, f(u, g.w));
  }
  return h;
}
/* Höhe der Berge an einer Stelle, 0 … etwa 1 (mal `hoch`), ohne den Abstand zur Straße */
export function bergform(l: Landschaft, x: number, z: number): number {
  const s = l.saat;
  switch (l.form) {
    case 'spitzen': {   // Grate: wo das Rauschen seine Mitte kreuzt, steht ein scharfer Kamm
      const a = Math.max(0, 1 - Math.abs(fbm(x * .00036 + s, z * .00036 + 4) - .47) / .26), b = Math.max(0, 1 - Math.abs(fbm(x * .0011 + 9, z * .0011 + s) - .47) / .30);
      return a * a * (.62 + .38 * b) + .10 * b;
    }
    case 'kuppen': return .75 * smooth(.26, .72, fbm(x * .00052 + s, z * .00052 + 4)) + .25 * smooth(.3, .7, fbm(x * .0015 + 7, z * .0015 + s));
    case 'tafel': { const n = fbm(x * .00058 + s, z * .00058 + 4); return .10 * smooth(.3, .46, n) + .46 * smooth(.47, .505, n) + .34 * smooth(.56, .595, n) + .05 * fbm(x * .004, z * .004 + s); }
    case 'karst': return Math.max(.14 * smooth(.3, .7, fbm(x * .0009 + s, z * .0009)), gipfel(x, z, s, 900, 210, 400, .62, (u, w) => (.38 + .62 * w) * Math.pow(1 - u * u * u, .75)));
    case 'vulkan': return Math.max(.16 * smooth(.3, .7, fbm(x * .0007 + s, z * .0007)), gipfel(x, z, s, 3300, 1200, 1900, .8, (u, w) => (.55 + .45 * w) * (u < .09 ? Math.pow(.91, 1.7) - (.09 - u) * 1.6 : Math.pow(1 - u, 1.7))));
  }
}
/* Auf einer Seite stehen sie hoch, gegenüber halb so hoch */
export const richtung = (l: Landschaft, dx: number, dz: number) => { const d = Math.hypot(dx, dz) || 1; return .5 + .5 * smooth(-.6, .5, (dx * Math.cos(l.seite) + dz * Math.sin(l.seite)) / d); };
