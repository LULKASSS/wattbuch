/* Schatten der Bäume, Häuser und Schilder: ein Bild von oben (320 m weit, wiederholt sich), in das jeder Schatten als weicher
   Fleck gemalt wird. Boden und Straße lesen es an ihrer Stelle. Neu gemalt wird nur alle paar Meter. */
import * as THREE from 'three';
import { SONNE, U } from './stoff';
import { smooth } from './rauschen';

const N = 1024, WEIT = 320, M = N / WEIT, L = Math.hypot(SONNE.x, SONNE.z), WX = -SONNE.x / L, WZ = -SONNE.z / L;
export const JE_HOEHE = L / SONNE.y;
export type Schattenart = 'krone' | 'spitz' | 'klotz' | 'stab';
export class Schattenkarte {
  private d = new Uint8Array(N * N); private tex = new THREE.DataTexture(this.d, N, N, THREE.RedFormat);
  constructor() { const t = this.tex; t.wrapS = t.wrapT = THREE.RepeatWrapping; t.magFilter = THREE.LinearFilter; t.minFilter = THREE.LinearMipmapLinearFilter; t.generateMipmaps = true; t.anisotropy = 4; t.unpackAlignment = 1; t.needsUpdate = true; U.uSchatten.value = t; }
  beginne() { this.d.fill(0); }
  fertig(x: number, z: number) { this.tex.needsUpdate = true; U.uMitte.value.x = x; U.uMitte.value.z = z; }
  /* form(u, v): u entlang des Schattens, v quer, beide in Metern; gibt 0…1 */
  private male(x: number, z: number, von: number, bis: number, quer: number, form: (u: number, v: number) => number) {
    const ecken = [[von, -quer], [von, quer], [bis, -quer], [bis, quer]].map(([u, v]) => [x + WX * u - WZ * v, z + WZ * u + WX * v]), xs = ecken.map(e => e[0]), zs = ecken.map(e => e[1]);
    const x0 = Math.floor(Math.min(...xs) * M), x1 = Math.ceil(Math.max(...xs) * M), z0 = Math.floor(Math.min(...zs) * M), z1 = Math.ceil(Math.max(...zs) * M);
    for (let b = z0; b <= z1; b++) for (let a = x0; a <= x1; a++) {
      const dx = (a + .5) / M - x, dz = (b + .5) / M - z, k = form(dx * WX + dz * WZ, -dx * WZ + dz * WX); if (k <= 0) continue;
      const o = (((b % N) + N) % N) * N + (((a % N) + N) % N), w = Math.min(255, k * 255); if (w > this.d[o]) this.d[o] = w;
    }
  }
  /* hoch = Höhe des Dings, breit = halbe Breite */
  wirf(x: number, z: number, hoch: number, breit: number, art: Schattenart) {
    const l = hoch * JE_HOEHE, w = .45;
    if (art === 'krone') { const m = l * .66, a = l * .33; this.male(x, z, -breit, l + 1, breit + 1, (u, v) => Math.max((1 - smooth(.62, 1.05, Math.hypot((u - m) / a, v / breit))), u > 0 && u < m ? 1 - smooth(.12, .5, Math.abs(v)) : 0, .7 * (1 - smooth(.1, 1, Math.hypot(u, v) / breit)))); }
    else if (art === 'spitz') this.male(x, z, -breit, l + 1, breit + 1, (u, v) => { const b = breit * (1 - Math.max(0, u - l * .12) / (l * .88)); return Math.max(u > l * .08 && b > 0 ? 1 - smooth(b * .55, b + .35, Math.abs(v)) : 0, .7 * (1 - smooth(.1, 1, Math.hypot(u, v) / breit))); });
    else if (art === 'klotz') this.male(x, z, -breit - 2, l + 2, breit + 2, (u, v) => (1 - smooth(breit - w, breit + w * 2, Math.abs(v))) * smooth(-breit - 1.2, -breit, u) * (1 - smooth(l - 1.5, l + .8, u)));
    else this.male(x, z, -.4, l + .4, breit + .5, (u, v) => (1 - smooth(breit * .4, breit + .25, Math.abs(v))) * smooth(-.3, .1, u) * (1 - smooth(l * .8, l, u)) * .8);
  }
  /* Rechteck entlang einer Richtung, z. B. die Straße im Tunnel */
  decke(x: number, z: number, tx: number, tz: number, lang: number, breit: number) {
    const r = Math.hypot(lang, breit), x0 = Math.floor((x - r) * M), x1 = Math.ceil((x + r) * M), z0 = Math.floor((z - r) * M), z1 = Math.ceil((z + r) * M);
    for (let b = z0; b <= z1; b++) for (let a = x0; a <= x1; a++) { const dx = (a + .5) / M - x, dz = (b + .5) / M - z, k = (1 - smooth(lang - 2, lang, Math.abs(dx * tx + dz * tz))) * (1 - smooth(breit - 1, breit, Math.abs(-dx * tz + dz * tx))); if (k <= 0) continue; const o = (((b % N) + N) % N) * N + (((a % N) + N) % N); this.d[o] = Math.max(this.d[o], k * 255); }
  }
  weg() { this.tex.dispose(); }
}
