/* Gelände der Welt: weiche Hügel mit Wiesen, Feldern, Wald und Bergen. Die Höhe ist eine reine Funktion der Stelle: erzeugte Hügel und Berge, die sich an die Straße
   schmiegen (an der Straße genau Straßenhöhe). Gezeichnet wird in Kacheln mit Stufen: nah fein (4 m), fern grob
   (bis 256 m). So passt eine 100-km-Strecke in echter Größe hinein, in der Lobby von weit oben wie in der Fahrt.
   Kacheln entstehen nach und nach (wenige pro Bild) und werden wieder freigegeben, wenn sie lange unsichtbar sind. */
import * as THREE from 'three';
import type { Kurve, Naehe } from '../../kern/kurve';
import { fbm, hash, lerp, smooth } from './rauschen';
import { bergform, richtung, type Bergform, type Landschaft } from './landschaft';
import { misch, mal, rgb, type RGB } from './netz';
import { bodenStoff } from './stoff';

const N = 16, ROOT = 4096, MIN = 64, RAND = 8000;
/* Wiesen je Landschaft: frisch, Spätsommer, Alpen, Lavendel */
const TON = [
  { WIESE: 0xA3CF62, SAFT: 0x82BD58, HELL: 0xC6DB72, KORN: 0xF0D07A, ACKER: 0xCB9E74, WALD: 0x6AA65C, HOCH: 0xA9CF74 },
  { WIESE: 0xCBCB66, SAFT: 0xA3BC5A, HELL: 0xEBD37A, KORN: 0xF5C765, ACKER: 0xD49A68, WALD: 0x86A650, HOCH: 0xCFCB78 },
  { WIESE: 0x8CCB72, SAFT: 0x67B268, HELL: 0xB4DB8A, KORN: 0xDDE08C, ACKER: 0xB3A078, WALD: 0x4E9867, HOCH: 0x9CD08C },
  { WIESE: 0xA9CB72, SAFT: 0x86B869, HELL: 0xD8CDA6, KORN: 0xB99CE2, ACKER: 0xD0B6EA, WALD: 0x6DA265, HOCH: 0xB4CC88 }
].map(t => Object.fromEntries(Object.entries(t).map(([n, h]) => [n, rgb(h)])) as Record<keyof typeof t, RGB>);
const FELS: Record<Bergform, RGB> = { spitzen: rgb(0xC3B6BC), kuppen: rgb(0xCDB8AC), tafel: rgb(0xE39A74), karst: rgb(0xCFC8B8), vulkan: rgb(0x9A8494) }, HELLFELS = rgb(0xF2C7A0), SCHNEE = rgb(0xFFFFFF);
/* See unter einer Brücke: quer zur Straße eine Mulde */
export interface Senke { x: number; z: number; tx: number; tz: number; tief: number }

interface Knoten { x: number; z: number; size: number; mesh: THREE.Mesh | null; kids: Knoten[] | null; gesehen: number; y: number }

export class Gelaende {
  readonly group = new THREE.Group();
  private mat = bodenStoff();
  private index: THREE.BufferAttribute;
  private roots: Knoten[] = [];
  private zeigt = new Set<THREE.Mesh>();
  private A: number; private y0: number; private y1: number; private yMittel: number;
  private budget = 0; private uhr = 0; private fegen = 0;
  kacheln = 0;

  constructor(private k: Kurve, private nh: Naehe, private seed: number, readonly land: Landschaft, private senken: Senke[] = []) {
    const relief = k.max[1] - k.min[1];
    this.A = 66 + relief * .1;
    this.yMittel = (k.min[1] + k.max[1]) / 2;
    this.y0 = k.min[1] - 120 - this.A; this.y1 = k.max[1] + this.A * .6 + land.hoch * .45;
    /* gleiche Dreiecke für jede Kachel: (N+3)² Punkte, der äußere Ring hängt als Schürze nach unten und deckt Fugen */
    const M = N + 3, idx: number[] = [];
    for (let b = 0; b < M - 1; b++) for (let a = 0; a < M - 1; a++) { const i = b * M + a; idx.push(i, i + M, i + 1, i + 1, i + M, i + M + 1); }
    this.index = new THREE.BufferAttribute(new Uint16Array(idx), 1);
    const x0 = Math.floor((k.min[0] - RAND) / ROOT), x1 = Math.ceil((k.max[0] + RAND) / ROOT), z0 = Math.floor((k.min[2] - RAND) / ROOT), z1 = Math.ceil((k.max[2] + RAND) / ROOT);
    for (let a = x0; a < x1; a++) for (let b = z0; b < z1; b++) { const n = this.knoten(a * ROOT, b * ROOT, ROOT); this.baue(n); this.roots.push(n); }
  }
  private knoten(x: number, z: number, size: number): Knoten { return { x, z, size, mesh: null, kids: null, gesehen: 0, y: this.yMittel }; }

