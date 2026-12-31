import type { Leuchtstufe } from './leuchten';
/* Detailstufen, die von selbst greifen: Dauert ein Bild über längere Zeit zu lang, geht es eine Stufe runter
   (weniger Auflösung, kürzere Sicht, weniger Bäume). Läuft es lange locker, geht es wieder eine hoch. */
/* licht = 2 Schein und Sonnenstrahlen, 1 nur Schein, 0 keins von beidem (leuchten.ts).
   baeume = Umkreis des Waldes, fern = bis dahin stehen dahinter noch einzelne große Bäume, fein = bis dahin die feinen Modelle, klein = wie weit Gras und Blumen reichen */
export interface Stufe { pixel: number; K: number; sicht: number; baeume: number; fern: number; fein: number; klein: number; licht: Leuchtstufe }
export const STUFEN: Stufe[] = [
  { pixel: 2, K: 2.6, sicht: 5200, baeume: 900, fern: 4200, fein: 120, klein: 1.15, licht: 2 },
  { pixel: 1.5, K: 2.3, sicht: 4200, baeume: 700, fern: 3200, fein: 95, klein: 1, licht: 2 },
  { pixel: 1.25, K: 2.0, sicht: 3200, baeume: 480, fern: 2000, fein: 70, klein: .8, licht: 1 },
  { pixel: 1, K: 1.7, sicht: 2400, baeume: 320, fern: 1100, fein: 50, klein: .6, licht: 0 }
];
export class Guete {
  /* grenze: War es eine Stufe höher schon einmal zu langsam, bleibt es darunter. Jeder Wechsel der Stufe kostet einen Hänger. */
  stufe = 0; private hoch = false; private grenze = 0; private ms = 16; private lahm = 0; private flott = 0; private ruhe = 0;
  /* dt = echte Bildzeit in Sekunden; gibt true zurück, wenn sich die Stufe geändert hat */
  bild(dt: number): boolean {
    if (dt > .25) return false;   // Fenster war verdeckt oder Seite hing kurz: zählt nicht
    this.ms += (dt * 1000 - this.ms) * .05; this.ruhe = Math.max(0, this.ruhe - dt);
    this.lahm = this.ms > 22 ? this.lahm + dt : 0; this.flott = this.ms < 12 ? this.flott + dt : 0;
    if (this.lahm > 4 && this.stufe < STUFEN.length - 1) { this.stufe++; if (this.hoch) this.grenze = this.stufe; this.lahm = 0; this.ruhe = 60; return true; }
    if (this.flott > 30 && this.ruhe === 0 && this.stufe > this.grenze) { this.stufe--; this.hoch = true; this.flott = 0; this.ruhe = 60; return true; }
    return false;
  }
  get jetzt() { return STUFEN[this.stufe]; }
  get bildzeit() { return this.ms; }
}
