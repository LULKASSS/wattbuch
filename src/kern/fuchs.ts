/* Der Fuchs auf dem Rad: Maße seiner Ruhelage, das Beugen von Arm und Bein, das Lesen seiner Datei (`fuchs.bin`).
   Gebaut wird er in Blender mit apple/scripts/fuchs.py; dieselben Maße stehen dort und in apple/Wattbuch/Welt/Fahrer.swift
   (`Fuchsmass`). Wer eines ändert, ändert alle drei. Meter, x zur Seite, y hoch, z nach vorn. */
export type P3 = [number, number, number];

const hals: P3 = [0, 1.44, .12], kopfmass = 1.08;
export const MASS = {
  tretlager: [0, .30, -.05] as P3, kurbel: .15, vorn: [0, .353, .53] as P3, hinten: [0, .353, -.50] as P3, rad: .353,
  huefte: [0, 1.02, -.23] as P3, hals, schulter: [.175, 1.335, .10] as P3, hand: [.2, 1.07, .50] as P3, oberarm: .265, unterarm: .265,
  bein: [.10, .99, -.20] as P3, schenkel: .40, wade: .40, knoechel: [0, .10, -.045] as P3,
  ohr: [.165, 1.885, .10].map((x, i) => hals[i] + (x - hals[i]) * kopfmass) as P3,
  schwanz: [0, 1.03, -.36] as P3, schwanzglied: .08, fahne: [.05, 1.44, 0] as P3, fahnenglied: .09,
  kniepol: [.10, .25, 1] as P3, ellpol: [.75, -.75, -.25] as P3
};
/* Reihenfolge der Gelenke wie in der Datei: jedes steht für sich, ohne Eltern */
export const GELENKE = ['leib', 'kopf', ...['ohr', 'oarm', 'uarm', 'hand', 'obein', 'ubein', 'fuss'].flatMap(n => [n + 'L', n + 'R']), ...Array.from({ length: 10 }, (_, i) => 'schwanz' + i), ...Array.from({ length: 5 }, (_, i) => 'fahne' + i)];

export const seite = (v: P3, s: number): P3 => [v[0] * s, v[1], v[2]];
export const pedal = (s: number, a: number): P3 => [s * .125, MASS.tretlager[1] + MASS.kurbel * Math.sin(a), MASS.tretlager[2] + MASS.kurbel * Math.cos(a)];
/* Zwei Glieder von a nach b: Das Gelenk dazwischen weicht zum Pol aus */
export function beuge(a: P3, b: P3, la: number, lb: number, pol: P3): P3 {
  const d = b.map((x, i) => x - a[i]), L = Math.hypot(...d) || 1e-6, D = Math.min(L, (la + lb) * .995), n = d.map(x => x / L);
  const k = (D * D + la * la - lb * lb) / (2 * D), q = pol[0] * n[0] + pol[1] * n[1] + pol[2] * n[2], p = pol.map((x, i) => x - n[i] * q), P = Math.hypot(...p) || 1e-6, h = Math.sqrt(Math.max(la * la - k * k, 0));
  return a.map((x, i) => x + n[i] * k + p[i] / P * h) as P3;
}

export type Teilname = 'fuchs' | 'rad' | 'lauf' | 'kurbel' | 'pedal' | 'licht';
export interface Teil { pos: Float32Array; nor: Int8Array; uv: Uint16Array; idx: Uint16Array | Uint32Array; gel?: Uint8Array; gew?: Uint8Array }
export interface Fuchsdatei { gelenke: string[]; orte: P3[]; teile: Record<Teilname, Teil> }
/* Aufbau: Länge des Kopfes (4 Byte), Kopf als JSON (Stelle und Anzahl je Feld), dahinter die Felder am Stück */
export function liesFuchs(b: ArrayBuffer): Fuchsdatei {
  const n = new DataView(b).getUint32(0, true), k = JSON.parse(new TextDecoder().decode(new Uint8Array(b, 4, n))), ab = 4 + n, teile = {} as Record<Teilname, Teil>;
  for (const [name, t] of Object.entries<any>(k.teile)) {
    const feld = <T>(F: new (b: ArrayBuffer, o: number, l: number) => T, q: [number, number]) => new F(b, ab + q[0], q[1]);
    teile[name as Teilname] = { pos: feld(Float32Array, t.pos), nor: feld(Int8Array, t.nor), uv: feld(Uint16Array, t.uv), idx: t.breit === 4 ? feld(Uint32Array, t.idx) : feld(Uint16Array, t.idx), ...(t.gel ? { gel: feld(Uint8Array, t.gel), gew: feld(Uint8Array, t.gew) } : {}) };
  }
  return { gelenke: k.gelenke, orte: k.orte, teile };
}