  /* Höhe an einer Stelle; cell = Maschenweite der Kachel (grobe Kacheln lassen der Straße mehr Platz) */
  hoehe(x: number, z: number, cell = 4): number {
    const [dF, yF] = this.nh.fern(x, z);
    let d = dF, yN = yF;
    if (dF < 420) [d, yN] = this.nh.nah(x, z);
    const s = this.seed;
    const yRef = lerp(yF, this.yMittel, smooth(1500, 6000, dF));
    const hill = (fbm(x * .0011 + s, z * .0011) - .47) * this.A * (.22 + .78 * smooth(40, 900, d));
    const nahe = (fbm(x * .009 + s, z * .009 + 11) - .40) * 24 * smooth(9, 70, d);   // Buckel neben der Straße, damit man etwas vorbeiziehen sieht
    const l = this.land, m = this.k.mitte, weit = smooth(l.ab, l.voll, dF), berg = weit > 0 ? weit * l.hoch * richtung(l, x - m[0], z - m[1]) * bergform(l, x, z) : 0;
    const flat = Math.max(6.8, 1.3 * cell), sink = .35 + .04 * cell;
    let y = lerp(yN - sink, yRef + hill + nahe + berg, smooth(flat, flat + 140, d));
    for (const q of this.senken) {
      const dx = x - q.x, dz = z - q.z; if (dx * dx + dz * dz > 40000) continue;
      const w = Math.abs(-dx * q.tz + dz * q.tx), ufer = (fbm(x * .022 + 3, z * .022) - .47) * 46 * smooth(8, 34, w), u = Math.abs(dx * q.tx + dz * q.tz) + ufer, p = cell > 8 ? cell : 0;
      y -= (1 - smooth(15 + p, 33 + p, u)) * (1 - smooth(46 + p, 82 + p, w + ufer * .8)) * q.tief;
    }
    return y;
  }
  /* Farbe einer Stelle: Felder und Wiesen unten, Wald, Fels an Hängen, oben hell bis zum Schnee */
  private boden(x: number, y: number, z: number, flach: number): RGB {
    const t = Math.max(0, (y - this.y0) / (this.y1 - this.y0)), gross = fbm(x * .004 + 7, z * .004 + this.seed);
    const { SAFT, WIESE, HELL, KORN, ACKER, WALD, HOCH } = TON[this.land.ton], form = this.land.form, ueber = (y - this.yMittel) / this.land.hoch;
    let c = misch(misch(SAFT, WIESE, smooth(.30, .55, gross)), HELL, smooth(.52, .70, gross) * .8);
    /* Felder: gedrehte Rechtecke mit weichem Rand, etwa jedes dritte bestellt */
    const u = (x * .82 + z * .57) / 96, v = (z * .82 - x * .57) / 64, i = Math.floor(u), j = Math.floor(v), was = hash(i + 3, j + 9), rand = Math.min(u - i, 1 - u + i) * 96, rand2 = Math.min(v - j, 1 - v + j) * 64;
    if (was > .64) c = misch(c, was < .80 ? KORN : was < .90 ? HELL : ACKER, smooth(3, 9, Math.min(rand, rand2)) * .85 * smooth(.80, .95, flach));
    c = misch(c, WALD, smooth(.47, .56, this.wald(x, z)) * .85);
    c = misch(c, HOCH, smooth(.55, .85, t)); 
    /* Fels an steilen Hängen; Tafelberge sind gestreift, Schnee liegt nur auf Zacken und Vulkanen */
    const fels = form === 'tafel' ? misch(FELS.tafel, HELLFELS, smooth(-.3, .5, Math.sin(y * .075 + gross * 3))) : FELS[form];
    c = misch(c, fels, (1 - smooth(form === 'karst' ? .42 : .62, form === 'karst' ? .64 : .84, flach)) * .95);
    if (form === 'vulkan') c = misch(c, fels, smooth(.34, .52, ueber));
    if (form === 'spitzen' || form === 'vulkan') { const ab = form === 'spitzen' ? .34 : .50; c = misch(c, SCHNEE, smooth(ab, ab + .10, ueber + (gross - .47) * .22) * smooth(.34, .6, flach)); }
    return c;
  }
  /* Wächst hier noch etwas? Oben auf den Bergen und an Wänden nicht */
  kahl(x: number, y: number, z: number) { const f = this.land.form, u = (y - this.yMittel) / this.land.hoch; return f === 'spitzen' ? u > .30 : f === 'vulkan' ? u > .32 : f === 'karst' || f === 'tafel' ? u > .1 && Math.abs(this.hoehe(x + 22, z, 32) - y) + Math.abs(this.hoehe(x, z + 22, 32) - y) > 20 : false; }
  wald(x: number, z: number) { return fbm(x * .003 + 40, z * .003 + this.seed); }

