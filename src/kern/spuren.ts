/* Wo man draußen wie oft gefahren ist (Wunsch von Lukas, 01.01.2027): dasselbe Netz wie am iPhone (WattbuchKern/Spuren.swift,
   verglichen in `spurenWieAmMac`). Jede Straße steht einmal darin und weiß, von wie vielen Fahrten sie befahren wurde. Zwei Fahrten
   auf derselben Straße liegen nie genau übereinander, darum zählt ein Raster aus 20-m-Feldern samt Nachbarn.
   Reine Rechnung (läuft in src/buehne/spurenwerker.ts neben der Oberfläche), gezeichnet wird in src/buehne/karte.ts. */
export type Wegpunkt = [number, number];                     // Breite und Länge in Grad
/* Ab so vielen Fahrten beginnt die nächste Stufe */
export const OFT = [1, 2, 4, 8, 16];
export function oftStufe(n: number): number { let s = 0; for (let i = 0; i < OFT.length; i++) if (n >= OFT[i]) s = i; return s; }
export const oftName = (i: number) => i === 0 ? '1×' : i === OFT.length - 1 ? `ab ${OFT[i]}×` : `${OFT[i]}–${OFT[i + 1] - 1}×`;

/* Das Jahr, mit dem die Karte aufgeht (jahre: eins je Fahrt): das jüngste mit mindestens zehn Fahrten, sonst das mit den meisten.
   Sonst stünde nach der ersten Runde an Neujahr eine fast leere Karte da. 0 = keine Fahrten */
export function kartenjahr(jahre: number[]): number {
  const zahl = new Map<number, number>(); for (const j of jahre) zahl.set(j, (zahl.get(j) || 0) + 1);
  const l = [...zahl].sort((a, b) => b[0] - a[0]); return (l.find(x => x[1] >= 10) || l.reduce((a, b) => b[1] > a[1] ? b : a, [0, 0]))[0];
}

export interface Spurnetz {
  stufen: Wegpunkt[][][];                                    // je Stufe ihre Linien
  meist: number;                                             // so oft kam man an der beliebtesten Stelle vorbei
  von: Wegpunkt; bis: Wegpunkt;                              // die Gegend, in der die meisten Fahrten beginnen (Südwest, Nordost)
}

const GRAD = 111320, FELD = 20, SCHRITT = 12, RAD = Math.PI / 180;
const abstand = (a: Wegpunkt, c: Wegpunkt) => Math.hypot((c[0] - a[0]) * GRAD, (c[1] - a[1]) * GRAD * Math.cos(a[0] * RAD));
/* Punkte im Abstand von höchstens SCHRITT, dichtere fallen weg */
export function verdichtet(weg: number[][]): Wegpunkt[] {
  const w = weg.filter(p => p.length >= 2 && Math.abs(p[0]) < 85 && Math.abs(p[1]) <= 180 && (p[0] !== 0 || p[1] !== 0)); if (!w.length) return [];
  let alt: Wegpunkt = [w[0][0], w[0][1]]; const out: Wegpunkt[] = [alt];
  for (let i = 1; i < w.length; i++) {
    const p: Wegpunkt = [w[i][0], w[i][1]], d = abstand(alt, p); if (d < SCHRITT * .7) continue;
    const n = Math.max(1, Math.ceil(d / SCHRITT));
    for (let k = 1; k <= n; k++) { const f = k / n; out.push([alt[0] + (p[0] - alt[0]) * f, alt[1] + (p[1] - alt[1]) * f]); }
    alt = p;
  }
  return out;
}
/* Das Feld einer Stelle, und die neun um sie herum. Die Spalten hängen an der Breite der Zeile, damit ein Feld überall 20 m hat.
   Eine Spalte passt in 21 Bit mit Vorzeichen, die Nummer bleibt eine ganze Zahl ohne Rundung. */
const zeile = (b: number) => Math.floor(b * GRAD / FELD);
const spalte = (l: number, z: number) => Math.floor(l * GRAD * Math.cos(z * FELD / GRAD * RAD) / FELD);
const nummer = (z: number, s: number) => z * 4194304 + s + 2097152;
const feld = (o: Wegpunkt) => { const z = zeile(o[0]); return nummer(z, spalte(o[1], z)); };
function umfeld(o: Wegpunkt, tu: (f: number) => void) { const z = zeile(o[0]); for (let dz = -1; dz <= 1; dz++) { const s = spalte(o[1], z + dz); for (let ds = -1; ds <= 1; ds++) tu(nummer(z + dz, s + ds)); } }
/* Ein Stück gilt erst, wenn es lang genug ist: kürzere bekommen den Wert davor */
function ohneKurze(a: boolean[], wert: boolean, unter: number): boolean[] {
  const out = a.slice();
  for (let i = 0; i < a.length;) { let j = i; while (j < a.length && a[j] === a[i]) j++; if (a[i] === wert && j - i < unter && i > 0 && j < a.length) out.fill(!wert, i, j); i = j; }
  return out;
}

