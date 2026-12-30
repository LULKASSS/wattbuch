/* Der Weg einer Runde als Karte (Norden oben) und ihr Profil in gleichen Abständen, damit man sieht, welche Runde es war und
   wie weit man auf ihr kam. Nur Rechnung, gezeichnet wird in src/buehne/bild.ts. Stellen auf dem Weg sind Anteile von 0 bis 1. */
export interface Weg { x: number[]; y: number[]; s: number[] }   // Meter nach Osten und nach Süden, dazu der Anteil am Weg
export interface Profil { ele: number[]; dist: number }          // Höhen in gleichen Abständen über die ganze Länge in Metern

export function weg(line: [number, number][] | null | undefined): Weg | null {
  if (!line || line.length < 3) return null;
  const a0 = line[0][0], b0 = line[0][1], k = Math.cos(a0 * Math.PI / 180) * 111320, x = line.map(p => (p[1] - b0) * k), y = line.map(p => (a0 - p[0]) * 111320), s = [0];
  for (let i = 1; i < x.length; i++) s.push(s[i - 1] + Math.hypot(x[i] - x[i - 1], y[i] - y[i - 1]));
  const L = s[s.length - 1]; return L > 50 ? { x, y, s: s.map(v => v / L) } : null;
}
/* So groß wie möglich und mittig in eine Fläche */
export function einpassung(w: Weg, breite: number, hoehe: number, rand: number): { m: number; dx: number; dy: number } {
  const x0 = Math.min(...w.x), x1 = Math.max(...w.x), y0 = Math.min(...w.y), y1 = Math.max(...w.y), m = Math.min((breite - 2 * rand) / Math.max(x1 - x0, 1), (hoehe - 2 * rand) / Math.max(y1 - y0, 1));
  return { m, dx: (breite - (x0 + x1) * m) / 2, dy: (hoehe - (y0 + y1) * m) / 2 };
}
/* Die Stelle nach einem Anteil des Wegs */
export function stelle(w: Weg, a: number): [number, number] {
  const n = w.s.length - 1; if (a <= 0) return [w.x[0], w.y[0]]; if (a >= 1) return [w.x[n], w.y[n]];
  let lo = 0, hi = n; while (hi - lo > 1) { const m = (lo + hi) >> 1; if (w.s[m] <= a) lo = m; else hi = m; }
  const f = (a - w.s[lo]) / Math.max(w.s[hi] - w.s[lo], 1e-12); return [w.x[lo] + (w.x[hi] - w.x[lo]) * f, w.y[lo] + (w.y[hi] - w.y[lo]) * f];
}
/* Alle Punkte zwischen zwei Anteilen, Anfang und Ende genau */
export function stueck(w: Weg, von: number, bis: number): [number, number][] {
  const p: [number, number][] = [stelle(w, von)]; w.s.forEach((s, i) => { if (s > von && s < bis) p.push([w.x[i], w.y[i]]); }); p.push(stelle(w, bis)); return p;
}
/* Wie viel der Runde eine Fahrt schaffte. Ohne gemessene Strecke gilt sie als ganz, weiter als eine Runde sind mehrere. */
export function gefahren(km: number, dist: number): { bis: number; runden: number } {
  const r = km > 0 && dist > 0 ? km * 1000 / dist : 1; return { bis: r > .985 ? 1 : r, runden: r };
}
/* Höhe über Strecke [m, m] einer Fahrt in gleiche Abstände bringen */
export function profilAus(hoehe: [number, number][] | null, n = 300): Profil | null {
  if (!hoehe || hoehe.length < 2) return null; const d0 = hoehe[0][0], dist = hoehe[hoehe.length - 1][0] - d0; if (dist < 200) return null;
  const ele: number[] = []; let j = 0;
  for (let i = 0; i <= n; i++) { const d = d0 + dist * i / n; while (j < hoehe.length - 2 && hoehe[j + 1][0] < d) j++; const a = hoehe[j], b = hoehe[j + 1], f = b[0] > a[0] ? Math.min(1, Math.max(0, (d - a[0]) / (b[0] - a[0]))) : 0; ele.push(a[1] + (b[1] - a[1]) * f); }
  return { ele, dist };
}
export const hoeheBei = (p: Profil, a: number) => { const x = Math.min(1, Math.max(0, a)) * (p.ele.length - 1), i = Math.min(p.ele.length - 2, Math.floor(x)); return p.ele[i] + (p.ele[i + 1] - p.ele[i]) * (x - i); };
/* Steigung in Prozent über 300 m (kurze Runden: ein Zwanzigstel), sonst zappelt sie an gerundeten Höhen */
export function steigungBei(p: Profil, a: number): number {
  const h = Math.min(150 / p.dist, .025), u = Math.max(0, a - h), o = Math.min(1, a + h); return (hoeheBei(p, o) - hoeheBei(p, u)) / Math.max((o - u) * p.dist, 1) * 100;
}
/* Abstand der Striche unter dem Profil: runde Kilometer, höchstens `platz` Stück */
export function kmSchritt(km: number, platz: number): number { for (const s of [.5, 1, 2, 5, 10, 20, 25, 50, 100]) if (km / s <= platz) return s; return 200; }