  private baue(n: Knoten) {
    const M = N + 3, cell = n.size / N, pos = new Float32Array(M * M * 3), nor = new Int8Array(M * M * 4), col = new Uint8Array(M * M * 4), h = new Float32Array(M * M);
    for (let b = 0; b < M; b++) for (let a = 0; a < M; a++) h[b * M + a] = this.hoehe(n.x + (a - 1) * cell, n.z + (b - 1) * cell, cell);   // der äußere Ring liegt schon auf der Nachbarkachel: weiche Kanten
    let sum = 0;
    for (let b = 0; b < M; b++) for (let a = 0; a < M; a++) {
      const ia = Math.min(N + 1, Math.max(1, a)), ib = Math.min(N + 1, Math.max(1, b)), rand = a !== ia || b !== ib, q = ib * M + ia, o = b * M + a;
      const x = n.x + (ia - 1) * cell, z = n.z + (ib - 1) * cell, y = h[q], nx = (h[q - 1] - h[q + 1]) / (2 * cell), nz = (h[q - M] - h[q + M]) / (2 * cell), l = Math.hypot(nx, 1, nz);
      pos[o * 3] = x; pos[o * 3 + 1] = rand ? y - cell * .9 - 2 : y; pos[o * 3 + 2] = z; nor[o * 4] = nx / l * 127; nor[o * 4 + 1] = 127 / l; nor[o * 4 + 2] = nz / l * 127;
      const c = mal(this.boden(x, y, z, 1 / l), 255); col[o * 4] = c[0]; col[o * 4 + 1] = c[1]; col[o * 4 + 2] = c[2]; col[o * 4 + 3] = 255; sum += y;
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(nor, 4, true)); g.setAttribute('farbe', new THREE.BufferAttribute(col, 4, true)); g.setIndex(this.index);
    g.computeBoundingSphere();
    n.y = sum / (M * M);
    n.mesh = new THREE.Mesh(g, this.mat); n.mesh.visible = false; n.mesh.matrixAutoUpdate = false;
    this.group.add(n.mesh); this.kacheln++;
  }
  private weg(n: Knoten) {
    if (n.kids) { for (const k of n.kids) this.weg(k); n.kids = null; }
    if (n.mesh) { this.group.remove(n.mesh); n.mesh.geometry.dispose(); this.zeigt.delete(n.mesh); n.mesh = null; this.kacheln--; }
  }

  /* Jedes Bild: entscheiden, welche Kacheln zu sehen sind. K = wie früh verfeinert wird, sicht = Sichtweite */
  update(cam: THREE.Vector3, K: number, sicht: number, dt: number, ms = 8) {
    const bis = performance.now() + ms; this.budget = 10; this.uhr += dt;
    const neu = new Set<THREE.Mesh>();
    const besuch = (n: Knoten) => {
      const dx = Math.max(n.x - cam.x, 0, cam.x - n.x - n.size), dz = Math.max(n.z - cam.z, 0, cam.z - n.z - n.size), dy = cam.y - n.y;
      const dist = Math.sqrt(dx * dx + dz * dz + dy * dy);
      n.gesehen = this.uhr;
      if (Math.hypot(dx, dz) > sicht) return;
      if (n.size > MIN && dist < n.size * K) {
        if (!n.kids) { const h = n.size / 2; n.kids = [this.knoten(n.x, n.z, h), this.knoten(n.x + h, n.z, h), this.knoten(n.x, n.z + h, h), this.knoten(n.x + h, n.z + h, h)]; }
        let fertig = true;
        for (const k of n.kids) if (!k.mesh) { if (this.budget > 0) { this.baue(k); this.budget = performance.now() > bis ? 0 : this.budget - 1; } else fertig = false; }
        if (fertig) { for (const k of n.kids) besuch(k); return; }
      }
      neu.add(n.mesh!);
    };
    for (const r of this.roots) besuch(r);
    for (const m of this.zeigt) if (!neu.has(m)) m.visible = false;
    for (const m of neu) m.visible = true;
    this.zeigt = neu;
    /* alle 3 s: Kacheln freigeben, die 20 s nicht gebraucht wurden */
    if (this.uhr - this.fegen > 3) {
      this.fegen = this.uhr;
      const fege = (n: Knoten) => { if (!n.kids) return; if (n.kids.every(k => this.uhr - k.gesehen > 20)) { for (const k of n.kids) this.weg(k); n.kids = null; } else for (const k of n.kids) fege(k); };
      for (const r of this.roots) fege(r);
    }
  }
  dispose() { for (const r of this.roots) this.weg(r); this.mat.dispose(); }
}