/* wege: je Fahrt [[Breite, Länge]]. Wo mehrere Fahrten dieselbe Straße haben, zeichnet die vorderste sie, die genauesten also nach vorn. */
export function spurnetz(wege: number[][][]): Spurnetz {
  const alle = wege.map(verdichtet).filter(w => w.length >= 3), netz: Spurnetz = { stufen: OFT.map(() => []), meist: 0, von: [0, 0], bis: [0, 0] };
  if (!alle.length) return netz;
  /* 1. Zählen: jede Fahrt höchstens einmal je Feld, auch wenn sie hin und zurück oder zehn Runden fuhr */
  const zahl = new Map<number, number>();
  for (const w of alle) {
    const hier = new Set<number>(); let zuletzt = NaN;
    for (const o of w) { const f = feld(o); if (f !== zuletzt) { umfeld(o, x => hier.add(x)); zuletzt = f; } }
    for (const f of hier) zahl.set(f, (zahl.get(f) || 0) + 1);
  }
  /* 2. Zeichnen: was eine frühere Fahrt schon hat, nicht noch einmal */
  const da = new Set<number>();
  for (const w of alle) {
    const n = w.length;
    /* Mitte aus 13 Stellen (gut 150 m), sonst leuchtet jede Kreuzung mit einer beliebten Straße auf */
    const roh = w.map(o => zahl.get(feld(o)) || 1), oft = roh.map((_, i) => { const t = roh.slice(Math.max(0, i - 6), Math.min(n, i + 7)).sort((a, b) => a - b); return t[(t.length - 1) >> 1]; });
    for (const x of oft) if (x > netz.meist) netz.meist = x;
    /* eigen: dieselbe Fahrt war hier schon (Rückweg, nächste Runde); in einer Kehre liegt das nah beieinander und zählt nicht */
    const eigen = new Map<number, number>();
    let neu = w.map((o, i) => { const f = feld(o); if (da.has(f)) return false; const e = eigen.get(f); if (e !== undefined) return i - e < 15; eigen.set(f, i); return true; });
    neu = ohneKurze(neu, false, 10); if (da.size) neu = ohneKurze(neu, true, 5);
    for (let i = 0; i < n;) {
      if (!neu[i]) { i++; continue; }
      let j = i; while (j + 1 < n && neu[j + 1]) j++;
      for (let k = i; k <= j; k++) umfeld(w[k], x => da.add(x));
      /* an beiden Enden ein Stück in die Straße hinein, die schon da ist, damit keine Lücke bleibt */
      const a = Math.max(0, i - 2), e = Math.min(n - 1, j + 2); let von = a;
      for (let k = a; k < e; k++) if (k + 1 === e || oftStufe(oft[k + 1]) !== oftStufe(oft[von])) { netz.stufen[oftStufe(oft[von])].push(w.slice(von, k + 2)); von = k + 1; }
      i = j + 1;
    }
  }
  /* 3. Die Gegend: alle Fahrten, die höchstens 40 km vom mittleren Start beginnen; die Urlaubsrunde macht die Karte sonst winzig */
  const mitte = (a: number[]) => a.sort((x, y) => x - y)[(a.length - 1) >> 1];
  const m: Wegpunkt = [mitte(alle.map(w => w[0][0])), mitte(alle.map(w => w[0][1]))], nah = alle.filter(w => abstand(m, w[0]) < 40000);
  netz.von = [m[0], m[1]]; netz.bis = [m[0], m[1]];
  for (const w of nah.length ? nah : [alle[0]]) for (const p of w) for (const i of [0, 1]) { if (p[i] < netz.von[i]) netz.von[i] = p[i]; if (p[i] > netz.bis[i]) netz.bis[i] = p[i]; }
  return netz;
}

/* Stravas Polyline in [Breite, Länge]; kaputte Enden fallen weg (wie `ausPolyline` in WattbuchKern/Karte.swift) */
export function ausPolyline(s: string): Wegpunkt[] {
  const out: Wegpunkt[] = []; let i = 0, b = 0, l = 0;
  const zahl = () => { let r = 0, m = 1, c = 32; while (c >= 32) { if (i >= s.length) return NaN; c = s.charCodeAt(i++) - 63; r += (c & 31) * m; m *= 32; } return r % 2 ? -(r + 1) / 2 : r / 2; };
  while (i < s.length) { b += zahl(); l += zahl(); if (Number.isNaN(b) || Number.isNaN(l)) break; out.push([b / 1e5, l / 1e5]); }
  return out;
}
/* Stelle auf der Karte: die Welt als Quadrat von 0 bis 1 (Mercator, wie bei Apple), nach Osten und nach Süden */
export const aufKarte = (b: number, l: number): [number, number] => [(l + 180) / 360, .5 - Math.log(Math.tan(Math.PI / 4 + b * RAD / 2)) / (2 * Math.PI)];
