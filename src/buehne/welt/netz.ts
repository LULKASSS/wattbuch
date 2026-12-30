/* Kleiner Netzbauer für alles, was sich der Straße anpasst (Tunnel, Brücken, Wimpel): runde Rohre, weiche Flächen */
import * as THREE from 'three';
export type V = [number, number, number];
export type RGB = [number, number, number];
export const rgb = (h: number): RGB => [(h >> 16 & 255) / 255, (h >> 8 & 255) / 255, (h & 255) / 255];
export const misch = (a: RGB, b: RGB, t: number): RGB => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
export const mal = (a: RGB, k: number): RGB => [a[0] * k, a[1] * k, a[2] * k];
export const plus = (a: V, b: V, k = 1): V => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k];
export const kreuz = (a: V, b: V): V => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
export const punktp = (a: V, b: V) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const norm = (a: V): V => { const l = Math.hypot(...a) || 1; return [a[0] / l, a[1] / l, a[2] / l]; };

export class Netz {
  private pos: number[] = []; private nor: number[] = []; private farbe: number[] = []; private glut: number[] = []; private idx: number[] = [];
  get leer() { return this.idx.length === 0; }
  ecke(p: V, n: V, f: RGB, g = 0) { this.pos.push(...p); this.nor.push(...n); this.farbe.push(...f); this.glut.push(g); return this.glut.length - 1; }
  /* Fläche aus Reihen von Punkten mit weichen Normalen; nach = zeigt sie nach außen? (Stelle → Richtung) */
  gitter(z: V[][], f: (p: V, n: V, i: number, j: number) => RGB, nach: (p: V) => V, g = 0) {
    const R = z.length, S = z[0].length, ab = this.glut.length; let sinn = 0;
    const n = z.map((r, i) => r.map((_, j) => norm(kreuz(plus(z[Math.min(R - 1, i + 1)][j], z[Math.max(0, i - 1)][j], -1), plus(z[i][Math.min(S - 1, j + 1)], z[i][Math.max(0, j - 1)], -1)))));
    for (let i = 0; i < R; i++) for (let j = 0; j < S; j++) sinn += punktp(n[i][j], nach(z[i][j]));
    const v = sinn >= 0 ? 1 : -1;
    for (let i = 0; i < R; i++) for (let j = 0; j < S; j++) { const m: V = [n[i][j][0] * v, n[i][j][1] * v, n[i][j][2] * v]; this.ecke(z[i][j], m, f(z[i][j], m, i, j), g); }
    for (let i = 0; i < R - 1; i++) for (let j = 0; j < S - 1; j++) { const a = ab + i * S + j, b = a + 1, c = a + S + 1, d = a + S; if (v > 0) this.idx.push(a, d, b, b, d, c); else this.idx.push(a, b, d, b, c, d); }
  }
  /* Rohr entlang von Punkten, Enden zu */
  rohr(p: V[], r: number | ((i: number) => number), f: RGB | ((i: number) => RGB), n = 10, g = 0) {
    const ab = this.glut.length; let q: V = kreuz(norm(plus(p[1], p[0], -1)), Math.abs(p[1][1] - p[0][1]) < .9 * Math.hypot(...plus(p[1], p[0], -1)) ? [0, 1, 0] : [1, 0, 0]);
    const ring = (i: number, m: V, rr: number, t: V, kappe: number) => { q = norm(plus(q, t, -punktp(q, t))); const b = kreuz(t, q), c = typeof f === 'function' ? f(i) : f; for (let j = 0; j < n; j++) { const w = 2 * Math.PI * j / n, a: V = plus([q[0] * Math.cos(w), q[1] * Math.cos(w), q[2] * Math.cos(w)], b, Math.sin(w)); this.ecke(plus(m, a, rr), kappe ? norm(plus(a, t, kappe)) : a, c, g); } };
    const ri = (i: number) => typeof r === 'function' ? r(i) : r, dir = (i: number) => norm(plus(p[Math.min(p.length - 1, i + 1)], p[Math.max(0, i - 1)], -1)), L = p.length - 1;
    ring(0, plus(p[0], dir(0), -ri(0) * .35), ri(0) * .55, dir(0), -1.6); for (let i = 0; i <= L; i++) ring(i, p[i], ri(i), dir(i), 0); ring(L, plus(p[L], dir(L), ri(L) * .35), ri(L) * .55, dir(L), 1.6);
    for (let i = 0; i < L + 2; i++) for (let j = 0; j < n; j++) { const a = ab + i * n + j, b = ab + i * n + (j + 1) % n; this.idx.push(a, b, b + n, a, b + n, a + n); }
    for (let j = 1; j < n - 1; j++) this.idx.push(ab, ab + j + 1, ab + j, ab + (L + 2) * n, ab + (L + 2) * n + j, ab + (L + 2) * n + j + 1);
  }
  /* Pfeiler mit runden Kanten: Mitte m, halbe Breite a entlang r und b entlang t, von y0 bis y1 */
  pfeiler(m: V, r: V, a: number, t: V, b: number, y0: number, y1: number, f: RGB, unten = 1.12) {
    const n = 16, reihe = (y: number, k: number): V[] => Array.from({ length: n + 1 }, (_, j) => { const w = 2 * Math.PI * j / n, c = Math.cos(w), s = Math.sin(w), e = .38, u = Math.sign(c) * Math.abs(c) ** e * a * k, v = Math.sign(s) * Math.abs(s) ** e * b * k; return [m[0] + r[0] * u + t[0] * v, y, m[2] + r[2] * u + t[2] * v]; });
    this.gitter([reihe(y0, unten), reihe(y0 + (y1 - y0) * .4, 1.02), reihe(y1, 1)], (_, __, i) => mal(f, i === 0 ? .84 : 1), p => [p[0] - m[0], 0, p[2] - m[2]]);
  }
  /* Dreieck, von beiden Seiten zu sehen */
  wimpel(a: V, b: V, c: V, f: RGB) { const n = norm(kreuz(plus(b, a, -1), plus(c, a, -1))), m: V = [-n[0], -n[1], -n[2]], i = this.ecke(a, n, f), j = this.ecke(b, n, f), k = this.ecke(c, n, f), x = this.ecke(a, m, f), y = this.ecke(b, m, f), z = this.ecke(c, m, f); this.idx.push(i, j, k, x, z, y); }
  geo() {
    const n = this.glut.length, g = new THREE.BufferGeometry(), f = new Uint8Array(n * 4), m = new Uint8Array(n * 4);
    for (let i = 0; i < n; i++) { for (let j = 0; j < 3; j++) f[i * 4 + j] = Math.max(0, Math.min(255, this.farbe[i * 3 + j] * 255)); f[i * 4 + 3] = 255; m[i * 4] = this.glut[i] * 255; }
    g.setAttribute('position', new THREE.Float32BufferAttribute(this.pos, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(this.nor, 3)); g.setAttribute('farbe', new THREE.BufferAttribute(f, 4, true)); g.setAttribute('mal', new THREE.BufferAttribute(m, 4, true)); g.setIndex(this.idx); g.computeBoundingSphere(); return g;
  }
}
